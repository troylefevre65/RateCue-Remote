// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// A stand-in for Music and for the clock, behaving as Music 1.7.3 did in the trials of Dec 21, 2026:
/// a link sets the album that `play` will start, and takes a moment to do so; until then `play` does
/// nothing, as it does nothing while a track is playing; Music says "playing" before the position
/// moves; a skip changes the track a moment after it is sent, or not at all when Music does not act
/// on it; with its volume at 0 Music does not start; and it can be left "paused" with nothing loaded,
/// where stop and play do nothing.
///
/// Its shuffle is as Music's is taken to be, and was not tried against Music: while it is on, an
/// album starts on its last track and not its first, a skip goes two tracks on and not one, and a
/// playlist starts on a track other than its first. A track that is named is played all the same.
/// With `shuffleIsTheLibrarysAlone` it is what the Hi-Fi Mac's Music did on Dec 25, 2026: an album
/// started by its link plays in its order whatever the setting is, and neither while that or a
/// station plays nor after a stop does Music say how the setting stands, or take another.
///
/// A playlist played whole begins with its first track that Music does not pass over and has the
/// rest lined up, and a track of a playlist played by the command for it is alone, with nothing
/// after it: both as the Hi-Fi Mac's Music did on Dec 23, 2026.
///
/// Told through its own Remote service to play a track further on in what it has lined up, it goes
/// there in one step, and what comes after that track plays after it: as the Hi-Fi Mac's Music did
/// on Dec 25, 2026, for albums and for a playlist. It counts the tracks it has lined up, and so not
/// the ones it passes over.
///
/// A track put next plays when the playing one is skipped, and what was lined up goes on after it.
/// On Dec 22, 2026 one track put next in Music played when the track before it had ended, and a
/// track of another album came after it. Of two put next the later plays first here, as Apple's
/// guide has Play Next add to the beginning of the queue, and that was not tried in Music.
///
/// A station plays by its link alone, 0.9 seconds after it, and the link of the station that is on
/// changes nothing: both as the Hi-Fi Mac's Music did on Dec 25, 2026. What Music does with a
/// station's link while it is stopped, or paused on that station, was not tried. Here it starts a
/// station from a stop, and does nothing with the link of the one it stands paused on.
///
/// A track that Apple does not give it is gone to all the same, and it stands paused at its beginning.
/// Told to play there it stops, with nothing loaded. Both are as the Hi-Fi Mac's Music did on
/// Dec 27, 2026. What Music does with a skip there was not seen. Here it goes to the next track, and
/// is paused there as well.
public final class FakeMusic: MusicControlling, LinedUpPlaying, Pacing {
    public struct Album: Equatable {
        public let title: String
        public let tracks: [String]
        /// The lasting identifier of each track, for the tracks of a playlist. Empty for an album
        /// of the catalog, whose tracks have none here.
        public let ids: [String]
        /// The artist of its tracks, where a test needs one. Empty where it does not.
        public let artist: String

        public init(title: String, tracks: [String], ids: [String] = [], artist: String = "") {
            self.title = title
            self.tracks = tracks
            self.ids = ids
            self.artist = artist
        }

        func id(at index: Int) -> String { ids.indices.contains(index) ? ids[index] : "" }
    }

    /// What this Music's Remote service says when it is told to play a track further on.
    public enum FurtherOn: Sendable {
        case takesIt
        /// It says that it does not take it, and nothing happens.
        case refusesIt
        /// It does not know the helper, or no longer does.
        case doesNotKnowTheHelper
        /// It says nothing, and nobody knows whether it took it.
        case saysNothing
    }

    public struct Refusal: Error {}

    // How this Music behaves.
    public var albums: [String: Album] = [:]
    /// The row that is selected once a link has been opened, where it has not the track's title alone:
    /// a list of Music's has the time as well, and leaves out the name of a work.
    public var rows: [String: SelectedRow] = [:]
    /// The stations, each by its link, with the tracks it plays.
    public var stations: [String: Album] = [:]
    public var stationTakes = 0.9
    /// True for a Music that puts up an alert at a station's link, as it may about the tracks it has
    /// lined up. Whether it does was not tried.
    public var asksBeforeAStation = false
    public var linkTakes = 0.4
    public var startTakes = 0.1
    public var skipTakes = 0.3
    public var buffering = 1.2
    /// Which skip commands, counted from 1, Music does not act on.
    public var skipsNotActedOn: Set<Int> = []
    /// After this many skips have been acted on, Music stands paused on the track it reached, as
    /// the Hi-Fi Mac's Music did on Dec 23, 2026 after the eighth skip. Nil for a Music that plays on.
    public var pausesAfterSkips: Int?
    /// True for a Music that play does not take out of that pause.
    public var staysPaused = false
    private var skipsActedOn = 0
    /// The titles of the tracks that Apple does not give this Music.
    public var notGiven: Set<String> = []
    /// True for a Music that plays the track it is skipped to although it stood paused before it.
    public var playsAfterASkip = false
    /// True for a Music that stops at a skip, with nothing loaded.
    public var stopsAtASkip = false
    /// How many links Music takes no notice of, staying on the page it shows.
    public var linksNotActedOn = 0
    /// How many links Music acts on and leaves unanswered, each taking `unansweredTakes`.
    public var linksUnanswered = 0
    /// A command this Music answers with an error, such as "next".
    public var refuses: String?
    /// What every command is answered with, when set: Music not running, or not allowed.
    public var fails: MusicError?
    /// The library: tracks by their lasting identifier, and the listener's playlists.
    public var library: [LibraryEntry] = []
    public var playlists: [LibraryEntry] = []
    /// The library as it is listed whole, and the tracks of each playlist by the playlist's identifier.
    public var wholeLibrary: [LibraryTrack] = []
    public var playlistContents: [String: [LibraryEntry]] = [:]
    /// What this Music answers with when it is asked for a playlist's tracks, in place of them.
    public var playlistTracksFailWith: MusicError?
    /// Tracks of the library, by their identifier, that this Music has and does not start when told
    /// to play them.
    public var tracksThatDoNotStart: Set<String> = []
    /// Tracks, by their identifier, that this Music holds as files and has no file for.
    public var tracksWithNoFile: Set<String> = []
    /// Tracks, by their identifier, that are not ticked. A playlist played whole goes past them.
    public var tracksNotTicked: Set<String> = []
    /// Tracks of the library, by their identifier, that this Music streams from the cloud library.
    public var tracksFromTheCloud: Set<String> = []
    public var furtherOn = FurtherOn.takesIt
    /// How long this Music takes to be on a track it went straight to.
    public var goingStraightTakes = 0.4
    /// False for a Music that stays on the track that plays, whatever its Remote service said.
    public var goesFurtherOn = true
    /// True for a Music that stays where it is while the track that plays is not heard yet. Whether
    /// Music does was not tried: each time it was told, the track before had been heard.
    public var goesFurtherOnOnceHeard = false
    /// True for a Music that keeps what it is told while the track that plays is not heard yet, and
    /// goes on once it is. Whether Music does was not tried either.
    public var goesFurtherOnWhenHeard = false
    /// For how many seconds this Music stands still, once, after it was told to go on: what it is
    /// asked then is answered late, and it goes as much later.
    public var standsStillFor = 0.0
    /// How many tracks too far it goes, for a Music that counts otherwise than the helper does.
    public var goesTooFarBy = 0
    /// When above 0, a Music that is slow over its library: the whole of it takes this many seconds
    /// of real time, holding the queue it was asked on, and is then given.
    public var libraryHoldsFor = 0.0
    /// True for the state Music does not come out of.
    public var stuck = false
    /// True for a Music that is paused with nothing loaded, until it is told to stop: it then reads as stopped.
    public var pausedWithNothingLoaded = false
    /// How many questions about what is playing go unanswered, each taking this long, as a Music
    /// that has just been opened does.
    public var readsUnanswered = 0
    public var unansweredTakes = 10.0
    /// When above 0, a Music that answers nothing: every question about what is playing waits this
    /// many seconds of real time, holding the queue it was asked on, and then goes unanswered.
    public var holdsEachReadFor = 0.0
    /// When above 0, a Music that is slow and answers: every question about what is playing takes
    /// this many seconds of real time, holding the queue it was asked on, and is then answered.
    public var eachReadTakes = 0.0
    /// When above 0, a Music that is slow over its playlists: the list takes this many seconds of
    /// real time, holding the queue it was asked on, and is then given.
    public var playlistsHoldFor = 0.0
    /// How many questions about what is playing have been put, answered or not. It can be read from
    /// any thread, since a question that is being held keeps the queue that owns the rest.
    public var questionsAsked: Int {
        asked.lock()
        defer { asked.unlock() }
        return questions
    }
    private let asked = NSLock()
    private var questions = 0
    /// The picture this Music gives for the track it plays. Nil for a Music whose tracks have none.
    public var picture: Data?
    /// How far in the playing track was, in seconds, each time this Music was asked for its picture.
    public private(set) var picturesAskedAt: [Double] = []
    /// How many commands had been sent, each time this Music was asked for a picture.
    public private(set) var sentBeforeEachPicture: [Int] = []
    /// How many of the questions for a picture go unanswered, from the next one on.
    public var picturesUnanswered = 0

    // What it is doing.
    public private(set) var clock = 0.0
    public private(set) var state = PlayerState.stopped
    public var volume = 100
    public var shuffle = false
    /// True for a Music whose shuffle is a setting for the library, as the Hi-Fi Mac's is. While a
    /// station or an album of Apple Music is on, and after a stop until something of the library is
    /// begun, it says "off" and lets a setting sent to it go by.
    public var shuffleIsTheLibrarysAlone = false
    /// False for a Music that does not say how its shuffle stands.
    public var saysItsShuffle = true
    /// For how long after a track has begun this Music goes on saying "off", whatever its shuffle is.
    public var saysItsShuffleAfter = 0.0
    /// True for a Music that lets every setting of its shuffle go by.
    public var keepsItsShuffle = false
    /// The same for its repeat.
    public var keepsItsRepeat = false
    /// How long after a setting Music goes on saying the one before it, in seconds.
    public var saysASettingAfter = 0.0
    /// The setting before the last one, and when that was sent.
    private var shuffleBefore: (on: Bool, until: Double)?
    /// True while what is on, or was on before the stop, is a station or an album of Apple Music.
    private var isOnTheCatalog = false
    /// Whether what is on is played shuffled.
    private var playsShuffled: Bool { shuffle && !(shuffleIsTheLibrarysAlone && isOnTheCatalog) }
    private var shuffleSaid: Bool? {
        guard saysItsShuffle else { return nil }
        if let current, clock - current.since < saysItsShuffleAfter { return false }
        if let shuffleBefore, clock < shuffleBefore.until { return shuffleBefore.on }
        return playsShuffled
    }
    /// Music's repeat. With it at one, a track that ends begins again.
    public var repeats = SongRepeat.off
    /// False for a Mac that has not let the helper use Music's window.
    public var windowAllowed = true
    /// True while this Music stands in an alert of its own. It then starts nothing it is told to play.
    public var showsAnAlert = false
    /// The play, counted from 1, at which this Music puts up an alert, as the Hi-Fi Mac's did at the
    /// first play of a morning. Nil for a Music that puts none up.
    public var alertComesAtPlay: Int?
    private var playsTaken = 0
    /// The titles put next and not yet played, the next to play first.
    public var linedUpNext: [String] { queued.map(\.title) }
    private var queued: [(title: String, album: String, persistentID: String, catalog: Bool)] = []
    /// Where the list that was playing goes on, once what was put next has played.
    private var goesOnAt: (album: Album, index: Int)?
    public private(set) var commands: [String] = []
    /// The album `play` starts: the one on the page Music shows.
    public var shown: Album?
    private var current: (album: Album, index: Int, since: Double, persistentID: String, catalog: Bool)? {
        // Any other change of track ends what `begin` set.
        didSet {
            began = nil
            if let current { isOnTheCatalog = current.catalog }
        }
    }
    /// Set by `begin`: where the track was when it began here, the real time then when it goes on
    /// from there by itself, and how long the track is.
    private var began: (at: Double, real: Double?, length: Double?)?
    private var skipCommands = 0
    private var pending: [(at: Double, change: () -> Void)] = []

    public init() {}

    /// Starts this Music playing `album`, as when the listener already has something on.
    public func startPlaying(_ album: Album) {
        shown = album
        state = .playing
        current = (album, 0, clock - 60, "", true)
    }

    /// Has this Music on track `index` of `album`, `position` seconds in, as when a track has only
    /// just begun. With `moving` the track goes on from there with the real clock and not with this
    /// one's, as a track does while the helper keeps a request waiting for it. `length` is how long
    /// the track is. With `libraryID` it is the track of the library that has that identifier, and
    /// without it one of the catalog. Another change of track ends it.
    public func begin(
        _ album: Album, track index: Int = 0, at position: Double, length: Double? = nil, moving: Bool = true, state: PlayerState = .playing,
        libraryID: String = ""
    ) {
        shown = album
        self.state = state
        current = (album, index, clock, libraryID, libraryID.isEmpty)
        began = (position, moving && state == .playing ? ProcessInfo.processInfo.systemUptime : nil, length)
    }

    /// What is playing, with nothing noted and nothing held.
    private func playing() -> NowPlaying {
        guard let current else { return NowPlaying(state: state, volume: volume, shuffle: shuffleSaid, repeats: repeats) }
        var position = state == .playing ? max(0, clock - current.since - buffering) : 0
        if let began { position = began.at + (began.real.map { ProcessInfo.processInfo.systemUptime - $0 } ?? 0) }
        let albumNumber = (Array(albums.values) + stations.values).map(\.title).sorted().firstIndex(of: current.album.title) ?? 9
        let databaseID = (albumNumber + 1) * 1_000 + current.index
        return NowPlaying(state: state, position: position, track: TrackInfo(
            title: current.album.tracks[current.index], artist: current.album.artist, album: current.album.title, duration: began?.length,
            databaseID: databaseID, persistentID: current.persistentID,
            fromCatalog: current.catalog, fromTheCloud: tracksFromTheCloud.contains(current.persistentID),
            favorite: saysFavorites ? favorites.contains(databaseID) : nil
        ), volume: volume, shuffle: shuffleSaid, repeats: repeats)
    }

    /// The picture of the playing track, as `MusicApp.artwork(ofTrack:)` gives it. Music is not asked
    /// for a picture when the track that plays is another than the one asked about.
    public func artwork(ofTrack databaseID: Int) throws -> PictureTiming.Answer {
        if let fails { throw fails }
        let now = playing()
        guard let track = now.track, track.databaseID == databaseID else { return .otherTrack }
        picturesAskedAt.append(now.position ?? 0)
        sentBeforeEachPicture.append(sent.count)
        if picturesUnanswered > 0 {
            picturesUnanswered -= 1
            throw MusicError.timedOut
        }
        return picture.map { .picture($0) } ?? .none
    }

    // MARK: Pacing

    public func now() -> Double { clock }

    public func sleep(_ seconds: Double) {
        clock += seconds
        let due = pending.filter { $0.at <= clock }.sorted { $0.at < $1.at }
        pending.removeAll { $0.at <= clock }
        due.forEach { $0.change() }
    }

    // MARK: MusicControlling

    /// What happens each time this Music is asked what plays, before it answers.
    public var whenItIsAsked: (() -> Void)?

    public func nowPlaying() throws -> NowPlaying {
        asked.lock()
        questions += 1
        asked.unlock()
        whenItIsAsked?()
        try note("now")
        if holdsEachReadFor > 0 {
            Thread.sleep(forTimeInterval: holdsEachReadFor)
            throw MusicError.timedOut
        }
        if eachReadTakes > 0 { Thread.sleep(forTimeInterval: eachReadTakes) }
        if standsStillFor > 0, sent.last?.hasPrefix("further on") == true {
            let still = standsStillFor
            standsStillFor = 0
            clock += still
            pending = pending.map { ($0.at + still, $0.change) }
        }
        if readsUnanswered > 0, state == .playing || !pending.isEmpty {
            readsUnanswered -= 1
            sleep(unansweredTakes)
            throw MusicError.timedOut
        }
        if stuck || pausedWithNothingLoaded { return NowPlaying(state: .paused, volume: volume, shuffle: shuffleSaid, repeats: repeats) }
        return playing()
    }

    public func openLocation(_ link: MusicLink) throws {
        try note("open \(link.text)")
        act(on: link)
        guard linksUnanswered > 0 else { return }
        linksUnanswered -= 1
        sleep(unansweredTakes)
        throw MusicError.timedOut
    }

    private func act(on link: MusicLink) {
        if linksNotActedOn > 0 {
            linksNotActedOn -= 1
            return
        }
        if let station = stations[link.text] {
            guard current?.album != station else { return }
            if asksBeforeAStation { showsAnAlert = true }
            pending.append((clock + stationTakes, {
                guard !self.showsAnAlert, !self.stuck, self.volume > 0 else { return }
                self.state = .playing
                self.current = (station, 0, self.clock, "", true)
            }))
            return
        }
        guard let album = albums[link.text] else { return }
        // Music leaves the page it showed at once, and has nothing to play until the new one has loaded.
        shown = nil
        pending.append((clock + linkTakes, { self.shown = album }))
    }

    /// How long this Music takes over a stop, by the real clock.
    public var holdsAStopFor = 0.0

    public func stop() throws {
        try note("stop")
        if holdsAStopFor > 0 { Thread.sleep(forTimeInterval: holdsAStopFor) }
        pausedWithNothingLoaded = false
        guard !stuck else { return }
        state = .stopped
        current = nil
    }

    public func play() throws {
        try note("play")
        playsTaken += 1
        if let at = alertComesAtPlay, playsTaken >= at { showsAnAlert = true }
        guard !showsAnAlert else { return }
        guard !stuck, volume > 0 else { return }
        if state == .paused, let current {
            guard !staysPaused, !letsGoOfItsTrack() else { return }
            state = .playing
            // The track begins when it is taken up, as a track that stood paused at its start does.
            self.current = (current.album, current.index, clock, current.persistentID, current.catalog)
            return
        }
        guard state != .playing else { return }
        pending.append((clock + startTakes, {
            guard let album = self.shown else { return }
            self.state = .playing
            self.current = (album, self.shuffle && !self.shuffleIsTheLibrarysAlone ? album.tracks.count - 1 : 0, self.clock, "", true)
        }))
    }

    /// The tracks of a playlist that this Music plays when it plays the playlist, in their order.
    private func lineUp(ofPlaylist persistentID: String) -> Album {
        let tracks = (playlistContents[persistentID] ?? []).filter {
            !tracksNotTicked.contains($0.persistentID) && !tracksWithNoFile.contains($0.persistentID)
        }
        return Album(title: "", tracks: tracks.map(\.title), ids: tracks.map(\.persistentID))
    }

    public func pause() throws {
        try note("pause")
        if state == .playing { state = .paused }
    }

    public func nextTrack() throws {
        try note("next")
        skipCommands += 1
        guard !skipsNotActedOn.contains(skipCommands) else { return }
        pending.append((clock + skipTakes, {
            guard let current = self.current else { return }
            guard !self.stopsAtASkip else {
                self.state = .stopped
                self.current = nil
                return
            }
            defer {
                if self.playsAfterASkip { self.state = .playing }
                if let reached = self.current, self.notGiven.contains(reached.album.tracks[reached.index]) { self.state = .paused }
            }
            if !self.queued.isEmpty {
                // What was put next comes before anything else, and the list is kept for after it.
                if self.goesOnAt == nil { self.goesOnAt = (current.album, current.index + 1) }
                let next = self.queued.removeFirst()
                self.current = (Album(title: next.album, tracks: [next.title]), 0, self.clock, next.persistentID, next.catalog)
                return
            }
            if let goesOn = self.goesOnAt {
                self.goesOnAt = nil
                guard goesOn.index < goesOn.album.tracks.count else { return }
                self.current = (goesOn.album, goesOn.index, self.clock, "", true)
                return
            }
            if self.playsShuffled, current.album.tracks.count > 2 {
                let place = (current.index + 2) % current.album.tracks.count
                self.current = (current.album, place, self.clock, current.album.id(at: place), current.catalog)
                return
            }
            guard current.index + 1 < current.album.tracks.count else { return }
            self.current = (current.album, current.index + 1, self.clock, current.album.id(at: current.index + 1), current.catalog)
            self.skipsActedOn += 1
            if self.skipsActedOn == self.pausesAfterSkips { self.state = .paused }
        }))
    }

    public func playPause() throws {
        try note("playpause")
        if state == .playing { state = .paused } else if state == .paused, !letsGoOfItsTrack() { state = .playing }
    }

    /// Whether it stands at a track that Apple does not give it. Told to play there, it stops.
    private func letsGoOfItsTrack() -> Bool {
        guard let current, notGiven.contains(current.album.tracks[current.index]) else { return false }
        state = .stopped
        self.current = nil
        return true
    }

    public func backTrack() throws { try note("back") }
    public func previousTrack() throws { try note("previous") }
    public func seek(to seconds: Double) throws { try note("seek \(seconds)") }

    public func setVolume(_ percent: Int) throws {
        try note("volume \(percent)")
        volume = percent
    }

    public func setShuffle(_ on: Bool) throws {
        try note(on ? "shuffle on" : "shuffle off")
        guard !keepsItsShuffle, !(shuffleIsTheLibrarysAlone && isOnTheCatalog) else { return }
        shuffleBefore = (shuffle, clock + saysASettingAfter)
        shuffle = on
    }

    public func setRepeat(_ mode: SongRepeat) throws {
        try note("repeat \(mode.rawValue)")
        if !keepsItsRepeat { repeats = mode }
    }

    /// The tracks this listener has marked as favourites, by their database identifiers.
    public var favorites: Set<Int> = []
    /// False for a Music that does not say whether a track is a favourite.
    public var saysFavorites = true

    public func setFavorite(_ on: Bool, ofTrack databaseID: Int) throws -> Bool {
        try note("favourite \(on ? "on" : "off") \(databaseID)")
        guard try nowPlaying().track?.databaseID == databaseID else { return false }
        if on { favorites.insert(databaseID) } else { favorites.remove(databaseID) }
        return true
    }

    /// When set, what this Music says to every track it is told to add to a playlist: its own
    /// error number, as when it will not take a track of the catalog.
    public var refusesToAddWith: Int?

    /// True for a Music that plays a track of Apple Music from outside the library. It adds the
    /// track to no playlist until the track has been asked into the library and has arrived there.
    public var playsFromOutsideTheLibrary = false
    /// How long this Music takes to have a track in the library once it is asked in.
    public var takesIntoTheLibraryIn = 3.0
    /// When set, what this Music says to a track it is asked to take into the library.
    public var refusesTheLibraryWith: Int?
    /// When each track that was asked into the library is there, by the lasting identifier of the library's copy of
    /// it. The track's database identifier would not do: a test has another track under the same number.
    public private(set) var inTheLibraryFrom: [String: Double] = [:]

    public func addToLibrary(trackWithDatabaseID databaseID: Int) throws -> LibraryAddition {
        try note("library \(databaseID)")
        guard let track = try nowPlaying().track, track.databaseID == databaseID else { return .otherTrack }
        if let refusesTheLibraryWith { return .refused(refusesTheLibraryWith) }
        let asked = copy(of: track)
        if inTheLibraryFrom[asked] == nil { inTheLibraryFrom[asked] = clock + takesIntoTheLibraryIn }
        if isSilentAt == .intoTheLibrary { throw MusicError.timedOut }
        return .asked
    }

    /// What else this library has under the title, the artist and the album of whatever plays from outside it.
    public var otherEditions: [LibraryTwin] = []
    /// The library lists those before the track that was asked into it, or after it.
    public var listsOtherEditionsFirst = true
    /// When set, the error this Music gives to the question what its library has of a track.
    public var libraryLookFailsWith: Int?
    /// When set, the error this Music gives to the question whether a playlist has a track, once it has been told
    /// to add this many.
    public var playlistLookFailsWith: (number: Int, afterAdding: Int)?
    /// What of an addition this Music leaves unanswered. It carries out what it is told all the same.
    public enum Silence: CaseIterable, Sendable { case libraryLook, playlistLook, intoTheLibrary, add }
    public var isSilentAt: Silence?
    /// True for a Music that gives no error and adds nothing.
    public var addsNothing = false
    /// When set, the error this Music gives to an add that it carries out all the same, as when the connection to it
    /// ends while the add is out.
    public var addsAndGivesTheError: Int?
    /// How long this Music takes to show in a playlist what it added.
    public var showsWhatItAddedAfter = 0.0
    private var added: [(playlist: String, track: String, at: Double)] = []

    /// The library's copy of a track. One with no lasting identifier here is known by its title and its album.
    private func copy(of track: TrackInfo) -> String {
        track.persistentID.isEmpty ? String(format: "%016llX", UInt64(abs((track.title + "|" + track.album).hashValue % 0xFFFF_FFFF))) : track.persistentID
    }

    public func addable(trackWithDatabaseID databaseID: Int) throws -> AddableTrack {
        guard let track = try nowPlaying().track, track.databaseID == databaseID else { return .otherTrack }
        if isSilentAt == .libraryLook { throw MusicError.timedOut }
        guard playsFromOutsideTheLibrary else { return .ofTheLibrary(persistentID: copy(of: track)) }
        if let libraryLookFailsWith { return .unsure(libraryLookFailsWith) }
        let isThere = (inTheLibraryFrom[copy(of: track)] ?? .infinity) <= clock
        let its = isThere ? [LibraryTwin(persistentID: copy(of: track), duration: track.duration ?? 0)] : []
        return .fromOutside(duration: track.duration ?? 0, twins: listsOtherEditionsFirst ? otherEditions + its : its + otherEditions)
    }

    public func look(intoPlaylist playlistID: String, forTrack persistentID: String?) throws -> PlaylistLook {
        if isSilentAt == .playlistLook { throw MusicError.timedOut }
        guard let playlist = playlists.first(where: { $0.persistentID == playlistID }) else { return .noSuchPlaylist }
        guard playlist.takesTracks else { return .takesNoTracks }
        guard let persistentID else { return .hasNot }
        if let playlistLookFailsWith, added.count >= playlistLookFailsWith.afterAdding { return .unsure(playlistLookFailsWith.number) }
        guard (playlistContents[playlistID] ?? []).contains(where: { $0.persistentID == persistentID }) else { return .hasNot }
        return added.contains { $0.playlist == playlistID && $0.track == persistentID && clock < $0.at + showsWhatItAddedAfter } ? .hasNot : .has
    }

    public func addToPlaylist(_ playlistID: String, track persistentID: String?, whilePlaying databaseID: Int) throws -> PlaylistAddition {
        try note("add \(persistentID ?? String(databaseID)) to \(playlistID)")
        let track = try nowPlaying().track
        if persistentID == nil, track?.databaseID != databaseID { return .otherTrack }
        if let refusesToAddWith { return .refused(refusesToAddWith) }
        guard let track, playlists.contains(where: { $0.persistentID == playlistID && $0.takesTracks }) else { return .refused(-1728) }
        let id = persistentID ?? copy(of: track)
        added.append((playlistID, id, clock))
        if !addsNothing {
            playlistContents[playlistID, default: []].append(LibraryEntry(persistentID: id, title: track.title, artist: track.artist, album: track.album))
        }
        if isSilentAt == .add { throw MusicError.timedOut }
        if let addsAndGivesTheError { return .refused(addsAndGivesTheError) }
        return .taken
    }

    public func playNext(_ item: NextItem) throws {
        switch item {
        case let .catalog(link, row):
            try note("play next \(link.text)")
            guard windowAllowed else { throw MusicError.windowNotAllowed }
            guard let album = albums[link.text], album.tracks.contains(row.title), row.isShown(by: rows[link.text] ?? SelectedRow(texts: [row.title])) else {
                throw MusicError.window("The track did not come up in Music's window.")
            }
            queued.insert((row.title, album.title, "", true), at: 0)
        case let .library(persistentID):
            try note("play next library \(persistentID)")
            guard windowAllowed else { throw MusicError.windowNotAllowed }
            guard let track = libraryTrack(persistentID) else { throw Self.cannotGet("track 1 of library playlist 1", persistentID) }
            queued.insert((track.title, track.album, persistentID, false), at: 0)
        case let .playlistTrack(playlistID, trackID):
            try note("play next playlist \(playlistID) track \(trackID)")
            guard windowAllowed else { throw MusicError.windowNotAllowed }
            guard let track = playlistContents[playlistID]?.first(where: { $0.persistentID == trackID }) else {
                throw Self.cannotGet("track 1 of user playlist 1", trackID)
            }
            queued.insert((track.title, track.album, trackID, false), at: 0)
        }
    }

    public func userPlaylists() throws -> [LibraryEntry] {
        try note("playlists")
        if playlistsHoldFor > 0 { Thread.sleep(forTimeInterval: playlistsHoldFor) }
        return playlists
    }

    public func libraryTracks() throws -> [LibraryTrack] {
        try note("library")
        if libraryHoldsFor > 0 { Thread.sleep(forTimeInterval: libraryHoldsFor) }
        return wholeLibrary
    }

    public func playlistTracks(persistentID: String) throws -> PlaylistContents {
        try note("playlist tracks \(persistentID)")
        if let playlistTracksFailWith { throw playlistTracksFailWith }
        guard let playlist = playlists.first(where: { $0.persistentID == persistentID }) else { throw Self.cannotGet("user playlist 1", persistentID) }
        return PlaylistContents(persistentID: persistentID, title: playlist.title, tracks: playlistContents[persistentID] ?? [])
    }

    public func playPlaylistTrack(playlistID: String, trackID: String, index: Int) throws {
        try note("play playlist \(playlistID) from \(trackID) at \(index)")
        guard let item = playlistContents[playlistID]?.first(where: { $0.persistentID == trackID }) else {
            throw Self.cannotGet("track 1 of user playlist 1", trackID)
        }
        guard !stuck, volume > 0 else { return }
        pending.append((clock + startTakes, {
            self.state = .playing
            self.current = (Album(title: item.album, tracks: [item.title]), 0, self.clock, item.persistentID, false)
        }))
    }

    /// What happens while this Music is asked whether it has what was chosen, which can take the real one
    /// seconds.
    public var whileItCounts: (() -> Void)?

    public func tracksToPlay(for reference: ItemReference) throws -> Int {
        whileItCounts?()
        switch reference {
        case let .library(persistentID):
            try note("look for library \(persistentID)")
            guard libraryTrack(persistentID) != nil else { throw Self.cannotGet("track 1 of library playlist 1", persistentID) }
            if tracksWithNoFile.contains(persistentID) { throw MusicError.trackHasNoFile }
            return 1
        case let .playlist(persistentID):
            try note("look for playlist \(persistentID)")
            guard playlists.contains(where: { $0.persistentID == persistentID }) else { throw Self.cannotGet("user playlist 1", persistentID) }
            return playlistContents[persistentID]?.count ?? 0
        case let .playlistTrack(playlistID, trackID, _):
            try note("look for playlist \(playlistID) track \(trackID)")
            guard playlists.contains(where: { $0.persistentID == playlistID }) else { throw Self.cannotGet("user playlist 1", playlistID) }
            guard playlistContents[playlistID]?.contains(where: { $0.persistentID == trackID }) == true else {
                throw Self.cannotGet("track 1 of user playlist 1", trackID)
            }
            if tracksWithNoFile.contains(trackID) { throw MusicError.trackHasNoFile }
            return 1
        case .catalog, .librarySet, .catalogArtist, .station: return 0
        }
    }

    /// The error Music answers with when it has nothing for what was asked.
    private static func cannotGet(_ what: String, _ persistentID: String) -> MusicError {
        .failed(number: -1_728, message: "Can\u{2019}t get \(what) whose persistent ID = \"\(persistentID)\".")
    }

    private func libraryTrack(_ persistentID: String) -> LibraryEntry? {
        library.first { $0.persistentID == persistentID } ?? wholeLibrary.first { $0.persistentID == persistentID }
            .map { LibraryEntry(persistentID: $0.persistentID, title: $0.title, artist: $0.artist, album: $0.album) }
    }

    public func playLibraryTrack(persistentID: String) throws {
        try note("play library \(persistentID)")
        guard let item = libraryTrack(persistentID) else { throw Self.cannotGet("track 1 of library playlist 1", persistentID) }
        guard !stuck, volume > 0, !tracksThatDoNotStart.contains(persistentID) else { return }
        pending.append((clock + startTakes, {
            self.state = .playing
            self.current = (Album(title: item.album, tracks: [item.title]), 0, self.clock, item.persistentID, false)
        }))
    }

    public func playPlaylist(persistentID: String) throws {
        try note("play playlist \(persistentID)")
        guard let playlist = playlists.first(where: { $0.persistentID == persistentID }) else { throw Self.cannotGet("user playlist 1", persistentID) }
        // A playlist with nothing in it starts nothing. What the real Music does with one was not tried.
        guard !stuck, volume > 0, playlistContents[persistentID]?.isEmpty == false else { return }
        _ = playlist
        pending.append((clock + startTakes, {
            // The tracks Music does not pass over, from the first of them, or from the last while
            // its shuffle is on, as an album is here.
            let list = self.lineUp(ofPlaylist: persistentID)
            guard !list.tracks.isEmpty else { return }
            let place = self.shuffle ? list.tracks.count - 1 : 0
            self.state = .playing
            self.current = (list, place, self.clock, list.id(at: place), false)
        }))
    }

    // MARK: LinedUpPlaying

    public func canPlayFurtherOn() -> Bool { furtherOn != .doesNotKnowTheHelper }

    public func play(furtherOnBy places: Int) throws -> Bool {
        try note("further on by \(places)")
        switch furtherOn {
        case .refusesIt: return false
        case .doesNotKnowTheHelper: throw UpNextFailure.notPaired
        case .takesIt, .saysNothing: break
        }
        let heard = (playing().position ?? 0) > 0
        if goesFurtherOnOnceHeard, !heard { return true }
        let from = goesFurtherOnWhenHeard && !heard ? (current?.since ?? clock) + buffering : clock
        pending.append((from + goingStraightTakes, {
            let further = places + self.goesTooFarBy
            guard self.goesFurtherOn, let current = self.current, current.album.tracks.indices.contains(current.index + further) else { return }
            let place = current.index + further
            self.state = .playing
            self.current = (current.album, place, self.clock, current.album.id(at: place), current.catalog)
        }))
        if furtherOn == .saysNothing { throw UpNextFailure.noAnswer("Music's Remote service did not answer") }
        return true
    }

    /// The commands sent, without the questions about what is playing.
    public var sent: [String] { commands.filter { $0 != "now" } }

    private func note(_ command: String) throws {
        commands.append(command)
        if let fails { throw fails }
        if let refuses, command.hasPrefix(refuses) { throw Refusal() }
    }
}
