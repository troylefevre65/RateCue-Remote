// SPDX-License-Identifier: GPL-3.0-only
import Combine
import CoreGraphics
import Foundation
import RemoteLink
import RemoteRules

/// What the controller is given of the device it runs on. The tests give it others.
public struct Surroundings {
    public var clock: any RunningClock
    /// Makes a connection that asks where to go each time it is opened.
    public var line: (@escaping () -> Endpoint?) -> any Line
    public var finder: any HelperFinding
    public var network: NetworkWatch
    public var store: any PairingStore
    /// Where the pictures and the playlists last seen are kept. The system may empty it.
    public var caches: URL
    /// Where the covers shown last are held while the app runs. The system may empty that too.
    public var covers: any CoverMemory
    /// The app's version and build, which the helper is told at hello: `0.1.0 (1)`.
    public var app: String
    /// The screen's shorter side in pixels. The first picture is asked for in this size, before Now Playing has been laid out.
    public var screen: Int
    /// The time of day in milliseconds, for what is kept from one start of the app to the next.
    public var today: () -> Int
    /// True for the demo, which has a helper within the app and none on a Mac.
    public var isDemo = false

    public init(
        clock: any RunningClock, line: @escaping (@escaping () -> Endpoint?) -> any Line, finder: any HelperFinding, network: NetworkWatch = NetworkWatch(),
        store: any PairingStore, caches: URL, covers: any CoverMemory = SystemMemory(), app: String, screen: Int,
        today: @escaping () -> Int = { Int(Date().timeIntervalSince1970 * 1_000) }
    ) {
        self.clock = clock
        self.line = line
        self.finder = finder
        self.network = network
        self.store = store
        self.caches = caches
        self.covers = covers
        self.app = app
        self.screen = screen
        self.today = today
    }

    /// The device itself.
    public static func device(app: String, screen: Int) -> Surroundings {
        let clock = MainClock()
        let network = NetworkWatch()
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("RateCueRemote")
        return Surroundings(
            clock: clock, line: { HelperLine(clock: clock, away: { network.away }, endpoint: $0) }, finder: Finder(clock: clock), network: network,
            store: Vault(), caches: caches, app: app, screen: screen
        )
    }
}

/// What every screen shows: the pairing, the connection to the helper, the state it last sent, the picture
/// of the playing track, and what the listener is choosing from: a search's results, an album, the
/// playlists, the library's lists, Apple Music's Home. The screens watch it and ask it to do things. None
/// of them talks to the helper itself.
///
/// It is connected only while the app is on show. A remote that is not being looked at holds no
/// connection, and the helper then asks Music nothing.
///
/// Everything here is on the main queue.
public final class Controller: ObservableObject, SessionListener {
    /// The three lists there are to choose from.
    public enum Shelf: String, CaseIterable, Codable, Sendable { case appleMusic, library, playlists }

    let clock: any RunningClock
    let surroundings: Surroundings
    let keeper: Keeper

    /// The helper this remote is paired with. Nil when it is paired with none.
    public private(set) var pairing: Pairing?
    var whereabouts: Whereabouts?
    lazy var session = Session(line: surroundings.line { [weak self] in self?.endpoint() }, clock: clock, app: surroundings.app, listener: self)

    public private(set) var link: Link = .idle
    /// What the helper last sent. Nil whenever there is no connection: an old state is never shown as the
    /// present one. `StateWatch` has one look at Music that failed not shown at once.
    public private(set) var state: RemoteState?
    /// The picture of the track in `state`. Nil while there is none, and while it is being fetched.
    public internal(set) var artwork: Picture?
    /// What the helper last would not do, in its own words, for a few seconds. Or what it did, where
    /// `saidDone` is true.
    public private(set) var said: String?
    /// True when what is said is that a thing was done, and not that it was refused. It is then not written
    /// as a warning is.
    public private(set) var saidDone = false
    /// Where the helper was last looked for.
    public private(set) var address: String?
    /// True while there is a helper to choose from: this remote is paired, and was not removed at the Mac.
    public var hasHelper: Bool { pairing != nil && link != .removed }
    /// The helpers Bonjour shows on this network now.
    public var helpers: [Sighting] { surroundings.finder.seen }
    /// True while the device does not let the app look at the home network.
    public var networkRefused: Bool { surroundings.finder.refused }
    /// True once the app has looked for helpers for a while and seen none.
    public var noneFound: Bool { surroundings.finder.late && helpers.isEmpty }
    /// True while that is why there is no connection. Only the device's own Settings mends it.
    public var linkRefused: Bool { networkRefused && !link.isConnected && hasHelper }
    /// How the connection stands, in words for one line of the screen.
    public var linkSaid: String { isDemo ? Demo.said : linkRefused ? Self.networkRefusedSaid : Says.link(link, helper: pairing?.helper) }
    /// True while this is the demo, and no Mac.
    public var isDemo: Bool { surroundings.isDemo }
    static let networkRefusedSaid = "This app may not use the local network. Allow it in Settings."

    private var running = false
    private var unsaying: (any Pending)?
    /// The position from the finger that let it go until the state has it.
    private let seeks = SeekWatch()
    private var seekWaiting: (any Pending)?
    /// While the position is moved by steps: where they have brought it, in which track, and what asks for it when no further one
    /// comes.
    private var stepping: (to: Double, track: String?, asks: any Pending)?
    /// When the connection was made, and when the listener last had the helper do something, by the running
    /// clock.
    var connectedAt: Int?
    var commandAt: Int?

    // MARK: The parts, each with a rule of its own

    /// Which tap is the second half of the one before. Every page of the app and whatever lies over it share it.
    public let secondTap = SecondTap()
    /// What was tapped has done what it is for: something else is at its place now, or a song was asked for.
    public func tapDid() { secondTap.did(at: clock.tick()) }
    /// A page that lies over the others is on its way, and then it is there.
    public func pageComes() { secondTap.opens() }
    public func pageCame() { secondTap.came(at: clock.tick()) }
    /// A question that lay over the page goes, since what it asks about is over. That is by itself, unless it has just been answered.
    public func questionGoes() {
        let now = clock.tick()
        if !secondTap.isDoing(at: now) { secondTap.uncovered(at: now) }
    }
    private lazy var states = StateWatch(clock: clock) { [weak self] in self?.show($0) }
    /// True while the state the helper last sent has Music open, allowed to it, and answering.
    private var musicAnswers = false
    public private(set) lazy var covers = Covers(
        clock: clock, keeper: keeper, memory: surroundings.covers, connected: { [weak self] in self?.link.isConnected ?? false }
    ) { [weak self] of, answered in self?.askForCover(of, answered) }
    lazy var pictures = PictureWatch(clock: clock) { [weak self] asking in self?.askForPicture(asking) }
    /// Apple Music and the library are each searched by a watch of their own. So what was found in the one, or is on its way, is
    /// still there after a look at the other.
    private lazy var catalogSearches = SearchWatch(clock: clock, inSight: { [weak self] in self?.sees(.appleMusic) == true }) {
        [weak self] asking in self?.search(asking)
    }
    private lazy var librarySearches = SearchWatch(clock: clock, inSight: { [weak self] in self?.sees(.library) == true }) {
        [weak self] asking in self?.search(asking)
    }
    func searches(_ scope: SearchScope) -> SearchWatch { scope == .library ? librarySearches : catalogSearches }
    /// True while the list of what Apple Music was searched for takes lines that a search brings by itself, as its screen says.
    var takesLines = true
    /// What such a search brought and the list has not taken yet.
    var late: Finding?
    lazy var homes = HomeWatch(clock: clock) { [weak self] asking in self?.askForHome(asking) }
    lazy var plays = PlayWatch(clock: clock) { [weak self] in self?.spoke() }
    /// A track asked to play next has a watch of its own. It replaces nothing that plays, and so does not take
    /// a sequence under way out of sight.
    lazy var nexts = PlayWatch(clock: clock) { [weak self] in self?.spoke() }
    /// A song that is to play next and was not sent yet, with what the listener is asked before it is. Nil with nothing to ask.
    public internal(set) var held: Held?
    /// The same question once more, on its way.
    var askingAgain: (any Pending)?
    /// When the app went from sight. Nil while it is on show.
    var leftAt: Int?
    /// What Music has queued. It is not asked for while a play sequence is under way.
    lazy var queue = UpNextWatch(clock: clock, busy: { [weak self] in self?.plays.progress?.underWay == true }, send: { [weak self] in self?.askForUpNext($0) }) {
        [weak self] in self?.tell()
    }
    /// The digits by which Music comes to know the helper. Once it does, the list is asked for.
    lazy var passcodes = PasscodeWatch(clock: clock, send: { [weak self] in self?.askForPasscode($0) }, changed: { [weak self] in self?.tell() }) {
        [weak self] in self?.queue.mended()
    }
    /// Music from a tap on Open Music until it is there.
    private lazy var opens = OpenWatch(clock: clock, late: { [weak self] in self?.say(Says.musicNotOpenedYet) }) { [weak self] in self?.tell() }
    /// Whether the device has the playing track's format, as RateCue says it, and what of that is seen without a tap.
    private lazy var devices = DeviceWatch(clock: clock) { [weak self] in self?.tell() }
    /// The words of the track that plays, for the page that shows them.
    lazy var words = LyricsWatch(clock: clock, send: { [weak self] in self?.askForLyrics($0) }) { [weak self] in self?.tell() }
    private var clockToSet: (any Pending)?
    /// How long after the page with the words has come, or the connection behind it, the app has nothing left to draw, in milliseconds.
    static let restsAfter = 1_000
    /// The screens that have Now Playing in sight.
    private var inSight: Set<AnyHashable> = []
    /// The screens that have the words on the format open.
    private var opened: Set<AnyHashable> = []
    let chosen = ChosenCovers()

    // MARK: What the pictures need

    var lastPicture: Picture?
    /// The size that picture was asked for in, by its longer side in pixels.
    var lastSize = 0
    var playingKept: KeptPicture?
    /// The longer side of the largest room a track's picture has had on the screen, in pixels.
    var pictureRoom = 0

    // MARK: What the listener is choosing from
    // It is kept here and not in a screen, so that it is still there after Now Playing, after the device was
    // turned and after it slept.

    /// Which of the three lists is in front.
    public internal(set) var shelf = Shelf.appleMusic
    /// The words in the search field.
    public internal(set) var sought = ""
    /// What Apple Music is searched for. The library is searched for all three at once.
    public internal(set) var kind = SearchKind.songs
    /// What was found in Apple Music, and in the library.
    var findings: [SearchScope: Finding] = [:]
    /// True once the helper refused a search for artists as one it does not make, until another connection.
    var artistsUnknown = false
    /// True while the search in the field is one that "More by this artist" made.
    var byName = false

    /// The listener's own playlists. Nil until the helper has listed them.
    public internal(set) var playlists: [Entry]?
    public internal(set) var playlistsAsking = false
    public internal(set) var playlistsSaid: String?
    public internal(set) var playlistsFailed = false
    /// When `playlists` came, by the time of day, which a list kept from before the app was started goes by
    /// too.
    var playlistsCame: Int?
    var startAsking: (any Pending)?

    /// How many of the screens with the three lists are on show: one at most, but for the moment one gives way to
    /// the next.
    var shelvesOnShow = 0
    /// The albums that are open.
    var albums: [OpenAlbum] = []
    /// The lists that are open.
    var lists: [OpenList] = []
    /// How often all of that was put away, as another helper's or nobody's. A screen that has something open begins anew with it:
    /// what it has open is nothing any more.
    public internal(set) var libraryBegun = 0
    /// How many of the screens that choose what to play are on show.
    var choosing = 0
    /// True while Now Playing lies over them, where there is room for one of the two alone.
    public private(set) var covered = false
    /// True while the listener has something to choose from in sight. Nothing is searched for behind Now
    /// Playing.
    var looking: Bool { choosing > 0 && !covered }
    /// True while a play sequence was under way when something was last said of one.
    var sequenceUnderWay = false

    // MARK: The star, adding, and the releases

    private var starSent = false
    private let starWatch = StarWatch()
    private var starWaiting: (any Pending)?
    /// True from the choice of a playlist until the helper has answered it. No other is chosen meanwhile.
    public private(set) var addAsked = false
    /// True while an asking to add is being handed to the session. An end that comes in that time is of one that never went out. One
    /// that went out may have been done at the Mac though its answer never came.
    private var addGoingOut = false
    /// True from an asking to add that lost its connection after it was sent, until the playlists are read again on the next one.
    private var addLost = false
    /// From an add that the helper could not confirm until the playlists are read again for it.
    private var addLooks: (any Pending)?
    /// What the helper last said of the releases. Nil until it has, and from a helper that has no such check.
    public private(set) var releases: Releases?
    /// Why there is nothing of releases to say, in the helper's words.
    public private(set) var releasesSaid: String?
    public private(set) var releasesAsking = false
    /// True when the helper answered that it does not know the request. Settings then says nothing of releases.
    public private(set) var releasesUnknown = false
    private var settingsOnShow = false

    public init(_ surroundings: Surroundings) {
        self.surroundings = surroundings
        clock = surroundings.clock
        keeper = Keeper(folder: surroundings.caches)
        readThePairing()
        surroundings.finder.changed = { [weak self] in self?.helpersChanged() }
    }

    /// Something a screen shows has changed.
    func tell() { objectWillChange.send() }

    // MARK: Being on show

    private func readThePairing() {
        pairing = surroundings.store.read()
        whereabouts = pairing.map { Whereabouts(helper: $0.certificate, host: $0.host, port: $0.port) }
        covers.of(pairing?.mark)
        readWhatWasKept()
    }

    /// The app is about to come on show. Or it is on show, and something of the system's lies over it, such as Control Center.
    public func arrives() {
        if running { secondTap.covered(at: clock.tick()) } else { secondTap.arrives(at: clock.tick()) }
    }

    /// The app has come on show: it connects, where it is paired.
    public func shown() {
        guard !running else {
            // It was on show all the while and only not in hand, as when the system asks whether it may use the home
            // network. A look begun before that is answered may be refused, and is not left to go on by itself after a yes. One
            // that has shown nothing is begun anew as well: the person may just have put the device on the right network.
            if surroundings.finder.refused || surroundings.finder.seen.isEmpty { surroundings.finder.again() }
            secondTap.came(at: clock.tick())
            return
        }
        running = true
        // Its icon may have been tapped twice, and by now something of the app's lies there.
        if secondTap.arrived == nil { secondTap.arrives(at: clock.tick()) }
        secondTap.came(at: clock.tick())
        if let leftAt, clock.tick() - leftAt > Self.waitsOutOfSight { letGo() }
        leftAt = nil
        // The system may have started the app before the device was first unlocked, when no pairing can be read.
        if pairing == nil {
            readThePairing()
            tell()
        }
        surroundings.finder.start()
        surroundings.network.start { [weak self] in self?.session.tryNow() }
        if let pairing { session.start(token: pairing.token) }
    }

    /// The app has gone from sight, and lets the connection go.
    public func hidden() {
        guard running else { return }
        running = false
        leftAt = clock.tick()
        session.stop()
        surroundings.finder.stop()
        surroundings.network.stop()
        devices.forget()
    }

    /// Now Playing has come to lie over the library, where one of the two is seen at a time, or has gone from over
    /// it. What the library's front screen never got is then asked for, as when that screen comes on show.
    public func library(covered: Bool) {
        guard covered != self.covered else { return }
        self.covered = covered
        guard looking else { return }
        if shelvesOnShow > 0 { lookAtTheShelf() }
        for album in albums where album.onShow > 0 && album.listing == nil { again(album) }
        for list in lists where list.onShow > 0 && (list.total == nil || list.failed) { again(list, unasked: true) }
    }

    // MARK: A device that does not have the track's format

    /// What is seen of it on Now Playing without a tap: a mark at the format, and RateCue's words as a notice. Nil while there is nothing.
    public var deviceShown: DeviceWatch.Shown? { devices.shown }

    /// True while that has a notice which goes by itself.
    public var deviceNoticePasses: Bool { devices.isPassing }

    /// What the listener chose to see of it.
    public func showDevice(_ ways: DeviceWays) { devices.ways = ways }

    /// Now Playing has come in sight on this screen, or is out of it: behind the library, or under something else. The notice goes by
    /// that.
    public func nowPlaying(inSight: Bool, by screen: AnyHashable) {
        if inSight { self.inSight.insert(screen) } else { self.inSight.remove(screen) }
        devices.inSight = !self.inSight.isEmpty
    }

    /// What stands behind the tap on the format was opened on this screen, or closed. It is always open where what plays is shown alone.
    public func formatOpened(_ isOpen: Bool, by screen: AnyHashable) {
        if isOpen { opened.insert(screen) } else { opened.remove(screen) }
        devices.isOpen = !opened.isEmpty
    }

    /// The listener has put the notice away.
    public func putDeviceNoticeAway() {
        tapDid()
        devices.putAway()
    }

    // MARK: The pairing

    /// Keeps a pairing that was just made, in place of any other, and connects. False when the device would not
    /// keep it.
    public func keep(_ made: Pairing) -> Bool {
        guard surroundings.store.keep(made) else { return false }
        pairing = made
        whereabouts = Whereabouts(helper: made.certificate, host: made.host, port: made.port)
        putAwayWhatWasKept()
        if running { session.start(token: made.token) }
        tell()
        return true
    }

    /// Forgets the helper. The Mac still lists this remote until it is removed there.
    public func forget() {
        session.stop()
        surroundings.store.forget()
        pairing = nil
        whereabouts = nil
        address = nil
        putAwayWhatWasKept()
        tell()
    }

    /// What was found and kept at another helper is not this one's.
    private func putAwayWhatWasKept() {
        covers.of(pairing?.mark)
        forgetThePictures()
        forgetThePlaylists()
        releases = nil
        releasesSaid = nil
        releasesUnknown = false
        opens.forget()
        devices.forget()
        words.forget()
        letGo()
        putAwayTheLibrary()
    }

    /// A connection of its own for a pairing, which never shares the session's.
    public func pairingLine(to endpoint: Endpoint) -> any Line { surroundings.line { endpoint } }

    /// Begins a pairing over such a connection.
    public func pair(
        over line: any Line, _ proof: Proof, name: String, connected: @escaping () -> Void = {}, done: @escaping (PairingAttempt.Result) -> Void
    ) -> PairingAttempt {
        let attempt = PairingAttempt(line: line, clock: clock, proof: proof, name: name, connected: connected, done: done)
        attempt.start()
        return attempt
    }

    private func endpoint() -> Endpoint? {
        guard let pairing, let place = whereabouts?.next(helpers) else {
            address = nil
            return nil
        }
        if whereabouts?.worthLookingAnew == true {
            // In its turn, and not from within the try: what is found has the session try at once.
            _ = clock.after(0) { [weak self] in self?.surroundings.finder.again() }
        }
        address = "\(place.host):\(place.port)"
        return Endpoint(host: place.host, port: place.port, certificate: .only(pairing.certificate))
    }

    private func helpersChanged() {
        // A helper has appeared or gone. If the session is waiting to try again, it need not wait.
        session.tryNow()
        tell()
    }

    // MARK: The transport

    /// True while Music can be told what to do: it is open, and macOS lets the helper control it.
    public var canAct: Bool { state.map { $0.music.running && $0.music.allowed } ?? false }
    public var isPlaying: Bool { state?.music.player == .playing }

    public func transport(_ action: TransportAction) {
        if action == .play || action == .pause, !secondTap.turns(.player, at: clock.tick()) { return }
        ask(.transport(action))
    }

    /// What a tap has turned into its opposite is so by this state, and shows it from here on. So is what somebody else has turned, and the
    /// star is another track's once that has begun. With no state there is no mark to be tapped, and whoever waits for the first one may be at it
    /// as soon as it is there.
    private func turned(from before: RemoteState?, to state: RemoteState?) {
        guard let before, let state else { return }
        let now = clock.tick(), plays = state.music.player == .playing
        if plays != (before.music.player == .playing) { secondTap.turned(.player, toPause: plays, at: now) }
        if state.track?.artwork != before.track?.artwork || state.track?.favorite != before.track?.favorite { secondTap.turned(.star, at: now) }
        if state.music.shuffle != before.music.shuffle { secondTap.turned(.shuffle, at: now) }
    }

    /// Sets Music's own volume to 100%, the one volume the app sets.
    public func fullVolume() { ask(.musicVolume(100)) }

    /// Turns Music's own shuffle on or off. What is playing goes on. Nothing on the screen changes until the
    /// helper's state says how the setting stands.
    public func shuffle(_ on: Bool) { if secondTap.turns(.shuffle, at: clock.tick()) { askOnce("shuffle", .shuffle(on)) } }

    /// Sets Music's own repeat, in the same way. Each tap there goes one further, so it does not turn into its opposite, and two are two.
    public func repeats(_ mode: MusicRepeat) { askOnce("repeat", .repeats(mode)) }

    /// The marks whose last tap has no answer yet. A further tap on one is not sent meanwhile. The helper asks Music for up to a
    /// second whether it took such a setting, and what is tapped after several of them, such as a pause, would wait for them all.
    private var marksAsked: Set<String> = []

    private func askOnce(_ mark: String, _ request: Request) {
        guard marksAsked.insert(mark).inserted else { return }
        ask(request) { [weak self] _ in self?.marksAsked.remove(mark) }
    }

    // MARK: The position

    /// Where the playing track is now, worked out from when the helper read it, or where the position was just put.
    public var position: Double? { place { seeks.shown($0, in: $1.artwork, now: $2) } }

    /// The same for words that go by with the music, to which a second matters.
    public var positionForWords: Double? {
        place { seeks.forWords($0, in: $1.artwork, readAt: $1.positionAtMillis, plays: isPlaying, now: $2) }
    }

    private func place(_ shown: (_ position: Double?, _ track: RemoteState.Track, _ now: Int) -> Double?) -> Double? {
        guard let state, let track = state.track else { return nil }
        if let stepping, stepping.track == track.artwork { return stepping.to }
        let now = clock.tick()
        return shown(state.position(at: now, clock: session.clock), track, now)
    }

    /// The position was let go at this place, which was taken hold of in the `track` whose picture has this name. When Music
    /// has gone on to another since, nothing is asked for.
    public func seek(to position: Double, in track: String?) { if track == state?.track?.artwork { seek(to: position) } }

    /// A place that is no number, which is what a track with no length would give, is not asked for.
    public func seek(to position: Double) {
        guard position.isFinite, position >= 0 else { return }
        noMoreSteps()
        let turn = seeks.letGo(at: position, in: state?.track?.artwork, readAt: state?.track?.positionAtMillis, now: clock.tick())
        seekWaiting?.cancel()
        tell()
        ask(.seek(position)) { [weak self] taken in
            guard let self else { return }
            seeks.answered(turn, taken: taken, now: clock.tick())
            // The state has the bar drawn anew. For one that never comes this does, also with nothing playing.
            if taken { seekWaiting = clock.after(SeekWatch.waits) { [weak self] in self?.tell() } } else { tell() }
        }
    }

    /// Moves the position by some seconds, which is how a television's marks and VoiceOver do it, with no finger to let it go.
    /// It is shown there at once, and asked for once no further step has come for a moment, so that several in one go ask once.
    public func move(by seconds: Double) {
        guard canAct, let at = position else { return }
        let to = min(max(0, at + seconds), state?.track?.duration ?? .infinity)
        let track = state?.track?.artwork
        noMoreSteps()
        let asks = clock.after(Self.stepped) { [weak self] in
            guard let self, let stepping else { return }
            self.stepping = nil
            seek(to: stepping.to, in: stepping.track)
        }
        stepping = (to, track, asks)
        tell()
    }

    private func noMoreSteps() {
        stepping?.asks.cancel()
        stepping = nil
    }

    /// How long after the last step the position is asked for.
    static let stepped = 500

    private func ask(_ request: Request, answered: @escaping (_ taken: Bool) -> Void = { _ in }) {
        commandAt = clock.tick()
        var went = false
        let id = session.request(request) { [weak self] outcome in
            if case .done = outcome { answered(true) } else { answered(false) }
            switch outcome {
            case .done: break
            case let .refused(error): self?.say(error.message)
            // With no connection at the tap, the line that says so is on the screen already.
            case .lost(connected: true): self?.say(Says.playNoAnswer)
            case .lost: if went { self?.say(Says.tapLost) }
            }
        }
        went = id != nil
    }

    /// Says these words, for as long as they take to read.
    func say(_ words: String, done: Bool = false) {
        said = words
        saidDone = done
        unsaying?.cancel()
        unsaying = clock.after(Says.staysFor(words)) { [weak self] in
            self?.unsay()
            self?.tell()
        }
        tell()
    }

    private func unsay() {
        said = nil
        unsaying?.cancel()
        unsaying = nil
    }

    // MARK: Opening Music

    /// Why there is no track to show, in words. Nil where there is one, and where there is no connection.
    public var noTrack: String? { state.flatMap { Says.noTrack($0, sinceClosed: sinceClosed) } }
    /// What plays, as it is read out.
    public var playingSaid: String? { state.map { Says.playing($0, sinceClosed: sinceClosed) } }
    /// How long ago a state last had Music closed, in milliseconds. Nil once Music has answered after that.
    public var sinceClosed: Int? { opens.sinceClosed }

    /// True while Music is closed at the Mac and the helper opens it when it is asked to. A helper built before that says nothing of
    /// it, and there is no button.
    public var canOpenMusic: Bool { state.map { !$0.music.running && $0.music.canOpen } ?? false }
    /// True from a tap on Open Music until Music is open, or until it is known that nothing came of it.
    public var musicOpening: Bool { opens.opening }

    /// Has the helper open Music on the Mac. Nothing is played by it, and no choice that was refused is sent again. That Music is open
    /// is for the state to say. What the helper refuses is said in its own words.
    public func openMusic() {
        guard canOpenMusic, !opens.opening else { return }
        // That a song could not be played, or that Music had not opened yet, has been read and is no longer how it stands.
        putAway()
        unsay()
        opens.asked()
        ask(.openMusic) { [weak self] taken in
            self?.opens.answered(taken: taken)
            self?.tell()
        }
        tell()
    }

    // MARK: The words of the track that plays

    /// What there is to show of them.
    public var lyrics: LyricsWatch.Shown { words.shown }

    /// Their page has come on show, or has gone. They are asked for while it is there, and at no other time.
    public func lyrics(shown: Bool) {
        words.isOpen = shown
        setTheClock()
        tell()
    }

    /// The words go by the helper's clock, which is known as well as a state is quick on its way. The first one comes as the app draws its
    /// first page, and in a simulator it was taken up to 0.07 s late. Every line was as late as that until the next state came, which is
    /// with the next track as a rule. So the helper is asked for one more once the page has come to rest. It asks Music nothing for that.
    private func setTheClock() {
        clockToSet?.cancel()
        clockToSet = words.isOpen ? clock.after(Self.restsAfter) { [weak self] in
            self?.session.request(.state) { [weak self] _ in self?.tell() }
        } : nil
    }

    /// The services on the web that the listener has said the helper may ask for them, on this device. None until the listener says so.
    public func lyrics(ask services: [String]) {
        words.asks = services
        tell()
    }

    private func askForLyrics(_ asking: LyricsWatch.Asking) {
        session.request(.lyrics(ref: asking.ref, ask: asking.ask)) { [weak self] in self?.words.answered(asking, $0) }
    }

    // MARK: The star

    /// True from a tap on the star until the helper's state says that the mark is as it was asked for. The star
    /// is not tapped again meanwhile. The helper answers before Music has done with a track of the catalog,
    /// which it first adds to the library.
    public var starAsked: Bool { starSent || starWatch.waiting(at: clock.tick()) }

    /// Marks the track that plays as a favorite in Music, or takes the mark off. The helper is told which track
    /// by the name of its picture, as the state gave it, and marks nothing when Music has gone on to another.
    ///
    /// Nothing on the screen changes at the answer: the star is filled when the helper's state says that Music's
    /// mark is, and stays closed until then.
    public func favorite(_ on: Bool) {
        guard let ref = state?.track?.artwork, !starAsked, secondTap.turns(.star, at: clock.tick()) else { return }
        starSent = true
        commandAt = clock.tick()
        var went = false
        let id = session.request(.favorite(ref: ref, on: on)) { [weak self] outcome in
            guard let self else { return }
            starSent = false
            switch outcome {
            case .done:
                starWatch.taken(ref, on: on, at: clock.tick())
                starWaiting?.cancel()
                starWaiting = nil
                if !starWatch.state(state?.track?.artwork, favorite: state?.track?.favorite) {
                    starWaiting = clock.after(StarWatch.waits) { [weak self] in
                        self?.starWaiting = nil
                        self?.tell()
                    }
                }
            case let .refused(error): say(error.isUnknownRequest ? "The helper on the Mac does not have the star. Nothing was changed." : error.message)
            // A request that got no answer may have been taken. The state says how the mark stands.
            case .lost(connected: true): say("The helper did not answer. The star is as the helper last read it.")
            case .lost: if went { say(Says.tapLost) }
            }
            tell()
        }
        went = id != nil
        tell()
    }

    // MARK: Adding the track that plays to a playlist

    /// The playlists the track that plays can be added to: the listener's own that the helper says take a track.
    /// Nil until the helper has listed its playlists.
    public var takers: [Entry]? { playlists?.filter(\.takesTracks) }

    /// The functions behind the picture have come on show. The playlists may have changed at the Mac.
    public func accessoriesShown() { wantPlaylists() }

    /// Adds the track that plays to one of the listener's playlists. `ref` is the name of the track's picture as
    /// the state gave it when the playlists were offered: a choice made after Music has gone on to another track
    /// adds nothing, and the helper says so.
    public func add(_ ref: String, to playlist: Entry) {
        guard !addAsked else { return }
        addAsked = true
        commandAt = clock.tick()
        addGoingOut = true
        session.request(.addToPlaylist(ref: ref, playlist: playlist.item)) { [weak self] outcome in
            guard let self else { return }
            addAsked = false
            switch outcome {
            case let .done(reply):
                say(Says.added(to: playlist, andLibrary: reply.addedToLibrary), done: true)
                // The playlist has a track more, and its line says so once the helper has read it again.
                wantPlaylists()
            case let .refused(error):
                say(Says.notAdded(error))
                // Music was told to add, and the helper could not see what came of it. Its words send the listener to the playlist,
                // so the playlists are read again: the Hi-Fi Mac's session asked for that on Dec 28, 2026. After any other refusal
                // nothing was added, and there is nothing to read.
                if error.code == Errors.notConfirmed { lookAfterAnAdd() }
            case .lost(connected: true): say(Says.addUnanswered)
            // There is no connection. One that was sent may have been done at the Mac all the same, so it is said, and the playlists
            // are read again once the helper is back. It is never sent a second time by itself: that could add the track twice. One
            // that was never sent has changed nothing, and that is said. QA's review found on Dec 28, 2026 that the two looked alike.
            case .lost:
                // Set where it went out, and never taken back here: one that was cut off is still to be looked for when the
                // next one could not be sent. The PC's session found that the second took the mark of the first away.
                if !addGoingOut { addLost = true }
                say(addGoingOut ? Says.playNotConnected : Says.addLost)
            }
            tell()
        }
        addGoingOut = false
        tell()
    }

    /// Reads the playlists again a while after an add that could not be confirmed, and not at once: the helper has looked for two
    /// seconds by then, and Music may be later than that with a track it took. The app for Android waits as long. Where the connection
    /// has gone by then, they are read on the next one.
    private func lookAfterAnAdd() {
        addLooks?.cancel()
        addLooks = clock.after(Self.looksAfterAnAdd) { [weak self] in
            guard let self else { return }
            addLooks = nil
            if link.isConnected { wantPlaylists() } else { addLost = true }
        }
    }

    /// How long after such an add the playlists are read again, in milliseconds.
    static let looksAfterAnAdd = 5_000

    // MARK: The check for updates

    /// Settings has come on show, or has gone. The helper is asked what is released as it comes, and at no other
    /// time.
    public func settings(shown: Bool) {
        settingsOnShow = shown
        if shown { wantReleases() }
    }

    /// Asks the helper which helper is released. With `fresh` the helper looks now. Nothing is fetched or
    /// installed.
    public func wantReleases(fresh: Bool = false) {
        guard !releasesAsking, link.isConnected else { return }
        releasesAsking = true
        session.request(.updates(fresh: fresh)) { [weak self] outcome in
            guard let self else { return }
            releasesAsking = false
            switch outcome {
            case let .done(reply):
                releases = reply.releases
                releasesSaid = releases == nil ? Says.noReleasesSaid : nil
                releasesUnknown = false
            case let .refused(error):
                releasesUnknown = error.isUnknownRequest
                releasesSaid = Says.noReleases(error)
                // What was found before stays when the releases could not be looked at again. Turned off, nothing is
                // said of them.
                if error.code != Errors.updatesUnavailable { releases = nil }
            case .lost(connected: true): releasesSaid = Says.unanswered(connected: true)
            case .lost: break
            }
            tell()
        }
        tell()
    }

    // MARK: What the session says

    public func linkChanged(_ link: Link) {
        self.link = link
        if link.isConnected {
            connectedAt = clock.tick()
            pictures.anew()
            covers.anew()
            // The address that answered as the helper is the one to start from next time.
            if let reached = whereabouts?.reached(), var paired = pairing, reached.host != paired.host || reached.port != paired.port {
                paired.host = reached.host
                paired.port = reached.port
                if surroundings.store.keep(paired) { pairing = paired }
            }
            forgetWhatTheLastHelperLacked()
            releasesUnknown = false
            if settingsOnShow { wantReleases() }
            homes.connected()
            queue.connected()
            passcodes.connected()
            words.connected()
            setTheClock()
            resume()
            // An asking to add went out on the connection before this one and had no answer. The playlists say what came of it.
            if addLost {
                addLost = false
                wantPlaylists()
            }
        } else {
            connectedAt = nil
            // A play sequence under way is never heard of again on another connection, nor is a track asked to play
            // next.
            plays.lost()
            nexts.lost()
            queue.lost()
            passcodes.lost()
            starWatch.forget()
            starWaiting?.cancel()
            starWaiting = nil
            // Where the app lets the connection go by itself, or the helper no longer knows it, nothing is tapped again.
            if case .looking = link {} else if said == Says.tapLost { unsay() }
        }
        tell()
    }

    public func stateChanged(_ state: RemoteState?) {
        let had = musicAnswers
        musicAnswers = state.map { $0.music.running && $0.music.allowed && !$0.says(Notices.musicNotAnswering) } ?? false
        states.came(state)
        if !had, musicAnswers { musicIsBack() }
    }

    private func show(_ state: RemoteState?) {
        turned(from: self.state, to: state)
        self.state = state
        opens.state(state)
        devices.state(state)
        // It came after all, and what was said of it would stand beside its track.
        if said == Says.musicNotOpenedYet, state?.music.running == true { unsay() }
        // The state that was waited for after a star, or one that ends the wait otherwise.
        if starWatch.state(state?.track?.artwork, favorite: state?.track?.favorite) {
            starWaiting?.cancel()
            starWaiting = nil
        }
        picture()
        words.track(state?.track.flatMap { track in
            track.artwork.map { PictureWatch.Of(ref: $0, title: track.title, artist: track.artist, album: track.album) }
        }, plays: isPlaying)
        if let state { queue.state(state) }
        tell()
    }

    public func played(_ event: PlayEvent) { plays.event(event) }
}
