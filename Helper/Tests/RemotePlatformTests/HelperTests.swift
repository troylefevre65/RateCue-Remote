// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// The catalog, answered from fixed values and counting what it is asked.
final class FakeCatalog: CatalogSearching {
    static let album = CatalogAlbum(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", tracks: [
        CatalogTrack(trackID: 1, albumID: 193085545, title: "Blue Rondo À la Turk", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 1),
        CatalogTrack(trackID: 2, albumID: 193085545, title: "Strange Meadow Lark", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 2),
        CatalogTrack(trackID: 3, albumID: 193085545, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 3)
    ])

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

    func songs(matching text: String, limit: Int) throws -> [CatalogTrack] {
        count()
        return Array(Self.album.tracks.filter { $0.title.localizedCaseInsensitiveContains(text) }.prefix(limit))
    }

    func albums(matching text: String, limit: Int) throws -> [CatalogAlbumSummary] {
        count()
        return [CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 3)]
    }

    func album(_ albumID: Int) throws -> CatalogAlbum {
        count()
        guard albumID == Self.album.albumID else { throw CatalogParser.Failure.noAlbum }
        return Self.album
    }
}

/// A helper with a stand-in for Music, listening on a port of its own on this Mac.
final class Rig {
    static let token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    /// The smallest PNG: one pixel.
    static let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!

    /// One certificate for all the tests, made by the system's openssl in a folder of its own.
    static let identity: HelperIdentity = {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-tests-\(ProcessInfo.processInfo.processIdentifier)")
        return try! HelperIdentity.loadOrMake(in: folder)
    }()

    let music = FakeMusic()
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
        handsets: HandsetList = HandsetList(), helloWithin: Double? = nil, commandWithin: Double? = nil,
        libraryKeptFor: Double? = nil, libraryFreshAfter: Double? = nil
    ) throws {
        let fake = FakeMusic.Album(title: "Time Out", tracks: FakeCatalog.album.tracks.map(\.title))
        music.albums = [MusicLink.album(193085545)!.text: fake, MusicLink.album(193085545, track: 3)!.text: fake]
        music.library = [LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")]
        music.playlists = [LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 12)]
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
        let music = self.music
        var parts = HelperRuntime.Parts(
            music: music, pacing: music, rateCue: { nil }, catalog: catalog,
            artwork: { try music.nowPlaying().track.map { ($0.databaseID, Rig.png) } }
        )
        if let helloWithin { parts.helloWithin = helloWithin }
        if let commandWithin { parts.commandWithin = commandWithin }
        if let libraryKeptFor { parts.libraryKeptFor = libraryKeptFor }
        if let libraryFreshAfter { parts.libraryFreshAfter = libraryFreshAfter }
        runtime = HelperRuntime(parts: parts, server: server, serverQueue: serverQueue, musicQueue: musicQueue)
        port = try server.start(reach: .thisMacOnly)
        runtime.start()
        server.handsetsChanged = { [weak self] list in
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
        let reply = try client.request(["type": "search", "text": "take", "scope": "catalog", "kind": "songs"])
        let results = try #require(reply["results"] as? [[String: Any]])
        #expect(results.count == 1)
        #expect(results[0]["title"] as? String == "Take Five")
        #expect(ItemReference(json: results[0]["item"]) == .catalog(albumID: 193085545, trackID: 3))
        try client.request(["type": "search", "text": "Take", "scope": "catalog", "kind": "songs"])
        #expect(rig.catalog.questions == 1)

        let albums = try client.request(["type": "search", "text": "time out", "kind": "albums"])
        #expect(((albums["results"] as? [[String: Any]])?.first)?["kind"] as? String == "album")
    }

    @Test func theTwentyFirstSearchInAMinuteIsToldToWait() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        for number in 1...20 { try client.request(["type": "search", "text": "query \(number)"]) }
        do {
            try client.request(["type": "search", "text": "query 21"])
            Issue.record("The 21st search was answered.")
        } catch let RemoteClient.Failure.refused(code, _, fields) {
            #expect(code == "searchLimited")
            #expect((fields["retryAfter"] as? Int ?? 0) > 0)
        }
        #expect(rig.catalog.questions == 20)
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

    /// Sends a play request and gathers the `play` events that follow, to the one that ends them.
    func play(_ item: [String: Any], on client: RemoteClient) throws -> [[String: Any]] {
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": item], onEvent: keep)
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
