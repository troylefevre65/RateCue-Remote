// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import ImageIO
import Network
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Apple's image host, answered with one small picture and keeping what it was asked for.
final class FakeCovers: CoverFetching, @unchecked Sendable {
    private let picture: Data
    private let lock = NSLock()
    private var kept: [String] = []
    private var failing = false

    init(picture: Data = Rig.png) { self.picture = picture }

    /// Each asking, as the size and the address.
    var asked: [String] {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }

    /// True for a host that answers 503.
    var fails: Bool {
        get { lock.lock(); defer { lock.unlock() }; return failing }
        set { lock.lock(); failing = newValue; lock.unlock() }
    }

    func cover(at address: String, side: Int) throws -> Data {
        lock.lock()
        kept.append("\(side)|\(address)")
        let failing = self.failing
        lock.unlock()
        if failing { throw CoverAddress.Failure.status(503) }
        return picture
    }
}

/// Music's own Remote service, asked for the picture of the track that plays.
final class FakePlayingPicture: PlayingPictureReading, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: Result<PictureTiming.Answer, UpNextFailure>
    private var kept: [Int] = []

    init(_ answer: Result<PictureTiming.Answer, UpNextFailure> = .success(.picture(Rig.png))) { self.answer = answer }

    func set(_ new: Result<PictureTiming.Answer, UpNextFailure>) {
        lock.lock()
        answer = new
        lock.unlock()
    }

    /// The tracks it was asked about, each by its number.
    var asked: [Int] {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }

    func playingPicture(of track: TrackInfo) throws -> PictureTiming.Answer {
        lock.lock()
        kept.append(track.databaseID)
        let answer = self.answer
        lock.unlock()
        return try answer.get()
    }
}

/// The catalog, answered from fixed values and counting what it is asked.
final class FakeCatalog: CatalogSearching {
    static let album = CatalogAlbum(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", tracks: [
        CatalogTrack(trackID: 1, albumID: 193085545, title: "Blue Rondo À la Turk", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 1, artworkURL: cover),
        CatalogTrack(trackID: 2, albumID: 193085545, title: "Strange Meadow Lark", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 2, artworkURL: cover),
        CatalogTrack(trackID: 3, albumID: 193085545, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 3, artworkURL: cover)
    ])
    /// The address the search service gives for that album's cover, in the form its addresses have.
    static let cover = "https://is1-ssl.mzstatic.com/image/thumb/Music/aa/bb/cc/cover.jpg/100x100bb.jpg"

    private let lock = NSLock()
    private var asked = 0
    var questions: Int {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    private func count() {
        lock.lock()
        asked += 1
        lock.unlock()
    }

    private var failing = false
    /// True for a search service that does not answer a search for songs.
    var fails: Bool {
        get { lock.lock(); defer { lock.unlock() }; return failing }
        set { lock.lock(); failing = newValue; lock.unlock() }
    }

    private var leaving = false
    /// True for a search service that leaves the album out of its searches, for songs and for
    /// albums, and has it in the list of its artist's albums, as Apple's was seen to on Dec 25, 2026.
    var leavesOut: Bool {
        get { lock.lock(); defer { lock.unlock() }; return leaving }
        set { lock.lock(); leaving = newValue; lock.unlock() }
    }

    /// The songs whose title has the text in it, and those whose title is in the text, as when a
    /// track is asked for by its title, its artist and its album in one.
    func songs(matching text: String, limit: Int) throws -> [CatalogTrack] {
        count()
        if fails { throw SearchService.Failure.noAnswer("the stand-in is set not to answer") }
        if leavesOut { return [] }
        return Array(Self.album.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(text) || text.localizedCaseInsensitiveContains($0.title)
        }.prefix(limit))
    }

    func albums(matching text: String, limit: Int) throws -> [CatalogAlbumSummary] {
        count()
        if leavesOut { return [] }
        return [CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 3, artworkURL: Self.cover)]
    }

    func artists(matching text: String, limit: Int, while wanted: () -> Bool) throws -> [CatalogArtistSummary] {
        count()
        return [CatalogArtistSummary(artistID: 120199, name: "The Dave Brubeck Quartet", genre: "Jazz")]
    }

    func albums(ofArtist artistID: Int) throws -> CatalogArtistAlbums {
        count()
        guard artistID == 120199 else { throw CatalogParser.Failure.noArtist }
        return CatalogArtistAlbums(artistID: 120199, name: "The Dave Brubeck Quartet", albums: [
            CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 3, artworkURL: Self.cover)
        ])
    }

    private var givenUp = 0
    /// How many questions for an album were given up before this search service answered them.
    var albumsGivenUp: Int {
        lock.lock()
        defer { lock.unlock() }
        return givenUp
    }

    private var holding = 0.0
    /// For how many seconds of real time this search service holds back its answer to the next question
    /// for an album. The one after it is answered at once.
    var holdsTheNextAlbumFor: Double {
        get { lock.lock(); defer { lock.unlock() }; return holding }
        set { lock.lock(); holding = newValue; lock.unlock() }
    }

    func album(_ albumID: Int, while wanted: () -> Bool) throws -> CatalogAlbum {
        count()
        let until = Clocks.continuous() + holdsTheNextAlbumFor
        holdsTheNextAlbumFor = 0
        while Clocks.continuous() < until {
            guard wanted() else {
                lock.lock()
                givenUp += 1
                lock.unlock()
                throw SearchService.Failure.givenUp
            }
            Thread.sleep(forTimeInterval: 0.01)
        }
        guard albumID == Self.album.albumID else { throw CatalogParser.Failure.noAlbum }
        return Self.album
    }

    func albums(numbered albumIDs: [Int]) throws -> [CatalogAlbumSummary] {
        count()
        guard albumIDs.contains(Self.album.albumID) else { return [] }
        return [CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 3, artworkURL: Self.cover)]
    }

    // Its songs and albums carry no number of an artist, so nobody's list is asked for with them.
    func songs(ofArtists artistIDs: [Int], limit: Int, while wanted: () -> Bool) throws -> [Int: [CatalogTrack]] { count(); return [:] }
    func albums(ofArtists artistIDs: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]] { count(); return [:] }
    func songs(ofAlbums albumIDs: [Int], while wanted: () -> Bool) throws -> [CatalogTrack] { count(); return [] }
}

/// RateCue's status as a RateCue writes it that knows the level Music gives the track, and how the track
/// was mastered.
final class SaidByRateCue: @unchecked Sendable {
    private let lock = NSLock()
    private var level: Int
    private var loudness: Double?

    init(level: Int, loudness: Double? = nil) {
        self.level = level
        self.loudness = loudness
    }

    func set(level: Int) { lock.withLock { self.level = level } }
    func set(loudness: Double) { lock.withLock { self.loudness = loudness } }

    var status: RateCueStatus? {
        let (level, loudness) = lock.withLock { (self.level, self.loudness) }
        let master = loudness.map { ", \"masterLoudness\": \($0), \"masterTruePeak\": 0.5" } ?? ""
        return try? RateCueStatus.parse(Data("""
            {"schemaVersion": 2, "snapshotAt": "2026-12-26T12:00:00Z", "processIdentifier": 1, "musicVolume": 100,
             "soundCheckLevel": \(level), "switchesDevice": true, "deviceRateHz": 44100, "deviceBitDepth": 24\(master)}
            """.utf8))
    }
}

/// A helper with a stand-in for Music, listening on a port of its own on this Mac.
final class Rig {
    static let token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    /// The smallest PNG: one pixel.
    static let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!

    /// One certificate for all the tests, made by the system's openssl in a folder of its own. It is
    /// in memory once it is loaded, and the folder goes: each run of the tests used to leave one.
    static let identity: HelperIdentity = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-tests-\(ProcessInfo.processInfo.processIdentifier)")
        defer { try? FileManager.default.removeItem(at: folder) }
        return try! HelperIdentity.loadOrMake(in: folder)
    }()

    /// Whether Home is turned on at the Mac, as the helper was last told to keep it.
    final class HomeSwitch: @unchecked Sendable {
        struct NotKept: Error {}

        private let lock = NSLock()
        private var on = false
        private var fails = false

        var isOn: Bool {
            lock.lock()
            defer { lock.unlock() }
            return on
        }

        func set(_ new: Bool) {
            lock.lock()
            on = new
            lock.unlock()
        }

        /// From here on, what is chosen cannot be kept, as when the helper's folder cannot be written.
        func failFromNowOn() {
            lock.lock()
            fails = true
            lock.unlock()
        }

        func keep(_ new: Bool) throws {
            lock.lock()
            defer { lock.unlock() }
            if fails { throw NotKept() }
            on = new
        }
    }

    /// The stations kept at the Mac, which the helper reads from a file at each asking.
    final class Stations: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [KeptStation]

        init(_ list: [KeptStation]) { self.list = list }

        var kept: [KeptStation] {
            get {
                lock.lock()
                defer { lock.unlock() }
                return list
            }
            set {
                lock.lock()
                list = newValue
                lock.unlock()
            }
        }
    }

    let homeSwitch = HomeSwitch()
    let stations: Stations
    /// Whether the check for updates is turned on at the Mac, kept as the Home switch is.
    let updatesSwitch = HomeSwitch()
    let music: FakeMusic
    let catalog = FakeCatalog()
    let musicQueue = DispatchQueue(label: "test.music")
    let serverQueue = DispatchQueue(label: "test.server")
    let server: RemoteServer
    let runtime: HelperRuntime
    let port: UInt16
    private let kept = NSLock()
    private var keptHandsets = HandsetList()
    /// The list of handsets as the helper last asked for it to be kept.
    var handsets: HandsetList {
        kept.lock()
        defer { kept.unlock() }
        return keptHandsets
    }

    init(
        music: FakeMusic = FakeMusic(), handsets: HandsetList = HandsetList(), helloWithin: Double? = nil, commandWithin: Double? = nil,
        looksOnFor: Double? = nil,
        libraryKeptFor: Double? = nil, libraryFreshAfter: Double? = nil, playTurnsShuffleOff: Bool? = nil,
        pictureAfter: Double = 0, pictureKeptFor: Double? = nil, pictureGoodFor: Double? = nil,
        pictureAfterFromTheCloud: Double? = nil, pictureQuietFor: Double = 0, pictureNotAskedAgainFor: Double? = nil,
        stations: [KeptStation] = [],
        home: (any HomeProviding)? = nil, homeOn: Bool = true, homeKeptFor: Double? = nil,
        homeNotAskedAgainFor: Double? = nil, homeGivesOnlyWhatPlays: Bool? = nil, playEndsRepeatOfOne: Bool? = nil,
        covers: (any CoverFetching)? = nil,
        releases: (any ReleaseLooking)? = nil, installed: InstalledHelper? = nil, updatesFreshAfter: Double? = nil,
        updatesNotAskedAgainFor: Double? = nil, upNext: (any UpNextReading)? = nil, playingPicture: (any PlayingPictureReading)? = nil,
        straight: (any LinedUpPlaying)? = nil, musicPairing: (() throws -> any MusicPairing)? = nil, musicPairingOpenFor: Double? = nil, musicLetsInWithin: Double? = nil,
        door: Door? = nil, musicOpenedWithin: Double? = nil, musicComesWithin: Double? = nil,
        search: (any CatalogSearching)? = nil, originalsWithin: Double? = nil, originalsUntil: Double? = nil,
        libraryNumbers: (any LibraryNumbering)? = nil, libraryNumbersWaitedFor: Double? = nil, libraryNumbersKeptFor: Double? = nil,
        libraryNumbersNotAskedAgainFor: Double? = nil, lyrics: (any LyricsService)? = nil,
        lastWake: (() -> Double)? = nil, saySomebodyIsThere: (() -> Bool)? = nil, levelSettlesAfter: Double? = nil,
        clock: (() -> Date)? = nil, rateCue: @escaping () -> RateCueStatus? = { nil }
    ) throws {
        self.music = music
        self.stations = Stations(stations)
        let fake = FakeMusic.Album(title: "Time Out", tracks: FakeCatalog.album.tracks.map(\.title))
        music.albums = [MusicLink.album(193085545)!.text: fake, MusicLink.album(193085545, track: 3)!.text: fake]
        music.library = [LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")]
        music.playlists = [LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 12, takesTracks: true)]
        music.playlistContents = ["00000000000000AB": [
            LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue"),
            LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")
        ]]
        music.wholeLibrary = [
            LibraryTrack(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", genre: "Jazz", trackNumber: 3),
            LibraryTrack(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", genre: "Jazz", trackNumber: 1),
            LibraryTrack(
                persistentID: "00000000000000C3", title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", genre: "Jazz",
                trackNumber: 3, sortArtist: "Dave Brubeck Quartet"
            )
        ]
        server = RemoteServer(identity: Self.identity, gatekeeper: Gatekeeper(localToken: Self.token, handsets: handsets), queue: serverQueue)
        var parts = HelperRuntime.Parts(
            music: music, pacing: music, rateCue: rateCue, catalog: search ?? catalog,
            artwork: { try music.artwork(ofTrack: $0) }
        )
        if let clock { parts.clock = clock }
        if let lastWake { parts.lastWake = lastWake }
        if let levelSettlesAfter { parts.levelSettlesAfter = levelSettlesAfter }
        parts.saySomebodyIsThere = saySomebodyIsThere
        if let originalsWithin { parts.originalsWithin = originalsWithin }
        if let originalsUntil { parts.originalsUntil = originalsUntil }
        music.picture = Rig.png
        // This Music has a track's picture from its first moment, unless a test says how far in
        // a track must be, as the helper does for Music itself.
        parts.pictureAfter = pictureAfter
        if let pictureKeptFor { parts.pictureKeptFor = pictureKeptFor }
        if let pictureGoodFor { parts.pictureGoodFor = pictureGoodFor }
        if let pictureAfterFromTheCloud { parts.pictureAfterFromTheCloud = pictureAfterFromTheCloud }
        // Nor does it want to be left alone after a hello, unless a test says for how long.
        parts.pictureQuietFor = pictureQuietFor
        if let pictureNotAskedAgainFor { parts.pictureNotAskedAgainFor = pictureNotAskedAgainFor }
        let keptStations = self.stations
        parts.stations = { keptStations.kept }
        if let helloWithin { parts.helloWithin = helloWithin }
        if let commandWithin { parts.commandWithin = commandWithin }
        if let looksOnFor { parts.looksOnFor = looksOnFor }
        if let libraryKeptFor { parts.libraryKeptFor = libraryKeptFor }
        if let libraryFreshAfter { parts.libraryFreshAfter = libraryFreshAfter }
        if let playTurnsShuffleOff { parts.playTurnsShuffleOff = playTurnsShuffleOff }
        if let playEndsRepeatOfOne { parts.playEndsRepeatOfOne = playEndsRepeatOfOne }
        parts.home = home
        // Nobody outside the Mac has any lyrics, unless a test says who does.
        parts.lyrics = lyrics
        // A helper with no way to Apple's image host has every picture from Music, as before.
        parts.covers = covers
        parts.upNext = upNext
        parts.libraryNumbers = libraryNumbers
        if let libraryNumbersWaitedFor { parts.libraryNumbersWaitedFor = libraryNumbersWaitedFor }
        if let libraryNumbersKeptFor { parts.libraryNumbersKeptFor = libraryNumbersKeptFor }
        if let libraryNumbersNotAskedAgainFor { parts.libraryNumbersNotAskedAgainFor = libraryNumbersNotAskedAgainFor }
        parts.playingPicture = playingPicture
        parts.straight = straight
        parts.musicPairing = musicPairing
        if let musicPairingOpenFor { parts.musicPairingOpenFor = musicPairingOpenFor }
        if let musicLetsInWithin { parts.musicLetsInWithin = musicLetsInWithin }
        // macOS, for a helper that can have it open Music.
        if let door {
            door.opens(music, on: musicQueue)
            parts.openMusic = { door.open($0) }
        }
        if let musicOpenedWithin { parts.musicOpenedWithin = musicOpenedWithin }
        if let musicComesWithin { parts.musicComesWithin = musicComesWithin }
        // The switch the person at the Mac turns, kept here in memory where the helper keeps a file.
        let homeSwitch = self.homeSwitch
        homeSwitch.set(homeOn)
        parts.homeIsOn = { homeSwitch.isOn }
        parts.keepHomeOn = { try homeSwitch.keep($0) }
        if let homeKeptFor { parts.homeKeptFor = homeKeptFor }
        if let homeNotAskedAgainFor { parts.homeNotAskedAgainFor = homeNotAskedAgainFor }
        if let homeGivesOnlyWhatPlays { parts.homeGivesOnlyWhatPlays = homeGivesOnlyWhatPlays }
        // The check for updates: where the releases are, and the switch at the Mac, on as a helper's is.
        parts.releases = releases
        let updatesSwitch = self.updatesSwitch
        updatesSwitch.set(true)
        parts.updatesAreOn = { updatesSwitch.isOn }
        parts.keepUpdatesOn = { try updatesSwitch.keep($0) }
        if let installed { parts.installed = installed }
        if let updatesFreshAfter { parts.updatesFreshAfter = updatesFreshAfter }
        if let updatesNotAskedAgainFor { parts.updatesNotAskedAgainFor = updatesNotAskedAgainFor }
        runtime = HelperRuntime(parts: parts, server: server, serverQueue: serverQueue, musicQueue: musicQueue)
        port = try server.start(reach: .thisMacOnly)
        runtime.start()
        server.keepHandsets = { [weak self] list in
            self?.kept.lock()
            self?.keptHandsets = list
            self?.kept.unlock()
        }
    }

    /// A connection that checks the helper's certificate and has not said anything yet.
    func connection() -> RemoteClient {
        RemoteClient(port: port, trust: .pinned(Self.identity.fingerprint))
    }

    /// This Mac's own client, having said hello.
    func client() throws -> RemoteClient {
        let client = connection()
        try client.hello(token: Self.token)
        return client
    }

    /// Opens a pairing as the person at the Mac does, and returns what the Mac would show.
    func openPairing() throws -> [String: Any] {
        let mac = try client()
        defer { mac.close() }
        return try mac.request(["type": "pairingOpen"])
    }

    /// Makes every connection look as if it came from another device on the home network.
    func treatConnectionsAsFromTheHomeNetwork() {
        serverQueue.sync { server.scope = { _ in .home } }
    }

    /// What Music was sent, read on the queue that owns the stand-in.
    var sent: [String] { musicQueue.sync { music.sent } }

    func stop() {
        serverQueue.sync { server.stop() }
    }
}

func code(_ body: () throws -> Void) -> String? {
    do {
        try body()
        return nil
    } catch let RemoteClient.Failure.refused(code, _, _) {
        return code
    } catch {
        return "\(error)"
    }
}

@Suite struct HelperTests {
    @Test func helloIsAnsweredWithTheState() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        let reply = try client.hello(token: Rig.token)
        #expect(reply["helper"] as? String == RemoteServer.helperVersion)
        #expect(reply["protocols"] as? [Int] == [0])
        let state = try #require(reply["state"] as? [String: Any])
        #expect((state["music"] as? [String: Any])?["player"] as? String == "stopped")
        #expect((state["format"] as? [String: Any])?["available"] as? Bool == false)
        #expect(state["notices"] as? [String] == ["ratecueNotRunning"])
    }

    @Test func aWrongTokenGetsNothing() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        #expect(code { try client.hello(token: String(repeating: "f", count: 64)) } == "unauthorized")
        // The helper closed the connection, so nothing more is answered.
        #expect(code { try client.request(["type": "state"], timeout: 3) } != nil)
        #expect(rig.sent.isEmpty)
    }

    @Test func nothingIsAnsweredBeforeHello() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        #expect(code { try client.request(["type": "transport", "action": "play"], timeout: 5) } == "unauthorized")
        #expect(rig.sent.isEmpty)
    }

    @Test func aHelloForAnotherVersionIsRefused() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        #expect(code { try client.request(["type": "hello", "token": Rig.token, "protocol": 7], timeout: 5) } == "unsupportedProtocol")
    }

    @Test func aConnectionThatDoesNotSpeakTheProtocolIsNotAccepted() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let noProtocol = RemoteClient(port: rig.port, trust: .pinned(Rig.identity.fingerprint), protocols: [])
        defer { noProtocol.close() }
        #expect(code { try noProtocol.hello(token: Rig.token) } != nil)
        // A web page in a browser on this Mac sends an Origin, and is not a handset.
        let browser = RemoteClient(port: rig.port, trust: .pinned(Rig.identity.fingerprint), origin: "https://example.com")
        defer { browser.close() }
        #expect(code { try browser.hello(token: Rig.token) } != nil)
        #expect(rig.sent.isEmpty)
    }

    @Test func aTransportCommandReachesMusic() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "transport", "action": "pause"])
        try client.request(["type": "transport", "action": "seek", "position": 30])
        #expect(rig.sent == ["pause", "seek 30.0"])
        #expect(code { try client.request(["type": "transport", "action": "eject"]) } == "badRequest")
    }

    @Test func aCatalogSearchGivesResultsAndIsNotAskedTwice() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let reply = try client.request(["type": "search", "text": "take five", "scope": "catalog", "kind": "songs"])
        let results = try #require(reply["results"] as? [[String: Any]])
        #expect(results.count == 1)
        #expect(results[0]["title"] as? String == "Take Five")
        #expect(ItemReference(json: results[0]["item"]) == .catalog(albumID: 193085545, trackID: 3))
        try client.request(["type": "search", "text": "Take Five", "scope": "catalog", "kind": "songs"])
        #expect(rig.catalog.questions == 1)

        let albums = try client.request(["type": "search", "text": "time out", "kind": "albums"])
        #expect(((albums["results"] as? [[String: Any]])?.first)?["kind"] as? String == "album")
    }

    @Test func theTwentyFirstSearchInAMinuteIsToldToWait() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // A search for artists is one question to the service and no more.
        for number in 1...20 { try client.request(["type": "search", "text": "query \(number)", "kind": "artists"]) }
        do {
            try client.request(["type": "search", "text": "query 21"])
            Issue.record("The 21st search was answered.")
        } catch let RemoteClient.Failure.refused(code, _, fields) {
            #expect(code == "searchLimited")
            #expect((fields["retryAfter"] as? Int ?? 0) > 0)
        }
        #expect(rig.catalog.questions == 20)
    }

    @Test func artistsAreFoundInAppleMusicAndAnArtistListsItsAlbums() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let found = try #require(try client.request(["type": "search", "text": "brubeck", "kind": "artists"])["results"] as? [[String: Any]])
        #expect(found.first?["kind"] as? String == "artist")
        #expect(found.first?["title"] as? String == "The Dave Brubeck Quartet")
        #expect(found.first?["genre"] as? String == "Jazz")
        let reference = try #require(found.first?["item"] as? [String: Any])
        #expect(ItemReference(json: reference) == .catalogArtist(artistID: 120199))
        let artist = try #require(try client.request(["type": "artist", "artist": reference])["artist"] as? [String: Any])
        #expect(artist["title"] as? String == "The Dave Brubeck Quartet")
        let albums = try #require(artist["albums"] as? [[String: Any]])
        #expect(albums.first?["kind"] as? String == "album")
        // An album of the artist's is the album a search gives: it opens and plays as one.
        #expect(ItemReference(json: albums.first?["item"]) == .catalog(albumID: 193085545, trackID: nil))
        // Asked for again, each is answered from what was kept.
        try client.request(["type": "artist", "artist": reference])
        try client.request(["type": "search", "text": "Brubeck", "kind": "artists"])
        #expect(rig.catalog.questions == 2)
        #expect(code { try client.request(["type": "artist", "artist": ["source": "catalogArtist", "artistId": 5]]) } == "badRequest")
        #expect(code { try client.request(["type": "play", "item": reference]) } == "badRequest")
        #expect(rig.sent.isEmpty)
    }

    @Test func theLibraryIsSearchedInItsListsAndMusicIsAskedForThemOnce() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let albums = try #require(try client.request(["type": "search", "text": "blue", "scope": "library", "kind": "albums"])["results"] as? [[String: Any]])
        #expect(albums.map { $0["title"] as? String } == ["Kind of Blue"])
        #expect(albums.first?["kind"] as? String == "album")
        let artists = try #require(try client.request(["type": "search", "text": "quartet", "scope": "library", "kind": "artists"])["results"] as? [[String: Any]])
        #expect(artists.map { $0["title"] as? String } == ["The Dave Brubeck Quartet"])
        // A song by its title, and then one by its album's.
        let blue = try #require(try client.request(["type": "search", "text": "blue", "scope": "library", "kind": "songs"])["results"] as? [[String: Any]])
        #expect(blue.map { $0["title"] as? String } == ["Blue in Green", "So What"])
        // What was found opens as a line of the library's lists does.
        let songs = try library("songs", within: try #require(albums.first?["item"] as? [String: Any]), on: client)
        #expect(titles(songs) == ["So What", "Blue in Green"])
        // The first page of a list says where each letter begins.
        let list = try library("artists", on: client)
        let letters = try #require(list["letters"] as? [[String: Any]])
        #expect(letters.map { "\($0["letter"] as? String ?? "")\($0["offset"] as? Int ?? -1)" } == ["D0", "M1"])
        // Three searches and two lists, and Music was asked for its library once. The catalog was not asked.
        #expect(rig.sent == ["library"])
        #expect(rig.catalog.questions == 0)
    }

    @Test func aHandsetSetsTheStarForTheTrackItSeesAndTheStateSaysSo() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        func track() throws -> [String: Any] {
            try #require((try client.request(["type": "state"])["state"] as? [String: Any])?["track"] as? [String: Any])
        }
        let before = try track()
        #expect(before["favorite"] as? Bool == false)
        let ref = try #require(before["artwork"] as? String)
        try client.request(["type": "favorite", "ref": ref, "on": true])
        #expect(try track()["favorite"] as? Bool == true)
        try client.request(["type": "favorite", "ref": ref, "on": false])
        #expect(try track()["favorite"] as? Bool == false)
        // Named for a track that is not the one playing, nothing is marked.
        #expect(code { try client.request(["type": "favorite", "ref": "track-1", "on": true]) } == "wrongTrack")
        #expect(code { try client.request(["type": "favorite", "ref": ref]) } == "badRequest")
        #expect(rig.sent.filter { $0.hasPrefix("favourite") }.count == 2)
        #expect(try track()["title"] as? String == "Take Five")
    }

    @Test func aTrackFromOutsideTheLibraryIsAddedAndTheReplySaysItWentIntoTheLibrary() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.playsFromOutsideTheLibrary = true }
        let log = additionsLog(rig)
        let client = try rig.client()
        defer { client.close() }
        let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        let ref = try #require((state["track"] as? [String: Any])?["artwork"] as? String)
        // Music adds it to no playlist from outside the library. The helper asks it in, and says so.
        #expect(try client.request(["type": "addToPlaylist", "ref": ref, "playlist": evening])["addedToLibrary"] as? Bool == true)
        #expect(rig.sent.filter { $0.hasPrefix("library ") }.count == 1)
        let playlist = try #require(try client.request(["type": "playlist", "playlist": evening])["playlist"] as? [String: Any])
        #expect((playlist["tracks"] as? [[String: Any]] ?? []).compactMap { $0["title"] as? String } == ["So What", "Blue in Green", "Take Five"])
        // Tapped again, the library is asked nothing and the playlist takes no second copy.
        #expect(code { try client.request(["type": "addToPlaylist", "ref": ref, "playlist": evening]) } == "notAdded")
        #expect(rig.sent.filter { $0.hasPrefix("library ") }.count == 1)
        // The log has both by the track's number, with how long each took.
        #expect(log() == [
            "\(ref) was put in the library and added to a playlist, in N s.",
            "\(ref) was not added to a playlist, after N s: The track is in that playlist already. Nothing was added."
        ])
    }

    /// What was read of a playlist is kept for a minute, and the words send the listener there to look.
    @Test func anAdditionThatThePlaylistDoesNotShowHasThePlaylistReadAgain() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        func look() throws { try client.request(["type": "playlist", "playlist": evening]) }
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        let ref = try #require((state["track"] as? [String: Any])?["artwork"] as? String)
        try look()
        try look()
        #expect(rig.sent.filter { $0.hasPrefix("playlist tracks") }.count == 1)
        rig.musicQueue.sync { rig.music.addsNothing = true }
        #expect(words { try client.request(["type": "addToPlaylist", "ref": ref, "playlist": evening]) }
            == "Music was told to add the track and gave no error, and the playlist does not show it. Look there before adding it again.")
        try look()
        #expect(rig.sent.filter { $0.hasPrefix("playlist tracks") }.count == 2)
    }

    /// What the helper's log has of additions to a playlist, with each time written as N.
    private func additionsLog(_ rig: Rig) -> () -> [String] {
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        return {
            rig.serverQueue.sync { log }.filter { $0.contains("added to a playlist") }
                .map { $0.replacing(#/\d+\.\d s/#, with: "N s") }
        }
    }

    @Test func aHandsetAddsThePlayingTrackToAPlaylistAndThePlaylistReadAgainHasIt() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let log = additionsLog(rig)
        let client = try rig.client()
        defer { client.close() }
        let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        // The list of playlists says which take a track.
        let listed = try #require(try client.request(["type": "playlists"])["playlists"] as? [[String: Any]])
        #expect(listed.first?["takesTracks"] as? Bool == true)
        func titles() throws -> [String] {
            let playlist = try #require(try client.request(["type": "playlist", "playlist": evening])["playlist"] as? [String: Any])
            return (playlist["tracks"] as? [[String: Any]] ?? []).compactMap { $0["title"] as? String }
        }
        #expect(try titles() == ["So What", "Blue in Green"])
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        let ref = try #require((state["track"] as? [String: Any])?["artwork"] as? String)
        // A track that was in the library went into the playlist and nowhere else, and the reply
        // says nothing of the library.
        #expect(try client.request(["type": "addToPlaylist", "ref": ref, "playlist": evening])["addedToLibrary"] == nil)
        // The playlist was read a moment ago and is kept for a minute. What is kept is let go.
        #expect(try titles() == ["So What", "Blue in Green", "Take Five"])
        // Tapped again, it is not added again, and the words say why.
        #expect(code { try client.request(["type": "addToPlaylist", "ref": ref, "playlist": evening]) } == "notAdded")
        // Named for a track that is not the one playing, nothing is added.
        #expect(code { try client.request(["type": "addToPlaylist", "ref": "track-1", "playlist": evening]) } == "wrongTrack")
        #expect(code { try client.request(["type": "addToPlaylist", "ref": ref]) } == "badRequest")
        #expect(try titles() == ["So What", "Blue in Green", "Take Five"])
        // The log says of each how it went, and names neither the track nor the playlist.
        #expect(log() == [
            "\(ref) was added to a playlist, in N s.",
            "\(ref) was not added to a playlist, after N s: The track is in that playlist already. Nothing was added.",
            "track-1 was not added to a playlist, after N s: wrongTrack."
        ])
        // What plays went on through all of it.
        #expect((try client.request(["type": "state"])["state"] as? [String: Any]).flatMap { $0["track"] as? [String: Any] }?["title"] as? String == "Take Five")
    }

    @Test func anAlbumListsItsTracks() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let reply = try client.request(["type": "album", "album": ["source": "catalog", "albumId": 193085545]])
        let album = try #require(reply["album"] as? [String: Any])
        #expect(album["title"] as? String == "Time Out")
        #expect((album["tracks"] as? [[String: Any]])?.map { $0["title"] as? String } == ["Blue Rondo À la Turk", "Strange Meadow Lark", "Take Five"])
        #expect(code { try client.request(["type": "album", "album": ["source": "catalog", "albumId": 5]]) } == "searchUnavailable")
    }

    /// Sends a play request, or one for a playlist shuffled, and gathers the `play` events that
    /// follow, to the one that ends them.
    func play(_ item: [String: Any], shuffled: Bool = false, on client: RemoteClient) throws -> [[String: Any]] {
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": shuffled ? "playShuffled" : "play", "item": item], onEvent: keep)
        while !events.contains(where: { ["playing", "failed"].contains($0["stage"] as? String ?? "") }) {
            guard let event = client.nextEvent(timeout: 10) else { break }
            keep(event)
        }
        return events
    }

    @Test func aChosenTrackPlaysAndEachStageIsSaid() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let events = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        #expect(events.map { $0["stage"] as? String } == ["opening", "starting", "skipping", "skipping", "playing"])
        #expect(events[2]["track"] as? Int == 2)
        #expect(events[2]["of"] as? Int == 3)
        #expect(rig.sent == ["open music://music.apple.com/us/album/193085545?i=3", "stop", "play", "next", "next"])

        // The state then shows the track, and its picture can be asked for.
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        let track = try #require(state["track"] as? [String: Any])
        #expect(track["title"] as? String == "Take Five")
        let picture = try client.request(["type": "artwork", "ref": try #require(track["artwork"] as? String), "size": 64])
        #expect(picture["mime"] as? String == "image/jpeg")
        #expect(Data(base64Encoded: picture["data"] as? String ?? "")?.starts(with: [0xFF, 0xD8]) == true)
        #expect(code { try client.request(["type": "artwork", "ref": "track-0"]) } == "badRequest")
    }

    @Test func aChosenTrackIsGoneStraightToWhereThereIsAWay() throws {
        let music = FakeMusic()
        let rig = try Rig(music: music, straight: music)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        // A track of an album, with no word of skipping to it.
        let third: [String: Any] = ["source": "catalog", "albumId": 193085545, "trackId": 3]
        #expect(try play(third, on: client).map { $0["stage"] as? String } == ["opening", "starting", "playing"])
        #expect(rig.sent == ["open music://music.apple.com/us/album/193085545?i=3", "stop", "play", "further on by 2"])

        // A track further down a playlist, which goes on after it.
        rig.musicQueue.sync {
            music.playlistContents["00000000000000AB"]?.append(LibraryEntry(persistentID: "00000000000000A5", title: "Flamenco Sketches"))
        }
        let second: [String: Any] = [
            "source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "D1713CFD2CF13A31", "index": 2
        ]
        #expect(try play(second, on: client).map { $0["stage"] as? String } == ["starting", "playing"])
        #expect(rig.sent.suffix(3) == ["stop", "play playlist 00000000000000AB", "further on by 1"])
        try client.request(["type": "transport", "action": "next"])
        #expect(rig.musicQueue.sync { () -> String? in
            music.sleep(1)
            return try? music.nowPlaying().track?.title
        } == "Flamenco Sketches")
        // Nothing of it is in the log while all goes well.
        #expect(!rig.serverQueue.sync { written }.contains { $0.contains("straight") })
    }

    @Test func theLogSaysWhereMusicDidNotGoStraightToTheTrack() throws {
        let music = FakeMusic()
        let rig = try Rig(music: music, straight: music)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        let third: [String: Any] = ["source": "catalog", "albumId": 193085545, "trackId": 3]
        for change in [{ music.goesFurtherOnOnceHeard = true }, { music.goesFurtherOn = false }, { music.goesTooFarBy = -1 }] {
            rig.musicQueue.sync {
                (music.goesFurtherOnOnceHeard, music.goesFurtherOn, music.goesTooFarBy) = (false, true, 0)
                change()
            }
            #expect(try play(third, on: client).last?["stage"] as? String == "playing")
            #expect(rig.musicQueue.sync { try? music.nowPlaying().track?.title } == "Take Five")
        }
        #expect(rig.serverQueue.sync { written }.filter { $0.contains("straight") } == [
            "Music went straight to the track chosen when it was told a second time.",
            "Music did not go straight to the track chosen, and stayed where it was. The track was started without that.",
            "Music was sent straight to the track chosen and went to another. The track was started without that."
        ])
    }

    // MARK: The picture

    /// The name the state gives the playing track's picture.
    private func pictureRef(on client: RemoteClient) throws -> String {
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        return try #require((state["track"] as? [String: Any])?["artwork"] as? String)
    }

    /// How far in the track was each time the rig's Music was asked for its picture.
    private func askedAt(_ rig: Rig) -> [Double] {
        rig.musicQueue.sync { rig.music.picturesAskedAt }
    }

    /// Has what the helper writes to its log about pictures kept, and gives a way to read it.
    private func picturesLog(_ rig: Rig) -> () -> [String] {
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        return { rig.serverQueue.sync { log.filter { $0.hasPrefix("No picture was given for ") } } }
    }

    private func isJPEG(_ reply: [String: Any]) -> Bool {
        Data(base64Encoded: reply["data"] as? String ?? "")?.starts(with: [0xFF, 0xD8]) == true
    }

    @Test func aLineOfAppleMusicsResultsNamesItsCoverAndTheCoverComesFromApple() throws {
        let covers = FakeCovers()
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let songs = try #require(try client.request(["type": "search", "text": "take", "kind": "songs"])["results"] as? [[String: Any]])
        #expect(songs.first?["artwork"] as? String == "cover-193085545")
        let albums = try #require(try client.request(["type": "search", "text": "time out", "kind": "albums"])["results"] as? [[String: Any]])
        #expect(albums.first?["artwork"] as? String == "cover-193085545")
        // One name for the album and for each of its tracks, so that an album's screen asks for one picture.
        let album = try #require(try client.request(["type": "album", "album": ["source": "catalog", "albumId": 193085545]])["album"] as? [String: Any])
        #expect(album["artwork"] as? String == "cover-193085545")
        #expect((album["tracks"] as? [[String: Any]])?.allSatisfy { $0["artwork"] as? String == "cover-193085545" } == true)
        // An artist's albums have theirs, and an artist has none: the search service gives none for one.
        let artists = try #require(try client.request(["type": "search", "text": "brubeck", "kind": "artists"])["results"] as? [[String: Any]])
        #expect(artists.first?["artwork"] == nil)
        let reference = try #require(artists.first?["item"])
        let artist = try #require(try client.request(["type": "artist", "artist": reference])["artist"] as? [String: Any])
        #expect((artist["albums"] as? [[String: Any]])?.first?["artwork"] as? String == "cover-193085545")
        // The cover comes from Apple's image host, with nothing playing and Music asked nothing for it.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 200])))
        #expect(covers.asked == ["200|\(FakeCatalog.cover)"])
        #expect(isJPEG(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 200])))
        #expect(covers.asked.count == 1)
        #expect(askedAt(rig).isEmpty)
        #expect(rig.sent.isEmpty)
    }

    @Test func aCoverNoAnswerHasNamedIsLookedUpAndOneThatIsNotToBeHadIsNoPicture() throws {
        let covers = FakeCovers()
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // Asked for by its name before any search, as after the helper was started again: the album
        // is looked up, which is one search, and its cover fetched.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 200])))
        #expect(rig.catalog.questions == 1)
        // An album the catalog does not have has no picture.
        #expect(code { try client.request(["type": "artwork", "ref": "cover-5", "size": 200]) } == "badRequest")
        // And neither has one the host does not give, at a size not fetched before.
        covers.fails = true
        #expect(code { try client.request(["type": "artwork", "ref": "cover-193085545", "size": 600]) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
    }

    @Test func aHelperWithNoWayToApplesImageHostNamesNoCover() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let songs = try #require(try client.request(["type": "search", "text": "take", "kind": "songs"])["results"] as? [[String: Any]])
        #expect(songs.first?["artwork"] == nil)
        let album = try #require(try client.request(["type": "album", "album": ["source": "catalog", "albumId": 193085545]])["album"] as? [String: Any])
        #expect(album["artwork"] == nil)
        #expect((album["tracks"] as? [[String: Any]])?.allSatisfy { $0["artwork"] == nil } == true)
        #expect(code { try client.request(["type": "artwork", "ref": "cover-193085545", "size": 200]) } == "badRequest")
    }

    @Test func theCoverOfACatalogTrackComesFromApplesImageHostAtOnceAndMusicIsNotAsked() throws {
        let covers = FakeCovers()
        let rig = try Rig(pictureAfter: 5, covers: covers)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // The album is looked up for the choice, which is where the helper learns its cover's address.
        let events = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        #expect(events.last?["stage"] as? String == "playing")
        let ref = try pictureRef(on: client)
        let began = Date()
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // It did not wait for the track to be five seconds in, and Music was not asked for a picture:
        // for a track that was put next, Music gives the cover of another.
        #expect(Date().timeIntervalSince(began) < 2)
        #expect(askedAt(rig).isEmpty)
        #expect(covers.asked == ["64|\(FakeCatalog.cover)"])
        // Asked for again, the cover is the one fetched before.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(covers.asked.count == 1)
    }

    @Test func aCoverThatDoesNotComeIsNoPictureAndMusicsOwnIsNotGivenInItsPlace() throws {
        let covers = FakeCovers()
        covers.fails = true
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        let log = picturesLog(rig)
        let client = try rig.client()
        defer { client.close() }
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        let ref = try pictureRef(on: client)
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
        #expect(log().contains { $0.contains("Apple's image host gave no cover for it: it answered 503") })
        // The host answers again, and the cover comes at the next asking.
        covers.fails = false
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
    }

    /// On Dec 24, 2026 a track put next at 3:05 PM played at 3:09 PM with another album's cover:
    /// the helper had been replaced at 3:07 PM, knew nothing of the track, and asked Music.
    @Test func aCatalogTrackTheHelperNeverLookedUpHasItsCoverFoundByItsWords() throws {
        let covers = FakeCovers()
        let rig = try Rig(pictureAfter: 5, covers: covers)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        // Music plays a track of the catalog that this helper was never asked for: one put next
        // before the helper started, or chosen at the Mac.
        rig.music.begin(try #require(rig.music.albums.values.first), track: 2, at: 1, length: 328)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(rig.catalog.questions == 0)
        let began = Date()
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // The search service was asked once, the cover came from Apple's image host, and Music was
        // not asked for a picture, nor waited on for the track to be five seconds in.
        #expect(Date().timeIntervalSince(began) < 2)
        #expect(rig.catalog.questions == 1)
        #expect(covers.asked == ["64|\(FakeCatalog.cover)"])
        #expect(askedAt(rig).isEmpty)
        // A handset asks three times for a track's picture. The search is not made again.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(rig.catalog.questions == 1)
        #expect(covers.asked.count == 1)
        // And the album's cover is now known by the album's number, for a list.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 64])))
        #expect(rig.catalog.questions == 1)
        // The log has that it was found so, once, by the track's number and with none of its words.
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("by its words") }
        #expect(lines == ["The cover of \(ref) was found by its words, at Apple's search service."])
    }

    /// On Dec 25, 2026 the owner's phone had the cover of the track before for a track of a station.
    /// Apple's search service had not found the track or its album, and the picture was Music's
    /// scripting's. So such a track has the picture Music's own Remote service gives.
    @Test func aCatalogTrackTheSearchServiceDoesNotHaveHasItsPictureFromMusicsRemoteServiceAndIsLookedForOnce() throws {
        let covers = FakeCovers()
        let remote = FakePlayingPicture()
        let rig = try Rig(covers: covers, playingPicture: remote)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let log = { rig.serverQueue.sync { written } }
        // An album the stand-in for the search service has no track of.
        rig.music.begin(FakeMusic.Album(title: "Somewhere Else", tracks: ["A Track of No Catalog"]), at: 60, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(rig.catalog.questions == 1)
        #expect(covers.asked.isEmpty)
        #expect(remote.asked.count == 1)
        // Asked again, the search service is not, and the Remote service is: nothing is kept of what
        // it gave, so that a picture that was wrong the first time is not wrong the second.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(rig.catalog.questions == 1)
        #expect(remote.asked.map { "track-\($0)" } == [ref, ref])
        // Music's scripting was asked for no picture.
        #expect(askedAt(rig).isEmpty)
        // The log says so once, by the track's number, and has none of its words.
        let lines = log().filter { $0.contains("by its words") }
        #expect(lines.count == 1)
        #expect(lines.first?.contains(ref) == true)
        #expect(lines.allSatisfy { !$0.contains("Somewhere") && !$0.contains("No Catalog") })
    }

    /// A title can stand in the catalog in other words than Music has it in, and then no song is
    /// the track. The cover wanted is its album's, and the album is there by its own name.
    @Test func aTrackTheSearchServiceHasUnderAnotherTitleGetsTheCoverOfItsAlbum() throws {
        let covers = FakeCovers()
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        rig.music.begin(
            FakeMusic.Album(title: "Time Out", tracks: ["Take Five (feat. Somebody)"], artist: "The Dave Brubeck Quartet"), at: 60, length: 324
        )
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // The songs were asked for, and then the album. Music was asked for no picture.
        #expect(rig.catalog.questions == 2)
        #expect(covers.asked == ["64|\(FakeCatalog.cover)"])
        #expect(askedAt(rig).isEmpty)
        // What was found is kept, for the track and for the album in a list.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(isJPEG(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 64])))
        #expect(rig.catalog.questions == 2)
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("words, at Apple's") || $0.contains("No cover was found") }
        #expect(lines == ["The cover of \(ref) was found by its album's words, at Apple's search service."])
    }

    /// The service leaves out of its searches some albums that it has.
    @Test func anAlbumNoSearchGivesIsFoundInTheListOfItsArtistsAlbums() throws {
        let covers = FakeCovers()
        let remote = FakePlayingPicture()
        let rig = try Rig(pictureAfter: 5, covers: covers, playingPicture: remote)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        rig.catalog.leavesOut = true
        rig.music.begin(
            FakeMusic.Album(title: "Time Out", tracks: ["Strange Meadow Lark"], artist: "The Dave Brubeck Quartet"), at: 1, length: 442
        )
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let began = Date()
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // The songs, the albums, the artist, and the artist's albums. The cover is Apple's, at once,
        // and Music was asked for no picture in either way.
        #expect(Date().timeIntervalSince(began) < 2)
        #expect(rig.catalog.questions == 4)
        #expect(covers.asked == ["64|\(FakeCatalog.cover)"])
        #expect(remote.asked.isEmpty)
        #expect(askedAt(rig).isEmpty)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(rig.catalog.questions == 4)
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("at Apple's search") || $0.contains("No cover was found") }
        #expect(lines == ["The cover of \(ref) was found among its artist's albums, at Apple's search service."])
    }

    @Test func aTrackWhoseAlbumTheSearchServiceDoesNotHaveEitherIsLookedForOnceAndNoMore() throws {
        let covers = FakeCovers()
        let remote = FakePlayingPicture()
        let rig = try Rig(covers: covers, playingPicture: remote)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        rig.music.begin(FakeMusic.Album(title: "Somewhere Else", tracks: ["A Track of No Catalog"], artist: "Nobody"), at: 60, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // The songs, the albums and the artist: the service has none of that name, so it is asked for
        // no list of albums.
        #expect(rig.catalog.questions == 3)
        #expect(covers.asked.isEmpty)
        #expect(remote.asked.count == 2)
        #expect(askedAt(rig).isEmpty)
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("No cover was found") }
        #expect(lines == [
            "No cover was found for \(ref) by its words: Apple's search service gave 0 songs, 1 albums and 0 albums of its artist, "
                + "and none is the track or its album. Music's Remote service is asked for its picture."
        ])
    }

    /// The picture of Music's scripting is given in no case, since it can be the track before's.
    @Test func aCatalogTrackNeitherServiceHasAPictureOfHasNoneAndTheLogSaysWhy() throws {
        let remote = FakePlayingPicture()
        let rig = try Rig(covers: FakeCovers(), playingPicture: remote)
        defer { rig.stop() }
        let log = picturesLog(rig)
        rig.music.begin(FakeMusic.Album(title: "Somewhere Else", tracks: ["A Track of No Catalog"], artist: "Nobody"), at: 60, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let answers: [(Result<PictureTiming.Answer, UpNextFailure>, String)] = [
            (.success(.none), "it has none"), (.success(.otherTrack), "it was on another track as it was asked"),
            (.success(.failed(500)), "it answered 500"), (.success(.picture(Data("no picture".utf8))), "what came, 10 bytes, could not be read as a picture"),
            (.failure(.notPaired), "Music does not know the helper as one of its remotes"),
            (.failure(.noAnswer("Music's Remote service did not answer")), "Music's Remote service did not answer")
        ]
        for (answer, why) in answers {
            remote.set(answer)
            #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
            #expect(log().last == "No picture was given for \(ref): Apple's search service gave no cover for it, and Music's Remote service no picture: \(why).")
        }
        #expect(askedAt(rig).isEmpty)
        // It has one at the next asking, and the handset has it.
        remote.set(.success(.picture(Rig.png)))
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
    }

    @Test func theRemoteServiceIsAskedForAPictureNoSoonerIntoATrackThanTheScriptingWas() throws {
        let remote = FakePlayingPicture()
        let rig = try Rig(pictureAfter: 2, covers: FakeCovers(), playingPicture: remote)
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Somewhere Else", tracks: ["A Track of No Catalog"], artist: "Nobody"), at: 0.5, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let began = Date()
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(Date().timeIntervalSince(began) > 1)
        #expect(remote.asked.count == 1)
    }

    @Test func aSearchServiceThatDoesNotAnswerIsAskedAgainTheNextTimeAndMusicsRemoteServiceMeanwhile() throws {
        let covers = FakeCovers()
        let remote = FakePlayingPicture()
        let rig = try Rig(covers: covers, playingPicture: remote)
        defer { rig.stop() }
        rig.catalog.fails = true
        rig.music.begin(try #require(rig.music.albums.values.first), track: 2, at: 60, length: 328)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(covers.asked.isEmpty)
        #expect(remote.asked.count == 1)
        // The service answers again, and the next asking has the cover from Apple.
        rig.catalog.fails = false
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(covers.asked == ["64|\(FakeCatalog.cover)"])
        #expect(remote.asked.count == 1)
        #expect(askedAt(rig).isEmpty)
    }

    /// A person at a handset who searches has no other way to an answer, and a cover has one. The
    /// track is one whose cover takes all four questions, so with nine typed searches before it the
    /// fourth would be the thirteenth of the minute, and with twelve the first.
    @Test(arguments: [9, 10, 11, 12]) func aCoverIsNotSearchedForWhereWhatIsLeftOfTheMinuteIsForWhoeverTypes(typed: Int) throws {
        let covers = FakeCovers()
        let remote = FakePlayingPicture()
        let rig = try Rig(covers: covers, playingPicture: remote)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        rig.catalog.leavesOut = true
        rig.music.begin(
            FakeMusic.Album(title: "Time Out", tracks: ["Strange Meadow Lark"], artist: "The Dave Brubeck Quartet"), at: 60, length: 442
        )
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        func type(_ number: Int) throws { _ = try client.request(["type": "search", "text": "typed \(number)", "kind": "artists"]) }
        for number in 1...typed { try type(number) }
        // The cover's questions stop at twelve in the minute, and Music's Remote service has the picture.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        #expect(rig.catalog.questions == 12)
        #expect(covers.asked.isEmpty)
        #expect(remote.asked.count == 1)
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("by its words") }
        #expect(lines == [
            "The cover of \(ref) was not looked for by its words: too many searches were made a moment ago. "
                + "Music's Remote service is asked for its picture."
        ])
        // Eight more typed searches go out in that minute, and then no more.
        for number in 13...20 { try type(number) }
        #expect(rig.catalog.questions == 20)
        #expect(code { try type(21) } == "searchLimited")
    }

    /// A picture of so many pixels each way.
    private func picture(_ side: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side / 2))
        let data = NSMutableData()
        let png = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(png, try #require(context.makeImage()), nil)
        try #require(CGImageDestinationFinalize(png))
        return data as Data
    }

    /// How many pixels across the picture in a reply is.
    private func across(_ reply: [String: Any]) -> Int? {
        guard let data = Data(base64Encoded: reply["data"] as? String ?? ""), let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth] as? Int
    }

    /// A phone and a tablet that are connected at once each want the playing track's picture, in a
    /// size of their own. Asking Music for one is what has stopped it answering.
    @Test func musicIsAskedOnceForThePictureThatTwoHandsetsWantInTwoSizes() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.music.picture = try picture(1_500)
        let album = try #require(rig.music.albums.values.first)
        rig.music.begin(album, at: 60, length: 300, libraryID: "00000000000000A1")
        let phone = try rig.client()
        defer { phone.close() }
        let tablet = try rig.client()
        defer { tablet.close() }
        let ref = try pictureRef(on: phone)
        #expect(across(try phone.request(["type": "artwork", "ref": ref, "size": 600])) == 600)
        #expect(across(try tablet.request(["type": "artwork", "ref": ref, "size": 840])) == 840)
        // One that asks for more than the helper gives has the most it gives, and none is made
        // larger than Music has it.
        #expect(across(try tablet.request(["type": "artwork", "ref": ref, "size": 2_560])) == 1_200)
        #expect(askedAt(rig).count == 1)

        // Another track's picture is another picture.
        rig.musicQueue.sync {
            rig.music.picture = try? picture(400)
            rig.music.begin(album, track: 1, at: 60, length: 300, libraryID: "00000000000000C3")
        }
        try phone.request(["type": "musicVolume", "percent": 100])
        let next = try pictureRef(on: phone, unlike: ref)
        #expect(across(try tablet.request(["type": "artwork", "ref": next, "size": 1_200])) == 400)
        #expect(across(try phone.request(["type": "artwork", "ref": next, "size": 300])) == 300)
        #expect(askedAt(rig).count == 2)
    }

    /// Both ask the moment the state names the track, and both requests are kept until it is far
    /// enough in.
    @Test func twoHandsetsThatWaitForOnePictureHaveMusicAskedOnce() throws {
        let rig = try Rig(pictureAfter: 0.8)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 0, length: 300, libraryID: "00000000000000A1")
        let handsets = try [rig.client(), rig.client()]
        defer { handsets.forEach { $0.close() } }
        let ref = try pictureRef(on: handsets[0])
        let given = DispatchSemaphore(value: 0)
        let pictures = [Answered(), Answered()]
        for (at, handset) in handsets.enumerated() {
            Thread.detachNewThread {
                pictures[at].set(try? handset.request(["type": "artwork", "ref": ref, "size": 64 * (at + 1)]))
                given.signal()
            }
        }
        for _ in handsets { #expect(given.wait(timeout: .now() + 5) == .success) }
        #expect(pictures.allSatisfy { isJPEG($0.value ?? [:]) })
        #expect(askedAt(rig).count == 1)
        #expect(askedAt(rig).first ?? 0 >= 0.8)
    }

    @Test func thePictureMusicGaveIsAskedForAgainWhenItIsNoLongerGood() throws {
        // A listener who changes a picture in Music sees the new one after that long.
        let rig = try Rig(pictureGoodFor: 1)
        defer { rig.stop() }
        rig.music.picture = try picture(100)
        rig.music.begin(try #require(rig.music.albums.values.first), at: 60, length: 300, libraryID: "00000000000000A1")
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(across(try client.request(["type": "artwork", "ref": ref, "size": 300])) == 100)
        let changed = try picture(200)
        rig.musicQueue.sync { rig.music.picture = changed }
        #expect(across(try client.request(["type": "artwork", "ref": ref, "size": 300])) == 100)
        #expect(askedAt(rig).count == 1)
        Thread.sleep(forTimeInterval: 1.1)
        #expect(across(try client.request(["type": "artwork", "ref": ref, "size": 300])) == 200)
        #expect(askedAt(rig).count == 2)
    }

    @Test func aCoverFetchedForATabletDoesForAPhoneAsWell() throws {
        let covers = FakeCovers(picture: try picture(1_200))
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // The phone's comes first. It is too small for the tablet, whose cover is fetched.
        #expect(across(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 600])) == 600)
        #expect(across(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 1_200])) == 1_200)
        #expect(covers.asked == ["600|\(FakeCatalog.cover)", "1200|\(FakeCatalog.cover)"])
        // That one does for the phone, and for a line of a list.
        #expect(across(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 600])) == 600)
        #expect(across(try client.request(["type": "artwork", "ref": "cover-193085545", "size": 200])) == 200)
        #expect(covers.asked.count == 2)
    }

    @Test func aTrackOfTheLibraryStillHasItsPictureFromMusic() throws {
        let covers = FakeCovers()
        let rig = try Rig(covers: covers)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        _ = try play(["source": "library", "libraryId": "D1713CFD2CF13A31"], on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": try pictureRef(on: client), "size": 64])))
        #expect(askedAt(rig).count == 1)
        #expect(covers.asked.isEmpty)
        // And it is not asked for at Apple's search service by its words: it is the listener's own.
        #expect(rig.catalog.questions == 0)
    }

    @Test func thePictureOfATrackWellUnderWayIsAskedForAtOnce() throws {
        let rig = try Rig(pictureAfter: 5)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 60, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        #expect(isJPEG(try client.request(["type": "artwork", "ref": try pictureRef(on: client), "size": 64])))
        #expect(Date().timeIntervalSince(began) < 2)
        let asked = askedAt(rig)
        #expect(asked.count == 1)
        #expect(asked.first ?? 0 >= 60)
    }

    /// A handset asks for a new track's picture the moment the state names it. Music, asked then,
    /// stopped answering everyone for a minute, twice on the Hi-Fi Mac.
    @Test func thePictureOfATrackJustBegunIsKeptUntilTheTrackIsFarEnoughIn() throws {
        let rig = try Rig(pictureAfter: 0.8)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 0, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 64])))
        // Music was asked for the picture once, and not before the track was that far in.
        let asked = askedAt(rig)
        #expect(asked.count == 1)
        #expect(asked.first ?? 0 >= 0.8)
    }

    @Test func aPictureKeptForATrackThatIsLeftIsNotAskedOfMusic() throws {
        let rig = try Rig(pictureAfter: 1.5)
        defer { rig.stop() }
        let album = try #require(rig.music.albums.values.first)
        rig.music.begin(album, at: 0, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        // The next track begins while the request is kept. Its picture is not the one asked for,
        // and it has only just begun itself.
        rig.musicQueue.asyncAfter(deadline: .now() + 0.4) { rig.music.begin(album, track: 1, at: 0, length: 300) }
        let log = picturesLog(rig)
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
        #expect(log() == ["No picture was given for \(ref): Music is on another track, or on none."])
    }

    @Test func thePictureOfATrackThatIsPausedAtItsStartIsNotWaitedFor() throws {
        let rig = try Rig(pictureAfter: 5)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 1, length: 300, state: .paused)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let log = picturesLog(rig)
        let began = Date()
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(Date().timeIntervalSince(began) < 2)
        #expect(askedAt(rig).isEmpty)
        // A handset asks again while it has no picture. The log has the reason once.
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(log() == ["No picture was given for \(ref): its track is paused, 1.0 seconds in, and Music is not asked that soon."])
    }

    /// Music says "playing" before a stream has begun, with the position still at its start.
    @Test func thePictureOfATrackThatDoesNotGetGoingIsGivenUp() throws {
        let rig = try Rig(pictureAfter: 0.6)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 0, length: 300, moving: false)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        // Kept once, for the track to come far enough in. It has come no further, and is not kept again.
        let log = picturesLog(rig)
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
        #expect(log() == ["No picture was given for \(ref): its track has stayed 0.0 seconds in, and Music is not asked that soon."])
    }

    @Test func thePictureOfATrackAboutToEndIsNotAskedFor() throws {
        let rig = try Rig(pictureAfter: 5)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 299, length: 300, moving: false)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let log = picturesLog(rig)
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
        #expect(log() == ["No picture was given for \(ref): its track is about to end."])
    }

    @Test func aTrackWithNoPictureIsSaidToHaveNoneAndTheLogSaysSo() throws {
        let rig = try Rig(pictureAfter: 5)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 60, length: 300, moving: false)
        rig.music.picture = nil
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let log = picturesLog(rig)
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(askedAt(rig) == [60])
        // A name that is no track's is not written as it came.
        #expect(code { try client.request(["type": "artwork", "ref": "anything at all", "size": 64]) } == "badRequest")
        #expect(log() == [
            "No picture was given for \(ref): Music has none for it.",
            "No picture was given for a name that is no track's: Music is on another track, or on none."
        ])
    }

    @Test func aPictureThatWouldKeepTheHandsetTooLongIsNotWaitedFor() throws {
        let rig = try Rig(pictureAfter: 5, pictureKeptFor: 1)
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 0.2, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let log = picturesLog(rig)
        let began = Date()
        #expect(code { try client.request(["type": "artwork", "ref": ref, "size": 64]) } == "badRequest")
        #expect(Date().timeIntervalSince(began) < 1)
        #expect(askedAt(rig).isEmpty)
        #expect(log().first?.hasSuffix("seconds in, and the request would have waited too long.") == true)
    }

    // MARK: The picture of a track that streams from the cloud library

    /// The one track of the listener's library that the rig's Music streams from the cloud library.
    private static let cloudID = "D1713CFD2CF13A31"

    private func cloudRig(
        after: Double = 0.8, keptFor: Double? = nil, goodFor: Double? = nil, quietFor: Double = 0, notAgainFor: Double? = nil
    ) throws -> (rig: Rig, album: FakeMusic.Album) {
        let rig = try Rig(
            pictureAfter: 0, pictureKeptFor: keptFor, pictureGoodFor: goodFor, pictureAfterFromTheCloud: after, pictureQuietFor: quietFor,
            pictureNotAskedAgainFor: notAgainFor
        )
        rig.music.tracksFromTheCloud = [Self.cloudID]
        return (rig, try #require(rig.music.albums.values.first))
    }

    private func artwork(_ ref: String, on client: RemoteClient) throws -> [String: Any] {
        try client.request(["type": "artwork", "ref": ref, "size": 64])
    }

    /// Twice the Hi-Fi Mac's Music stopped answering for a minute when it was asked for the picture
    /// of such a track five seconds after the track had begun, with the margin the others are given.
    @Test func aTrackOfTheCloudLibraryIsAskedAboutLaterThanOneOnTheMac() throws {
        let (rig, album) = try cloudRig()
        defer { rig.stop() }
        rig.music.begin(album, at: 0.2, length: 300, libraryID: Self.cloudID)
        let client = try rig.client()
        defer { client.close() }
        #expect(isJPEG(try artwork(try pictureRef(on: client), on: client)))
        #expect(askedAt(rig).count == 1)
        #expect(askedAt(rig).first ?? 0 >= 0.8)

        // A track with its file at the Mac is asked about as before: at once, in this rig.
        rig.musicQueue.sync { rig.music.begin(album, track: 1, at: 0.2, length: 300, libraryID: "00000000000000A1") }
        let ref = try pictureRef(on: client, unlike: try pictureRef(on: client))
        #expect(isJPEG(try artwork(ref, on: client)))
        #expect(askedAt(rig).count == 2)
        #expect(askedAt(rig).last ?? 9 < 0.8 + 1)
    }

    /// The name of the playing track's picture, once the state has gone on from `old`.
    private func pictureRef(on client: RemoteClient, unlike old: String) throws -> String {
        for _ in 0..<60 {
            let ref = try pictureRef(on: client)
            if ref != old { return ref }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return old
    }

    /// As on Dec 25, 2026: such a track had stood paused for twelve hours, a handset connected and
    /// asked for its picture, and the two plays its listener then tapped were not sent.
    @Test func aTrackOfTheCloudLibraryIsNotAskedAboutWhileItDoesNotPlay() throws {
        let (rig, album) = try cloudRig(after: 0)
        defer { rig.stop() }
        rig.music.begin(album, at: 100, length: 300, state: .paused, libraryID: Self.cloudID)
        let client = try rig.client()
        defer { client.close() }
        let log = picturesLog(rig)
        let ref = try pictureRef(on: client)
        #expect(code { _ = try artwork(ref, on: client) } == "badRequest")
        #expect(askedAt(rig).isEmpty)
        #expect(log() == [
            "No picture was given for \(ref): its track is paused, and is one of the cloud library's, which Music is asked about only while they play."
        ])
        // Another kind of track is asked about where it stands, as before.
        rig.musicQueue.sync { rig.music.begin(album, track: 1, at: 100, length: 300, state: .paused, libraryID: "00000000000000A1") }
        #expect(code { try client.request(["type": "transport", "action": "pause"]) } == nil)
        #expect(isJPEG(try artwork(try pictureRef(on: client, unlike: ref), on: client)))
        #expect(askedAt(rig) == [100])
    }

    @Test func aTrackTakenUpAgainOrMovedAlongCountsFromThatMomentAndNotFromWhereItStands() throws {
        // Paused far in, seen so by the helper, and taken up again.
        let (rig, album) = try cloudRig()
        defer { rig.stop() }
        rig.music.begin(album, at: 100, length: 300, state: .paused, libraryID: Self.cloudID)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        rig.musicQueue.sync { rig.music.begin(album, at: 100, length: 300, libraryID: Self.cloudID) }
        let began = Date()
        try client.request(["type": "transport", "action": "seek", "position": 100])
        #expect(isJPEG(try artwork(ref, on: client)))
        #expect(Date().timeIntervalSince(began) >= 0.7)
        #expect(askedAt(rig).count == 1)

        // Moved along while it plays: it is found elsewhere than where it would be.
        let (moved, movedAlbum) = try cloudRig()
        defer { moved.stop() }
        moved.music.begin(movedAlbum, at: 50, length: 300, libraryID: Self.cloudID)
        let other = try moved.client()
        defer { other.close() }
        let name = try pictureRef(on: other)
        moved.musicQueue.sync { moved.music.begin(movedAlbum, at: 200, length: 300, libraryID: Self.cloudID) }
        let movedAt = Date()
        #expect(isJPEG(try artwork(name, on: other)))
        #expect(Date().timeIntervalSince(movedAt) >= 0.8)
        #expect(moved.musicQueue.sync { moved.music.picturesAskedAt }.first ?? 0 >= 200.8)
    }

    @Test func aTrackOfTheCloudLibraryThatHasPlayedOnIsAskedAboutAtOnce() throws {
        // A handset connects in the middle of it. Nothing says that it was moved or paused.
        let (rig, album) = try cloudRig(after: 15)
        defer { rig.stop() }
        rig.music.begin(album, at: 60, length: 300, libraryID: Self.cloudID)
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        #expect(isJPEG(try artwork(try pictureRef(on: client), on: client)))
        #expect(Date().timeIntervalSince(began) < 2)
        #expect(askedAt(rig).count == 1)
    }

    @Test func theLastPictureMusicGaveIsGivenWhereMusicIsNotToBeAsked() throws {
        // It is no longer taken for the track's without asking, and Music is not to be asked now.
        let (rig, album) = try cloudRig(after: 0.5, goodFor: 0)
        defer { rig.stop() }
        rig.music.begin(album, at: 60, length: 300, libraryID: Self.cloudID)
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let given = try artwork(ref, on: client)["data"] as? String
        #expect(given != nil)
        #expect(askedAt(rig).count == 1)

        // Paused, and then begun again from its top: its picture is known, and Music is asked nothing.
        rig.musicQueue.sync { rig.music.begin(album, at: 80, length: 300, state: .paused, libraryID: Self.cloudID) }
        #expect(try artwork(ref, on: client)["data"] as? String == given)
        rig.musicQueue.sync { rig.music.begin(album, at: 0, length: 300, moving: false, libraryID: Self.cloudID) }
        #expect(try artwork(ref, on: client)["data"] as? String == given)
        // And about to end.
        rig.musicQueue.sync { rig.music.begin(album, at: 299, length: 300, moving: false, libraryID: Self.cloudID) }
        #expect(try artwork(ref, on: client)["data"] as? String == given)
        // In another size as well.
        #expect(isJPEG(try client.request(["type": "artwork", "ref": ref, "size": 32])))
        #expect(askedAt(rig).count == 1)
    }

    /// A handset without a picture goes on asking for minutes, and a Music that stopped answering
    /// over one stopped again when it was asked again.
    @Test func aPictureMusicStoppedAnsweringOverIsNotAskedForAgainSoon() throws {
        let (rig, album) = try cloudRig(after: 0, notAgainFor: 600)
        defer { rig.stop() }
        rig.music.begin(album, at: 60, length: 300, libraryID: Self.cloudID)
        rig.music.picturesUnanswered = 1
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let log = picturesLog(rig)
        #expect(code { _ = try artwork(ref, on: client) } == "musicTimeout")
        // Music answers again, which the look that follows finds.
        var answer = code { _ = try artwork(ref, on: client) }
        for _ in 0..<20 {
            guard answer == "musicTimeout" else { break }
            Thread.sleep(forTimeInterval: 0.1)
            answer = code { _ = try artwork(ref, on: client) }
        }
        #expect(answer == "badRequest")
        #expect(askedAt(rig).count == 1)
        #expect(log() == ["No picture was given for \(ref): Music stopped answering when it was last asked for it."])
        // Another track is asked about as ever.
        rig.musicQueue.sync { rig.music.begin(album, track: 1, at: 60, length: 300, libraryID: "00000000000000A1") }
        #expect(code { try client.request(["type": "musicVolume", "percent": 100]) } == nil)
        #expect(isJPEG(try artwork(try pictureRef(on: client, unlike: ref), on: client)))
        #expect(askedAt(rig).count == 2)
    }

    @Test func onceThatTimeIsOverMusicIsAskedForThePictureAgain() throws {
        let (rig, album) = try cloudRig(after: 0, notAgainFor: 0.4)
        defer { rig.stop() }
        rig.music.begin(album, at: 60, length: 300, libraryID: Self.cloudID)
        rig.music.picturesUnanswered = 1
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(code { _ = try artwork(ref, on: client) } == "musicTimeout")
        Thread.sleep(forTimeInterval: 0.6)
        #expect(isJPEG(try artwork(ref, on: client)))
        #expect(askedAt(rig).count == 2)
    }

    @Test func afterAHelloAndAfterACommandMusicIsLeftAloneForAMoment() throws {
        let (rig, album) = try cloudRig(after: 0, quietFor: 0.8)
        defer { rig.stop() }
        rig.music.begin(album, at: 60, length: 300, libraryID: Self.cloudID)
        let began = Date()
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        #expect(isJPEG(try artwork(ref, on: client)))
        #expect(Date().timeIntervalSince(began) >= 0.8)

        // The quiet is over. A command begins it again, for another such track: this one's picture
        // is known, and Music is not asked for it.
        rig.musicQueue.sync {
            rig.music.tracksFromTheCloud.insert("00000000000000C3")
            rig.music.begin(album, track: 2, at: 60, length: 300, libraryID: "00000000000000C3")
        }
        try client.request(["type": "musicVolume", "percent": 100])
        let another = try pictureRef(on: client, unlike: ref)
        let commanded = Date()
        try client.request(["type": "transport", "action": "seek", "position": 60])
        #expect(isJPEG(try artwork(another, on: client)))
        #expect(Date().timeIntervalSince(commanded) >= 0.8)
        #expect(askedAt(rig).count == 2)

        // A track that is not the cloud library's is asked about at once.
        rig.musicQueue.sync { rig.music.begin(album, track: 1, at: 60, length: 300, libraryID: "00000000000000A1") }
        try client.request(["type": "musicVolume", "percent": 100])
        let next = try pictureRef(on: client, unlike: another)
        try client.request(["type": "transport", "action": "seek", "position": 60])
        let asked = Date()
        #expect(isJPEG(try artwork(next, on: client)))
        #expect(Date().timeIntervalSince(asked) < 0.7)
    }

    @Test func aCommandThatWaitsHasItsTurnBeforeAPicture() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 60, length: 300, libraryID: "00000000000000A1")
        let client = try rig.client()
        defer { client.close() }
        let ref = try pictureRef(on: client)
        let other = try rig.client()
        defer { other.close() }
        // The Music queue is held while the picture is asked for, and then a pause is tapped.
        let held = DispatchSemaphore(value: 0)
        rig.musicQueue.async { held.wait() }
        let given = DispatchSemaphore(value: 0)
        let picture = Answered()
        Thread.detachNewThread {
            picture.set(try? client.request(["type": "artwork", "ref": ref, "size": 64]))
            given.signal()
        }
        Thread.sleep(forTimeInterval: 0.3)
        let paused = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            _ = try? other.request(["type": "transport", "action": "seek", "position": 70])
            paused.signal()
        }
        Thread.sleep(forTimeInterval: 0.3)
        held.signal()
        #expect(given.wait(timeout: .now() + 5) == .success)
        #expect(paused.wait(timeout: .now() + 5) == .success)
        #expect(isJPEG(picture.value ?? [:]))
        // The command had gone to Music when Music was asked for the picture.
        #expect(rig.sent == ["seek 70.0"])
        #expect(rig.musicQueue.sync { rig.music.sentBeforeEachPicture } == [1])
    }

    /// An answer set on one thread and read on another.
    private final class Answered: @unchecked Sendable {
        private let lock = NSLock()
        private var answer: [String: Any]?

        func set(_ new: [String: Any]?) {
            lock.lock()
            answer = new
            lock.unlock()
        }

        var value: [String: Any]? {
            lock.lock()
            defer { lock.unlock() }
            return answer
        }
    }

    // MARK: A station

    private static let station = "ra.978194965"

    @Test func aStationKeptAtTheMacIsPlayedByTheLineHomeHasForIt() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        let link = try #require(MusicLink.station(Self.station)?.text)
        rig.music.stations = [link: FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        rig.music.shuffle = true
        let client = try rig.client()
        defer { client.close() }
        let home = try #require(try client.request(["type": "home"])["home"] as? [String: Any])
        let line = try #require(((home["sections"] as? [[String: Any]])?.first?["items"] as? [[String: Any]])?.first)
        let item = try #require(line["item"] as? [String: Any])

        let events = try play(item, on: client)
        #expect(events.map { $0["stage"] as? String } == ["starting", "playing"])
        // One link, and neither a stop nor a play. The shuffle stays as the listener has it.
        #expect(rig.sent == ["open \(link)"])
        #expect(rig.musicQueue.sync { rig.music.shuffle })
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "Naima")

        // Tapped again as it begins, it is the same choice: Music is sent nothing, and it is said to play.
        #expect(try play(item, on: client).map { $0["stage"] as? String } == ["starting", "playing"])
        #expect(rig.sent == ["open \(link)"])

        // Tapped again while it is on, Music goes on with it, and the handset is told so in words.
        rig.musicQueue.sync { rig.music.sleep(60) }
        let again = try play(item, on: client)
        #expect(again.map { $0["stage"] as? String } == ["starting", "failed"])
        #expect(again.last?["reason"] as? String == "musicWentOn")
        #expect((again.last?["message"] as? String)?.contains("on already") == true)
        #expect(rig.sent == ["open \(link)", "open \(link)"])

        // It is no track to put next.
        #expect(code { try client.request(["type": "playNext", "item": item]) } == "badRequest")
        #expect(rig.sent.count == 2)
    }

    /// Music's scripting does not say that a station plays. The helper tells the remotes of the one that it was asked for.
    @Test func theRemotesAreToldThatAStationPlaysUntilSomethingElseIsChosen() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        rig.music.stations = [try #require(MusicLink.station(Self.station)?.text): FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        let client = try rig.client()
        defer { client.close() }
        func isAStation() throws -> Bool? {
            let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
            return try #require(state["music"] as? [String: Any])["station"] as? Bool
        }
        #expect(try play(["source": "catalog", "albumId": 193085545], on: client).last?["stage"] as? String == "playing")
        #expect(try isAStation() == nil)
        let item: [String: Any] = ["source": "station", "stationId": Self.station]
        #expect(try play(item, on: client).last?["stage"] as? String == "playing")
        #expect(try isAStation() == true)
        // It is on already, and Music goes on with it.
        rig.musicQueue.sync { rig.music.sleep(60) }
        #expect(try play(item, on: client).last?["reason"] as? String == "musicWentOn")
        #expect(try isAStation() == true)
        try client.request(["type": "transport", "action": "pause"])
        #expect(try isAStation() == true)
        #expect(try play(["source": "catalog", "albumId": 193085545], on: client).last?["stage"] as? String == "playing")
        #expect(try isAStation() == nil)
    }

    /// The level that RateCue gives as a station's track begins can be the track before's. A remote that is told of 100
    /// puts a song next without asking, and one that is told of none asks.
    @Test(arguments: [(600.0, Int?.none), (0, 100)])
    func theLevelOfAStationsTrackIsNotToldBeforeItHasSettled(settlesAfter: Double, told: Int?) throws {
        let said = SaidByRateCue(level: 100)
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))], levelSettlesAfter: settlesAfter, rateCue: { said.status })
        defer { rig.stop() }
        rig.music.stations = [try #require(MusicLink.station(Self.station)?.text): FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        let client = try rig.client()
        defer { client.close() }
        /// The state once the remotes are told of the track. The helper's answer is what it told last, and the look
        /// that finds the track can come after the word that it plays.
        func state(of title: String) throws -> [String: Any] {
            let end = Date(timeIntervalSinceNow: 10)
            while Date() < end {
                let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
                if (state["track"] as? [String: Any])?["title"] as? String == title { return state }
                Thread.sleep(forTimeInterval: 0.2)
            }
            throw MusicError.notRunning
        }
        // An album's track has its level from the first moment.
        #expect(try play(["source": "catalog", "albumId": 193085545], on: client).last?["stage"] as? String == "playing")
        let ofAnAlbum = try state(of: FakeCatalog.album.tracks[0].title)
        #expect((ofAnAlbum["music"] as? [String: Any])?["soundCheckLevel"] as? Int == 100)
        #expect(LouderNext.asks(ofAnAlbum) == nil)

        #expect(try play(["source": "station", "stationId": Self.station], on: client).last?["stage"] as? String == "playing")
        let ofTheStation = try state(of: "Naima")
        #expect((ofTheStation["music"] as? [String: Any])?["station"] as? Bool == true)
        #expect((ofTheStation["music"] as? [String: Any])?["soundCheckLevel"] as? Int == told)
        #expect((LouderNext.asks(ofTheStation) == nil) == (told != nil))
    }

    /// Nothing is heard yet, and somebody presses something. The station's link is with Music by then, and Music can begin
    /// the station all the same. Without a level of RateCue's a remote asks before a song is put next by this alone.
    @Test func aStationThatBeginsAfterItsChoiceWasCutShortIsToldAsOne() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        rig.music.stations = [try #require(MusicLink.station(Self.station)?.text): FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        // The first question after the link: the helper waits to hear the station.
        rig.musicQueue.sync {
            rig.music.whenItIsAsked = { [music = rig.music] in
                guard music.sent.last?.hasPrefix("open ") == true else { return }
                music.whenItIsAsked = nil
                Self.press("pause", on: other)
            }
        }
        let events = try play(["source": "station", "stationId": Self.station], on: client)
        #expect(events.map { $0["stage"] as? String } == ["starting", "failed"])
        #expect(events.last?["reason"] as? String == "replaced")

        rig.musicQueue.sync { rig.music.sleep(5) }
        var told: [String: Any]?
        while told == nil, let event = client.nextEvent(timeout: 10) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "Naima" { told = event }
        }
        #expect((told?["music"] as? [String: Any])?["station"] as? Bool == true)
    }

    /// The station goes on until Music is stopped for something else. A choice that ends before that leaves it on.
    @Test func aStationIsToldOfStillWhenAnotherChoiceEndsBeforeMusicIsStoppedForIt() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        rig.music.stations = [try #require(MusicLink.station(Self.station)?.text): FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        rig.music.playlists.append(LibraryEntry(persistentID: "00000000000000E0", title: "Empty", trackCount: 0))
        rig.music.playlistContents["00000000000000E0"] = []
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        func isAStation() throws -> Bool? {
            let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
            return try #require(state["music"] as? [String: Any])["station"] as? Bool
        }
        #expect(try play(["source": "station", "stationId": Self.station], on: client).last?["stage"] as? String == "playing")
        #expect(try play(["source": "playlist", "playlistId": "00000000000000E0"], on: client).last?["message"] as? String == "That playlist has no tracks to play.")
        #expect(try isAStation() == true)

        // Music is still being asked about the playlist when somebody presses something.
        rig.musicQueue.sync { rig.music.whileItCounts = { Self.press("play", on: other) } }
        let events = try play(["source": "playlist", "playlistId": "00000000000000AB"], on: client)
        #expect(events.map { $0["reason"] as? String } == ["replaced"])
        #expect(!rig.sent.contains("stop"))
        #expect(try isAStation() == true)
    }

    /// Sends a command while the Music queue is held, and comes back once the helper has taken it: what is asked after it is
    /// answered without Music.
    private static func press(_ action: String, on client: RemoteClient) {
        client.send(#"{"type": "transport", "id": 900, "action": "\#(action)"}"#)
        _ = try? client.request(["type": "state"])
    }

    /// Music is on the station and nobody hears it yet, when it is tapped once more. An app follows the
    /// number of its last tap alone, so that one has to have an ending of its own.
    @Test func aStationTappedAgainBeforeItIsHeardIsSaidToPlayUnderTheNumberOfThatTap() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        let link = try #require(MusicLink.station(Self.station)?.text)
        rig.music.stations = [link: FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])]
        rig.music.buffering = 9
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        rig.musicQueue.sync {
            rig.music.whenItIsAsked = { [music = rig.music] in
                guard music.state == .playing else { return }
                music.whenItIsAsked = nil
                other.send(#"{"type": "play", "id": 901, "item": {"source": "station", "stationId": "\#(Self.station)"}}"#)
                // The helper has taken that tap once it answers what is asked after it.
                _ = try? other.request(["type": "state"])
            }
        }
        let first = try play(["source": "station", "stationId": Self.station], on: client)
        #expect(first.map { $0["stage"] as? String } == ["starting", "failed"])
        #expect(first.last?["reason"] as? String == "replaced")
        var second: [[String: Any]] = []
        while !["playing", "failed"].contains(second.last?["stage"] as? String ?? ""), let event = other.nextEvent(timeout: 10) {
            if event["type"] as? String == "play" { second.append(event) }
        }
        #expect(second.map { $0["stage"] as? String } == ["starting", "playing"])
        #expect(second.allSatisfy { $0["request"] as? Int == 901 })
        #expect(rig.sent == ["open \(link)"])
    }

    /// The helper has one queue for Music, and a station that is on already holds it for 15 seconds. On
    /// Dec 30, 2026 every remote said for as long that nothing was playing, and music was.
    @Test func theRemotesAreToldWhatPlaysWhileAStationIsWaitedFor() throws {
        let rig = try Rig(stations: [try #require(KeptStation(id: Self.station, title: "Night Shift"))])
        defer { rig.stop() }
        let station = FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])
        rig.music.stations = [try #require(MusicLink.station(Self.station)?.text): station]
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        let item: [String: Any] = ["source": "station", "stationId": Self.station]
        #expect(try play(item, on: client).last?["stage"] as? String == "playing")
        // The looks that follow a choice are through, and the station has been on for a while when it goes
        // on to its next track and is tapped again.
        Thread.sleep(forTimeInterval: 1.2)
        var toldMeanwhile = false
        rig.musicQueue.sync {
            rig.music.sleep(60)
            rig.music.begin(station, track: 1, at: 30)
            // The stand-in's 15 seconds are over at once. So the wait is held in its middle, on Music's own
            // queue, until a remote has been told: nobody else can look at Music as long as that.
            let tapped = rig.music.now()
            rig.music.whenItIsAsked = { [music = rig.music] in
                guard music.now() > tapped + 5 else { return }
                music.whenItIsAsked = nil
                while !toldMeanwhile, let event = other.nextEvent(timeout: 10) {
                    toldMeanwhile = event["type"] as? String == "state" && (event["track"] as? [String: Any])?["title"] as? String == "Spain"
                }
            }
        }
        #expect(try play(item, on: client).last?["reason"] as? String == "musicWentOn")
        #expect(toldMeanwhile)
    }

    @Test func musicAtVolumeZeroIsSaidAndNotPlayed() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.volume = 0 }
        let client = try rig.client()
        defer { client.close() }
        let events = try play(["source": "catalog", "albumId": 193085545], on: client)
        #expect(events.count == 1)
        #expect(events[0]["stage"] as? String == "failed")
        #expect(events[0]["reason"] as? String == "musicVolumeZero")
        #expect(rig.sent.isEmpty)
    }

    @Test func theVolumeIsSetTo100Only() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.volume = 40 }
        let client = try rig.client()
        defer { client.close() }
        #expect(code { try client.request(["type": "musicVolume", "percent": 60]) } == "volumeLocked")
        try client.request(["type": "musicVolume", "percent": 100])
        #expect(rig.musicQueue.sync { rig.music.volume } == 100)
    }

    @Test func theLibraryIsSearchedListedAndPlayed() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let found = try #require(try client.request(["type": "search", "text": "blue", "scope": "library"])["results"] as? [[String: Any]])
        #expect(found.first?["title"] as? String == "Blue in Green")
        let playlists = try #require(try client.request(["type": "playlists"])["playlists"] as? [[String: Any]])
        #expect(playlists.first?["title"] as? String == "Evening")
        let events = try play(try #require(found.first?["item"] as? [String: Any]), on: client)
        #expect(events.last?["stage"] as? String == "playing")
        #expect(rig.sent.suffix(2) == ["stop", "play library D1713CFD2CF13A31"])
        // The catalog was not asked: the library needs no network.
        #expect(rig.catalog.questions == 0)
    }

    /// One list of the library, as a reply gives it.
    func library(_ list: String, within: [String: Any]? = nil, fresh: Bool = false, on client: RemoteClient) throws -> [String: Any] {
        var request: [String: Any] = ["type": "library", "list": list]
        if let within { request["within"] = within }
        if fresh { request["fresh"] = true }
        return try #require(try client.request(request)["library"] as? [String: Any])
    }

    func titles(_ list: [String: Any], _ key: String = "items") -> [String?] {
        (list[key] as? [[String: Any]] ?? []).map { $0["title"] as? String }
    }

    @Test func theLibraryIsListedFromOneReadingAndNarrowedByItsOwnReferences() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let artists = try library("artists", on: client)
        #expect(titles(artists) == ["The Dave Brubeck Quartet", "Miles Davis"])
        #expect(artists["total"] as? Int == 2)
        let miles = try #require((artists["items"] as? [[String: Any]])?[1]["item"] as? [String: Any])
        let albums = try library("albums", within: miles, on: client)
        #expect(titles(albums) == ["Kind of Blue"])
        let album = try #require((albums["items"] as? [[String: Any]])?[0]["item"] as? [String: Any])
        let songs = try library("songs", within: album, on: client)
        #expect(titles(songs) == ["So What", "Blue in Green"])
        #expect(songs["revision"] as? String == artists["revision"] as? String)
        // Three lists, and Music was asked for its library once.
        #expect(rig.sent == ["library"])

        // A song of the list plays as a library track does. An album is listed, and not played.
        let first = try #require((songs["items"] as? [[String: Any]])?[0]["item"] as? [String: Any])
        let events = try play(first, on: client)
        #expect(events.last?["stage"] as? String == "playing")
        #expect(rig.sent.suffix(3) == ["look for library 00000000000000A1", "stop", "play library 00000000000000A1"])
        #expect(code { try client.request(["type": "play", "item": album]) } == "badRequest")
        #expect(rig.sent.count == 4)
        #expect(rig.catalog.questions == 0)
    }

    @Test func aFreshListIsReadFromMusicAgainAndAKeptOneIsNot() throws {
        let rig = try Rig(libraryFreshAfter: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let before = try library("songs", on: client)
        #expect(before["total"] as? Int == 3)
        rig.musicQueue.sync {
            rig.music.wholeLibrary.append(LibraryTrack(persistentID: "00000000000000D1", title: "Django", artist: "The Modern Jazz Quartet", album: "Django"))
        }
        // What was read a moment ago answers, and Music is not asked.
        let kept = try library("songs", on: client)
        #expect(kept["total"] as? Int == 3)
        #expect(kept["revision"] as? String == before["revision"] as? String)
        #expect(rig.sent == ["library"])
        // Asked for afresh, it is read again, and that reading is the one kept from then on.
        let fresh = try library("songs", fresh: true, on: client)
        #expect(fresh["total"] as? Int == 4)
        #expect(fresh["revision"] as? String != before["revision"] as? String)
        #expect(try library("artists", on: client)["total"] as? Int == 3)
        #expect(rig.sent == ["library", "library"])
    }

    @Test func whatIsKeptOfTheLibraryRunsOut() throws {
        let rig = try Rig(libraryKeptFor: 0.2)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        _ = try library("songs", on: client)
        _ = try library("albums", on: client)
        #expect(rig.sent == ["library"])
        Thread.sleep(forTimeInterval: 0.3)
        _ = try library("songs", on: client)
        #expect(rig.sent == ["library", "library"])
        // A fresh list is not read again from a Music that was asked this short a time ago.
        _ = try library("songs", fresh: true, on: client)
        #expect(rig.sent == ["library", "library"])
    }

    @Test func aPlaylistListsItsTracksAndIsPlayedFromOneOfThem() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let reference: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        let playlist = try #require(try client.request(["type": "playlist", "playlist": reference])["playlist"] as? [String: Any])
        #expect(playlist["title"] as? String == "Evening")
        #expect(playlist["total"] as? Int == 2)
        #expect(titles(playlist, "tracks") == ["So What", "Blue in Green"])
        // The next page is answered from what was read for the first.
        let rest = try #require(try client.request(["type": "playlist", "playlist": reference, "offset": 1, "limit": 1])["playlist"] as? [String: Any])
        #expect(titles(rest, "tracks") == ["Blue in Green"])
        #expect(rig.sent == ["playlist tracks 00000000000000AB"])

        let second = try #require((rest["tracks"] as? [[String: Any]])?[0]["item"] as? [String: Any])
        let events = try play(second, on: client)
        #expect(events.last?["stage"] as? String == "playing")
        #expect(rig.sent.suffix(2) == ["stop", "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"])

        // A playlist Music does not have, and a track that has left its playlist.
        #expect(code { try client.request(["type": "playlist", "playlist": ["source": "playlist", "playlistId": "00000000000000CD"]]) } == "badRequest")
        let gone: [String: Any] = ["source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "00000000000000FF", "index": 2]
        let before = rig.sent.count
        let failed = try play(gone, on: client)
        #expect(failed.last?["stage"] as? String == "failed")
        #expect(failed.last?["message"] as? String == "Music no longer has what was chosen.")
        // Music was asked for it, and was not stopped for it.
        #expect(rig.sent.dropFirst(before) == ["look for playlist 00000000000000AB track 00000000000000FF"])
    }

    @Test func aPlaylistWithNoTracksFailsAndWhatWasPlayingGoesOn() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync {
            rig.music.playlists.append(LibraryEntry(persistentID: "00000000000000EE", title: "Nothing yet", trackCount: 0))
            rig.music.playlistContents["00000000000000EE"] = []
        }
        let client = try rig.client()
        defer { client.close() }
        // The listener has an album on.
        let first = try play(["source": "catalog", "albumId": 193085545], on: client)
        #expect(first.last?["stage"] as? String == "playing")
        let before = rig.sent.count

        let events = try play(["source": "playlist", "playlistId": "00000000000000EE"], on: client)
        // The request was accepted, as every play is, and one event says why nothing came of it.
        #expect(events.map { $0["stage"] as? String } == ["failed"])
        #expect(events.last?["reason"] as? String == "playFailed")
        #expect(events.last?["playingInstead"] == nil)
        #expect(events.last?["message"] as? String == "That playlist has no tracks to play.")
        // One question to Music and no command: the album goes on.
        #expect(rig.sent.dropFirst(before) == ["look for playlist 00000000000000EE"])
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["music"] as? [String: Any])?["player"] as? String == "playing")
        #expect((state["track"] as? [String: Any])?["album"] as? String == "Time Out")
    }

    /// The words a refused request came back with.
    func words(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch let RemoteClient.Failure.refused(_, message, _) {
            return message
        } catch {
            return "\(error)"
        }
    }

    @Test func aTrackIsPutNextAndWhatPlaysGoesOn() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // The listener has an album on.
        let first = try play(["source": "catalog", "albumId": 193085545], on: client)
        #expect(first.last?["stage"] as? String == "playing")
        let before = rig.sent.count

        let reply = try client.request(["type": "playNext", "item": ["source": "catalog", "albumId": 193085545, "trackId": 3]])
        #expect(reply["ok"] as? Bool == true)
        // One thing was sent to Music, and what plays was not touched.
        #expect(rig.sent.dropFirst(before) == ["play next music://music.apple.com/us/album/193085545?i=3"])
        #expect(rig.musicQueue.sync { rig.music.linedUpNext } == ["Take Five"])
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "Blue Rondo À la Turk")
        #expect(rig.musicQueue.sync { rig.music.state } == .playing)
        // A track of the library, and one of a playlist, by the references the lists gave.
        try client.request(["type": "playNext", "item": ["source": "library", "libraryId": "D1713CFD2CF13A31"]])
        try client.request(["type": "playNext", "item": [
            "source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "00000000000000A1", "index": 1
        ]])
        #expect(rig.sent.suffix(2) == ["look for playlist 00000000000000AB track 00000000000000A1", "play next playlist 00000000000000AB track 00000000000000A1"])
        #expect(rig.musicQueue.sync { rig.music.linedUpNext } == ["So What", "Blue in Green", "Take Five"])

        // The next track is then the one put next last.
        try client.request(["type": "transport", "action": "next"])
        rig.musicQueue.sync { rig.music.sleep(1) }
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "So What")
    }

    @Test func whatCannotBePutNextIsRefusedInWordsAndMusicIsLeftAsItWas() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let found: [String: Any] = ["source": "catalog", "albumId": 193085545, "trackId": 3]
        // Nothing plays yet.
        #expect(code { try client.request(["type": "playNext", "item": found]) } == "playFailed")
        #expect(words { try client.request(["type": "playNext", "item": found]) } == "Nothing is playing to put it after.")
        #expect(rig.sent.isEmpty)

        _ = try play(["source": "catalog", "albumId": 193085545], on: client)
        let before = rig.sent.count
        // An album and a playlist are more than one track.
        #expect(code { try client.request(["type": "playNext", "item": ["source": "catalog", "albumId": 193085545]]) } == "badRequest")
        #expect(code { try client.request(["type": "playNext", "item": ["source": "playlist", "playlistId": "00000000000000AB"]]) } == "badRequest")
        #expect(code { try client.request(["type": "playNext"]) } == "badRequest")
        // An album the catalog does not have.
        #expect(code { try client.request(["type": "playNext", "item": ["source": "catalog", "albumId": 5, "trackId": 6]]) } == "searchUnavailable")
        #expect(rig.sent.count == before)
        // A Mac that has not let the helper use Music's window.
        rig.musicQueue.sync { rig.music.windowAllowed = false }
        #expect(code { try client.request(["type": "playNext", "item": found]) } == "musicRefused")
        #expect(words { try client.request(["type": "playNext", "item": found]) }?.contains("System & App Protection Override") == true)
        #expect(rig.musicQueue.sync { rig.music.linedUpNext }.isEmpty)
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "Blue Rondo À la Turk")
    }

    @Test func aTrackIsNotPutNextWhileAChoiceIsBeingStarted() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // A Music that takes a tenth of a second over each look, so that a play sequence lasts a while.
        rig.musicQueue.sync { rig.music.eachReadTakes = 0.1 }
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": ["source": "catalog", "albumId": 193085545, "trackId": 3]], onEvent: keep)
        // Its first stage says that the sequence is under way.
        while events.isEmpty {
            guard let event = client.nextEvent(timeout: 10) else { break }
            keep(event)
        }
        #expect(events.first?["stage"] as? String == "opening")

        var refusal: String?
        do {
            try client.request(["type": "playNext", "item": ["source": "library", "libraryId": "D1713CFD2CF13A31"]], onEvent: keep)
        } catch let RemoteClient.Failure.refused(code, message, _) {
            refusal = "\(code): \(message)"
        }
        #expect(refusal == "playFailed: Music is still starting what was chosen. Ask again when it plays.")
        // The sequence goes on to its end, and Music was sent nothing for the track.
        while !events.contains(where: { ["playing", "failed"].contains($0["stage"] as? String ?? "") }) {
            guard let event = client.nextEvent(timeout: 20) else { break }
            keep(event)
        }
        #expect(events.last?["stage"] as? String == "playing")
        #expect(!rig.sent.contains { $0.hasPrefix("play next") || $0.hasPrefix("look for") })

        // Asked again when it plays, the track is taken.
        rig.musicQueue.sync { rig.music.eachReadTakes = 0 }
        try client.request(["type": "playNext", "item": ["source": "library", "libraryId": "D1713CFD2CF13A31"]])
        #expect(rig.musicQueue.sync { rig.music.linedUpNext } == ["Blue in Green"])
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "Take Five")
    }

    @Test func shuffleIsSetAndTheStateSaysSoToEveryHandset() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        let before = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((before["music"] as? [String: Any])?["shuffle"] as? Bool == false)

        try client.request(["type": "shuffle", "on": true])
        #expect(rig.sent == ["shuffle on"])
        // The handset that did not ask is told as well.
        var told = false
        while let event = other.nextEvent(timeout: 5) {
            if event["type"] as? String == "state", (event["music"] as? [String: Any])?["shuffle"] as? Bool == true {
                told = true
                break
            }
        }
        #expect(told)
        #expect(code { try client.request(["type": "shuffle"]) } == "badRequest")
        #expect(code { try client.request(["type": "shuffle", "on": 1]) } == "badRequest")
    }

    /// Music levels the tracks of a station, and leaves off in the middle of one when a track is put next.
    @Test func everyHandsetIsToldWhenNothingButTheLevelOfTheTrackChanges() throws {
        let said = SaidByRateCue(level: 58)
        let rig = try Rig(rateCue: { said.status })
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Wicks", tracks: ["Lamp Light"], artist: "The Tin Lanterns"), at: 60, length: 200)
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        let before = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((before["music"] as? [String: Any])?["soundCheckLevel"] as? Int == 58)
        #expect((before["device"] as? [String: Any])?["switching"] as? Bool == true)

        said.set(level: 100)
        for handset in [client, other] {
            var told: [String: Any]?
            while told == nil, let event = handset.nextEvent(timeout: 5) {
                if event["type"] as? String == "state", (event["music"] as? [String: Any])?["soundCheckLevel"] as? Int == 100 { told = event }
            }
            #expect((told?["track"] as? [String: Any])?["title"] as? String == "Lamp Light")
        }
        #expect(rig.sent.isEmpty)
    }

    /// RateCue can have the master's record a moment after the rest of the state is out.
    @Test func everyHandsetIsToldHowTheTrackWasMasteredAsSoonAsRateCueKnows() throws {
        let said = SaidByRateCue(level: 100)
        let rig = try Rig(rateCue: { said.status })
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Wicks", tracks: ["Lamp Light"], artist: "The Tin Lanterns"), at: 60, length: 200)
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        let before = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect(before["master"] == nil)

        said.set(loudness: -8.25)
        for handset in [client, other] {
            var told: [String: Any]?
            while told == nil, let event = handset.nextEvent(timeout: 5) {
                if event["type"] as? String == "state", let master = event["master"] as? [String: Any] { told = master }
            }
            #expect(told?["loudness"] as? Double == -8.25)
            #expect(told?["truePeak"] as? Double == 0.5)
        }
        #expect(rig.sent.isEmpty)
    }

    @Test func aPlaylistIsPlayedShuffledAndTheChoiceAfterItKeepsItsOrder() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        let events = try play(evening, shuffled: true, on: client)
        // Answered as a play is: accepted, and then its stages, which name the request.
        #expect(events.map { $0["stage"] as? String } == ["starting", "playing"])
        #expect(rig.sent == ["look for playlist 00000000000000AB", "shuffle on", "stop", "play playlist 00000000000000AB"])
        var state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "Blue in Green")
        #expect((state["music"] as? [String: Any])?["shuffle"] as? Bool == true)

        // The same playlist by the other button. Music's shuffle was left on, and is turned off for it.
        let before = rig.sent.count
        _ = try play(evening, on: client)
        #expect(rig.sent.dropFirst(before) == ["look for playlist 00000000000000AB", "shuffle off", "stop", "play playlist 00000000000000AB"])
        state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "So What")
        // Once more, and nothing is sent about shuffle: it is off.
        _ = try play(evening, on: client)
        #expect(rig.sent.suffix(3) == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])

        // A playlist is what is shuffled, and nothing else.
        let sentSoFar = rig.sent.count
        #expect(code { try client.request(["type": "playShuffled", "item": ["source": "catalog", "albumId": 193085545]]) } == "badRequest")
        #expect(words { try client.request(["type": "playShuffled", "item": ["source": "library", "libraryId": "D1713CFD2CF13A31"]]) }
            == "playShuffled needs the reference of a playlist.")
        #expect(code { try client.request(["type": "playShuffled"]) } == "badRequest")
        #expect(rig.sent.count == sentSoFar)
    }

    @Test func aShuffleThatMusicLetsGoByIsRefusedInWordsAndNothingChanges() throws {
        let rig = try Rig()
        defer { rig.stop() }
        // Behind a station Music leaves its shuffle off, and gives no error.
        rig.musicQueue.sync {
            rig.music.shuffleIsTheLibrarysAlone = true
            rig.music.startPlaying(FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"]))
        }
        let client = try rig.client()
        defer { client.close() }
        var refusal: String?
        do {
            try client.request(["type": "shuffle", "on": true])
        } catch let RemoteClient.Failure.refused(code, message, _) {
            refusal = "\(code): \(message)"
        }
        #expect(refusal == "playFailed: Music leaves its shuffle off while this plays.")
        #expect(rig.sent == ["shuffle on"])
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["music"] as? [String: Any])?["shuffle"] as? Bool == false)
        #expect((state["track"] as? [String: Any])?["title"] as? String == "Naima")
        // With something of the library on, it is taken again.
        rig.musicQueue.sync { rig.music.shuffleIsTheLibrarysAlone = false }
        try client.request(["type": "shuffle", "on": true])
        #expect(rig.musicQueue.sync { rig.music.shuffle })
    }

    @Test func aPlaylistChosenBehindAStationIsPlayedAsAskedThoughMusicSaidOtherwise() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let station = FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])
        // As the Hi-Fi Mac stood on Dec 25, 2026: a station on, and Music's own shuffle on behind it.
        rig.musicQueue.sync {
            rig.music.shuffleIsTheLibrarysAlone = true
            rig.music.shuffle = true
            rig.music.startPlaying(station)
        }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        let shuffled = { () throws -> Bool? in
            let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
            return (state["music"] as? [String: Any])?["shuffle"] as? Bool
        }
        #expect(try shuffled() == false)
        let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
        let events = try play(evening, on: client)
        // One start and one playing are said, whatever it took.
        #expect(events.map { $0["stage"] as? String } == ["starting", "playing"])
        #expect(rig.sent == [
            "look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB",
            "shuffle off", "stop", "play playlist 00000000000000AB"
        ])
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "So What")
        #expect(try shuffled() == false)

        // And asked for shuffled behind the station, now that the setting is off.
        rig.musicQueue.sync { rig.music.startPlaying(station) }
        _ = try play(evening, shuffled: true, on: client)
        #expect(rig.musicQueue.sync { try? rig.music.nowPlaying().track?.title } == "Blue in Green")
        #expect(try shuffled() == true)
        // The log has each, with how Music's shuffle was, and names nothing that played.
        #expect(rig.serverQueue.sync { written }.filter { $0.contains("begun twice") } == [
            "A playlist was begun twice: Music's shuffle was on, and Music said so only once it had begun.",
            "A playlist was begun twice: Music's shuffle was off, and Music said so only once it had begun."
        ])
    }

    @Test func aPlaylistWithNoTracksAskedForShuffledChangesNothing() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync {
            rig.music.playlists.append(LibraryEntry(persistentID: "00000000000000EE", title: "Nothing yet", trackCount: 0))
            rig.music.playlistContents["00000000000000EE"] = []
        }
        let client = try rig.client()
        defer { client.close() }
        _ = try play(["source": "catalog", "albumId": 193085545], on: client)
        let before = rig.sent.count
        let events = try play(["source": "playlist", "playlistId": "00000000000000EE"], shuffled: true, on: client)
        #expect(events.map { $0["stage"] as? String } == ["failed"])
        #expect(events.last?["message"] as? String == "That playlist has no tracks to play.")
        // One question, and neither shuffle nor stop: the album goes on, in its order.
        #expect(rig.sent.dropFirst(before) == ["look for playlist 00000000000000EE"])
        #expect(rig.musicQueue.sync { rig.music.shuffle } == false)
        // And a playlist Music does not have.
        let gone = try play(["source": "playlist", "playlistId": "00000000000000CD"], shuffled: true, on: client)
        #expect(gone.last?["message"] as? String == "Music no longer has what was chosen.")
        #expect(rig.sent.last == "look for playlist 00000000000000CD")
    }

    @Test func aFoundTrackChosenWhileMusicIsShuffledIsReachedAndShuffleIsLeftOff() throws {
        let rig = try Rig()
        defer { rig.stop() }
        // Shuffle was left on, by a playlist played shuffled or by someone at the Mac.
        rig.musicQueue.sync { rig.music.shuffle = true }
        let client = try rig.client()
        defer { client.close() }
        let events = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        #expect(events.last?["stage"] as? String == "playing")
        // Off before the album is started, since the track is reached in the album's order, and off after.
        #expect(rig.sent == ["shuffle off", "open music://music.apple.com/us/album/193085545?i=3", "stop", "play", "next", "next"])
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "Take Five")
        #expect((state["music"] as? [String: Any])?["shuffle"] as? Bool == false)
    }

    @Test func aHelperSetToLeaveMusicsShuffleAlonePutsItBackAfterAFoundTrack() throws {
        let rig = try Rig(playTurnsShuffleOff: false)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.shuffle = true }
        let client = try rig.client()
        defer { client.close() }
        // The track is still reached with shuffle off, and shuffle is on again once it is heard.
        _ = try play(["source": "catalog", "albumId": 193085545, "trackId": 3], on: client)
        #expect(rig.sent == ["shuffle off", "open music://music.apple.com/us/album/193085545?i=3", "stop", "play", "next", "next", "shuffle on"])
        // A playlist by the plain button is then sent nothing about shuffle, and Music shuffles it.
        let before = rig.sent.count
        _ = try play(["source": "playlist", "playlistId": "00000000000000AB"], on: client)
        #expect(rig.sent.dropFirst(before) == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])
        #expect(rig.musicQueue.sync { rig.music.shuffle } == true)
    }

    @Test func aChangeInMusicIsSentToEveryHandset() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let first = try rig.client()
        defer { first.close() }
        let second = try rig.client()
        defer { second.close() }
        _ = try play(["source": "catalog", "albumId": 193085545], on: first)
        // The other handset did not ask for anything, and is told what is playing.
        var told: [String: Any]?
        while let event = second.nextEvent(timeout: 5) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "Blue Rondo À la Turk" {
                told = event
                break
            }
        }
        #expect(told != nil)
        #expect((told?["music"] as? [String: Any])?["player"] as? String == "playing")
    }

    @Test func aStoppingHelperSaysGoodbye() throws {
        let rig = try Rig()
        let client = try rig.client()
        defer { client.close() }
        rig.stop()
        var goodbye: [String: Any]?
        while let event = client.nextEvent(timeout: 3) {
            if event["type"] as? String == "bye" { goodbye = event }
        }
        #expect(goodbye?["reason"] as? String == "stopping")
    }
}
