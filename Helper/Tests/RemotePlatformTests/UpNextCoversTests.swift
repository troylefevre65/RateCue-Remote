// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Apple's search service with a few albums, which keeps what it was asked. The albums are made up.
final class Shelf: CatalogSearching, @unchecked Sendable {
    /// The address of an album's cover, in the form the service gives one.
    static func cover(_ album: Int) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/aa/bb/\(album)/cover.jpg/100x100bb.jpg" }

    static func album(_ number: Int, _ title: String, _ artist: String) -> CatalogAlbumSummary {
        CatalogAlbumSummary(albumID: number, title: title, artist: artist, trackCount: 9, artworkURL: cover(number))
    }

    /// A song of an album that is by somebody else, or by nobody in particular.
    static func song(_ title: String, _ artist: String, on album: CatalogAlbumSummary) -> CatalogTrack {
        CatalogTrack(trackID: album.albumID * 10, albumID: album.albumID, title: title, artist: artist, album: album.title, trackNumber: 1, artworkURL: album.artworkURL)
    }

    private let lock = NSLock()
    private let albums: [CatalogAlbumSummary]
    private let songs: [CatalogTrack]
    /// The albums that no search gives, and that are in their artist's list.
    private let leftOut: Set<Int>
    private var questions: [String] = []
    private var gate: DispatchSemaphore?
    private var unanswered: String?

    init(_ albums: [CatalogAlbumSummary], songs: [CatalogTrack] = [], leavingOut leftOut: Set<Int> = []) {
        self.albums = albums
        self.songs = songs
        self.leftOut = leftOut
    }

    /// Each question as it came, in a few words.
    var asked: [String] { lock.withLock { questions } }

    /// The next question is not answered until this is signalled.
    func hold(until gate: DispatchSemaphore) { lock.withLock { self.gate = gate } }

    /// The next asking of this question gets no answer.
    func leaveUnanswered(_ question: String) { lock.withLock { unanswered = question } }

    private func note(_ question: String) throws {
        let (held, isAnswered) = lock.withLock { () -> (DispatchSemaphore?, Bool) in
            questions.append(question)
            defer {
                gate = nil
                if unanswered == question { unanswered = nil }
            }
            return (gate, unanswered != question)
        }
        _ = held?.wait(timeout: .now() + 10)
        if !isAnswered { throw SearchService.Failure.noAnswer("the stand-in is set not to answer") }
    }

    private func artistID(_ name: String) -> Int { 9_000 + (Array(Set(albums.map(\.artist))).sorted().firstIndex(of: name) ?? 0) }

    func songs(matching text: String, limit: Int) throws -> [CatalogTrack] { try note("songs \(text)"); return [] }

    func albums(matching text: String, limit: Int) throws -> [CatalogAlbumSummary] {
        try note("albums \(text)")
        // As Apple's does, it finds an album by its name, and by its own artist's and its name.
        return albums.filter { !leftOut.contains($0.albumID) && [$0.title, "\($0.artist) \($0.title)"].contains(text) }
    }

    func album(_ albumID: Int, while wanted: () -> Bool) throws -> CatalogAlbum { try note("album \(albumID)"); throw CatalogParser.Failure.noAlbum }

    func albums(numbered albumIDs: [Int]) throws -> [CatalogAlbumSummary] {
        try note("albums numbered \(albumIDs)")
        return albums.filter { albumIDs.contains($0.albumID) }
    }

    func artists(matching text: String, limit: Int, while wanted: () -> Bool) throws -> [CatalogArtistSummary] {
        try note("artists \(text)")
        return Set(albums.map(\.artist)).filter { $0 == text }.map { CatalogArtistSummary(artistID: artistID($0), name: $0) }
    }

    func albums(ofArtist artistID: Int) throws -> CatalogArtistAlbums {
        let theirs = albums.filter { self.artistID($0.artist) == artistID }
        try note("list of \(theirs.first?.artist ?? "nobody")")
        return CatalogArtistAlbums(artistID: artistID, name: theirs.first?.artist ?? "", albums: theirs)
    }

    func songs(ofArtists artistIDs: [Int], limit: Int, while wanted: () -> Bool) throws -> [Int: [CatalogTrack]] { try note("songs of artists"); return [:] }
    func albums(ofArtists artistIDs: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]] { try note("albums of artists"); return [:] }
    func songs(ofAlbums albumIDs: [Int], while wanted: () -> Bool) throws -> [CatalogTrack] {
        try note("songs of albums \(albumIDs)")
        return songs.filter { albumIDs.contains($0.albumID) }
    }
}

/// The library's tracks as Music's Remote service gives them, and how often it was asked for them.
final class FakeLibrary: LibraryNumbering, @unchecked Sendable {
    private let lock = NSLock()
    private var gives: Result<[MusicsLibrary.Track], UpNextFailure>
    private var askings = 0
    private var gate: DispatchSemaphore?

    init(_ tracks: [MusicsLibrary.Track] = []) { gives = .success(tracks) }

    func set(_ new: Result<[MusicsLibrary.Track], UpNextFailure>) { lock.withLock { gives = new } }

    var asked: Int { lock.withLock { askings } }

    /// Each answer from now on waits until this is signalled.
    func hold(until gate: DispatchSemaphore) { lock.withLock { self.gate = gate } }

    func libraryNumbers() throws -> LibraryNumbers {
        let held = lock.withLock {
            askings += 1
            return gate
        }
        _ = held?.wait(timeout: .now() + 10)
        let tracks = try lock.withLock { try gives.get() }
        return try #require(LibraryNumbers(database: 61, items: MusicsLibrary.items(tracks)))
    }
}

@Suite struct UpNextCoversTests {
    private static let lanterns = "The Tin Lanterns", others = "Some Others"

    /// A line of a station, or of an album of the catalog.
    private func line(_ title: String, _ artist: String = Self.lanterns, on album: String, _ origin: UpNext.Origin? = .catalog) -> UpNext.Line {
        UpNext.Line(title: title, artist: artist, album: album, duration: 200, origin: origin)
    }

    /// The names of the covers in the list a handset is given.
    private func names(_ client: RemoteClient) throws -> [String?] {
        let list = try #require(try client.request(["type": "upNext"])["upNext"] as? [String: Any])
        return try #require(list["tracks"] as? [[String: Any]]).map { $0["artwork"] as? String }
    }

    /// Whether a picture comes for a name.
    private func picture(_ name: String?, _ client: RemoteClient, size: Int = 200) throws -> Bool {
        let reply = try client.request(["type": "artwork", "ref": try #require(name), "size": size])
        return Data(base64Encoded: reply["data"] as? String ?? "")?.starts(with: [0xFF, 0xD8]) == true
    }

    private func words(_ album: String, by artist: String = Self.lanterns) -> String? { CoverName.name(artist: artist, album: album) }

    @Test func aLineOfAppleMusicHasANameForItsCoverAndNobodyIsAskedForOne() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns)]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [
            line("Lamp Light", on: "Wicks"), line("Murmur", on: "Wicks"), line("Say It Plain", Self.others, on: "Elsewhere"),
            // No album could be told from others without its name or without the artist's.
            line("Far Down", on: ""), line("Far Down", "", on: "Under"),
            // Nobody can say whose this one is.
            line("Deep Cut", on: "Under", nil)
        ])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let given = try names(client)
        #expect(given == [words("Wicks"), words("Wicks"), words("Elsewhere", by: Self.others), nil, nil, nil])
        #expect(given[0] != nil && given[0] != given[2])
        #expect(try names(client) == given)
        #expect(shelf.asked.isEmpty)
        #expect(covers.asked.isEmpty)
        #expect(rig.sent.isEmpty)
    }

    @Test func itsCoverIsLookedForByTheArtistAndTheAlbumWhenItIsAskedForAndTheTitleIsNotSent() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns), Shelf.album(21, "Wicks", Self.others)]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks"), line("Murmur", on: "Wicks")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let name = try names(client)[0]
        #expect(try picture(name, client))
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks"])
        #expect(covers.asked == ["200|\(Shelf.cover(13))"])
        // Asked for again it is there, and at a larger size it takes the image host and no search.
        #expect(try picture(name, client))
        #expect(try picture(name, client, size: 600))
        #expect(shelf.asked.count == 1)
        #expect(covers.asked.count == 2)
        // A line of the same album that has its number needs no search either.
        #expect(try picture("cover-13", client))
        #expect(shelf.asked.count == 1)
        // The line keeps its name, so that a handset does not ask for the same picture under another.
        #expect(try names(client) == [name, name])
        #expect(rig.sent.isEmpty)
    }

    @Test func anAlbumNoSearchGivesIsLookedForInItsArtistsListAndOneNobodyHasIsLookedForOnce() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns)], leavingOut: [13]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks"), line("Far Down", on: "Under")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let given = try names(client)
        #expect(try picture(given[0], client))
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks", "albums Wicks", "artists The Tin Lanterns", "list of The Tin Lanterns"])
        #expect(covers.asked == ["200|\(Shelf.cover(13))"])
        #expect(code { _ = try picture(given[1], client) } == "badRequest")
        let after = shelf.asked
        #expect(after.dropFirst(4).prefix(3) == ["albums The Tin Lanterns Under", "albums Under", "artists The Tin Lanterns"])
        #expect(code { _ = try picture(given[1], client) } == "badRequest")
        #expect(shelf.asked == after)
        // No title went out for either.
        #expect(!after.contains { $0.contains("Lamp Light") || $0.contains("Far Down") })
    }

    /// A film's music is mostly by "Various Artists", which no search finds by one of them.
    @Test func anAlbumBySomebodyElseIsTheLinesWhenItHasTheSong() throws {
        let film = Shelf.album(31, "Night Train (Music from the Film)", "Various Artists"), another = Shelf.album(32, "Hits", "Various Artists"), third = Shelf.album(33, "Hits", Self.others)
        let shelf = Shelf([film, another, third], songs: [
            Shelf.song("Opening", Self.others, on: film), Shelf.song("LAMP LIGHT", "The Tin  Lanterns", on: film),
            // The title is there by somebody else, and the artist with another title.
            Shelf.song("Murmur", Self.others, on: another), Shelf.song("Far Down", Self.lanterns, on: third)
        ])
        let covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: film.title), line("Murmur", on: "Hits")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let given = try names(client)
        #expect(try picture(given[0], client))
        #expect(shelf.asked == ["albums The Tin Lanterns \(film.title)", "albums \(film.title)", "songs of albums [31]"])
        #expect(covers.asked == ["200|\(Shelf.cover(31))"])
        #expect(code { _ = try picture(given[1], client) } == "badRequest")
        #expect(shelf.asked.dropFirst(3) == ["albums The Tin Lanterns Hits", "albums Hits", "songs of albums [32, 33]", "artists The Tin Lanterns"])
        #expect(!shelf.asked.contains { $0.contains("Lamp Light") || $0.contains("Murmur") })
    }

    /// A cover can be put off half way, and is asked for again then.
    @Test func whatWasLookedForInVainIsNotLookedForAgainWhenALaterQuestionHadNoAnswer() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns)], leavingOut: [13])
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let name = try names(client)[0]
        shelf.leaveUnanswered("artists The Tin Lanterns")
        #expect(code { _ = try picture(name, client) } == "badRequest")
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks", "albums Wicks", "artists The Tin Lanterns"])
        #expect(try picture(name, client))
        #expect(shelf.asked.dropFirst(3) == ["artists The Tin Lanterns", "list of The Tin Lanterns"])
    }

    @Test func whatWasFoundForALineIsThereWhenItsTrackPlays() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns)]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Wicks", tracks: ["Murmur"], artist: Self.lanterns), at: 60, length: 200)
        let client = try rig.client()
        defer { client.close() }
        #expect(try picture(try names(client)[0], client))
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect(try picture((state["track"] as? [String: Any])?["artwork"] as? String, client))
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks"])
        #expect(rig.musicQueue.sync { rig.music.picturesAskedAt }.isEmpty)
    }

    /// Two albums of one name by one artist have one name for their covers, and the title says which it is.
    @Test func whereTheArtistHasTwoAlbumsOfThatNameThePlayingTrackIsAskedForByItsTitle() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns), Shelf.album(14, "Wicks", Self.lanterns)]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Wicks", tracks: ["Lamp Light"], artist: Self.lanterns), at: 60, length: 200)
        let client = try rig.client()
        defer { client.close() }
        #expect(try picture(try names(client)[0], client))
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks"])
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        _ = try picture((state["track"] as? [String: Any])?["artwork"] as? String, client)
        #expect(shelf.asked.dropFirst().first == "songs Lamp Light The Tin Lanterns Wicks")
    }

    @Test func aTrackOfTheLibraryHasItsAlbumsNumberAndNoWordOfItIsSent() throws {
        let shelf = Shelf([Shelf.album(11, "Plain Spoken", Self.lanterns), Shelf.album(21, "Elsewhere", Self.others)]), covers = FakeCovers()
        let library = FakeLibrary([
            (101, "Say It Plain", Self.lanterns, "Plain Spoken", 11), (102, "Murmur", Self.others, "Elsewhere", 21),
            (103, "A Recording", "Somebody", "At Home", nil), (104, "Gone", "Somebody", "No Longer Sold", 31)
        ])
        let reader = FakeUpNext(.success(UpNext(lines: [
            line("Say It Plain", on: "Plain Spoken", .library(database: 61, item: 101)), line("Murmur", Self.others, on: "Elsewhere", .library(database: 61, item: 102)),
            line("A Recording", "Somebody", on: "At Home", .library(database: 61, item: 103)), line("Gone", "Somebody", on: "No Longer Sold", .library(database: 61, item: 104)),
            // A station plays a track the listener has, and Music gives it as any other of a station.
            line("Murmur", Self.others, on: "Elsewhere"), line("A Recording", "Somebody", on: "At Home")
        ])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: library)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try names(client) == ["cover-11", "cover-21", nil, "cover-31", "cover-21", nil])
        #expect(shelf.asked.isEmpty)
        // One question has all of them, and the album Apple no longer has is not asked for again.
        #expect(try picture("cover-11", client))
        #expect(shelf.asked.count == 1)
        #expect(shelf.asked[0].hasPrefix("albums numbered [11, "))
        #expect(try picture("cover-21", client))
        #expect(code { _ = try picture("cover-31", client) } == "badRequest")
        #expect(shelf.asked.count == 1)
        #expect(Set(covers.asked) == ["200|\(Shelf.cover(11))", "200|\(Shelf.cover(21))"])
        #expect(rig.sent.isEmpty)
    }

    /// Until Music has said what is in the library, any line may be the listener's own.
    @Test func noLineHasANameMadeOfWordsWhileTheLibraryIsNotKnown() throws {
        let library = FakeLibrary()
        library.set(.failure(.noAnswer("Music answered 500 when asked for the library's tracks")))
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersNotAskedAgainFor: 0)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        #expect(try names(client) == [nil])
        #expect(try names(client) == [nil])
        library.set(.success([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11), (103, "A Recording", "Somebody", "At Home", nil)]))
        #expect(try names(client) == [words("Wicks")])
        #expect(library.asked == 3)
        #expect(rig.serverQueue.sync { written }.filter { $0.contains("Apple's store") } == [
            "The numbers of the library's tracks in Apple's store were not to be had: Music answered 500 when asked for the library's tracks.",
            "Music gave the numbers in Apple's store of 1 of the library's 2 tracks, for their covers."
        ])
        // Nor has a helper that has no way to them.
        let without = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]))
        defer { without.stop() }
        let another = try without.client()
        defer { another.close() }
        #expect(try names(another) == [nil])
    }

    @Test func theLibraryIsReadOnceAndAgainForATrackThatCameSince() throws {
        let known = line("Say It Plain", on: "Plain Spoken", .library(database: 61, item: 101))
        let new = line("New Here", "Somebody", on: "Since", .library(database: 61, item: 105))
        let library = FakeLibrary([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)])
        let reader = FakeUpNext()
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersNotAskedAgainFor: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // With nothing lined up there is nothing to ask for.
        #expect(try names(client) == [])
        #expect(library.asked == 0)
        reader.set(.success(UpNext(lines: [known, line("Lamp Light", on: "Wicks")])))
        for _ in 0..<3 { #expect(try names(client) == ["cover-11", words("Wicks")]) }
        #expect(library.asked == 1)
        library.set(.success([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11), (105, "New Here", "Somebody", "Since", 41)]))
        reader.set(.success(UpNext(lines: [known, new])))
        for _ in 0..<3 { #expect(try names(client) == ["cover-11", "cover-41"]) }
        #expect(library.asked == 2)
    }

    /// Music may list a video in no answer about the library's tracks, and the list has it all the same.
    @Test func aLineThatMusicDidNotListIsNoReasonToAskAgain() throws {
        let video = line("New Here", "Somebody", on: "Since", .library(database: 61, item: 105))
        let library = FakeLibrary([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)])
        let reader = FakeUpNext(.success(UpNext(lines: [video])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersNotAskedAgainFor: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        for _ in 0..<3 { #expect(try names(client) == [nil]) }
        #expect(library.asked == 1)
        // Another in its place, by the number or by the title, is one it was not asked for.
        reader.set(.success(UpNext(lines: [video, line("Newer Still", "Somebody", on: "Since", .library(database: 61, item: 106))])))
        for _ in 0..<3 { #expect(try names(client) == [nil, nil]) }
        #expect(library.asked == 2)
        reader.set(.success(UpNext(lines: [line("Another", "Somebody", on: "Since", .library(database: 61, item: 105))])))
        for _ in 0..<3 { #expect(try names(client) == [nil]) }
        #expect(library.asked == 3)
        reader.set(.success(UpNext(lines: [line("Another", "Somebody", on: "Since", .library(database: 61, item: 107))])))
        for _ in 0..<3 { #expect(try names(client) == [nil]) }
        #expect(library.asked == 4)
    }

    /// Neither the list nor a tap waits for a library that takes Music long.
    @Test func theListGoesOutWithoutTheNamesThatAreLateAndTheNextOneHasThem() throws {
        let gate = DispatchSemaphore(value: 0)
        let library = FakeLibrary([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)])
        library.hold(until: gate)
        let reader = FakeUpNext(.success(UpNext(lines: [line("Say It Plain", on: "Plain Spoken", .library(database: 61, item: 101)), line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(
            covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersWaitedFor: 0.05, libraryNumbersNotAskedAgainFor: 0
        )
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        for _ in 0..<3 { #expect(try names(client) == [nil, nil]) }
        #expect(Date().timeIntervalSince(began) < 5)
        // It is one asking, however often the list is asked for meanwhile.
        #expect(library.asked == 1)
        gate.signal()
        let until = Date().addingTimeInterval(5)
        var given = try names(client)
        while given == [nil, nil], Date() < until {
            usleep(2_000)
            given = try names(client)
        }
        #expect(given == ["cover-11", words("Wicks")])
        #expect(library.asked == 1)
    }

    /// The list is asked for each time a handset looks, and the library can be long.
    @Test func musicIsLeftAloneWithThatQuestionForAWhileWhateverItAnswers() throws {
        let refusing = FakeLibrary()
        refusing.set(.failure(.noAnswer("Music answered 500 when asked for the library's tracks")))
        for library in [refusing, FakeLibrary([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)])] {
            let reader = FakeUpNext()
            let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library)
            defer { rig.stop() }
            let client = try rig.client()
            defer { client.close() }
            for new in 105..<108 {
                reader.set(.success(UpNext(lines: [line("New Here", "Somebody", on: "Since", .library(database: 61, item: Int64(new)))])))
                #expect(try names(client) == [nil])
            }
            #expect(library.asked == 1)
        }
        let reader = FakeUpNext(.success(UpNext(lines: [line("New Here", "Somebody", on: "Since", .library(database: 61, item: 105))])))
        // And it is asked again when what it said is old.
        let library = FakeLibrary([(105, "New Here", "Somebody", "Since", 41)])
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersKeptFor: 0, libraryNumbersNotAskedAgainFor: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        for _ in 0..<2 { #expect(try names(client) == ["cover-41"]) }
        #expect(library.asked == 2)
    }

    /// A very large library may be more than Music can give in time, however often it is asked.
    @Test func aMusicThatGivesNoneIsLeftAloneLongerEachTime() throws {
        let library = FakeLibrary()
        library.set(.failure(.noAnswer("Music's Remote service did not answer")))
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersNotAskedAgainFor: 0.02)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // A list every 0.07 seconds, since the helper takes twenty requests a second from a client. With
        // the same pause each time each of them would have the library asked for.
        for _ in 0..<14 {
            #expect(try names(client) == [nil])
            usleep(70_000)
        }
        #expect((2...7).contains(library.asked))
        // One answer ends it: the next line that is new is asked for at once.
        library.set(.success([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)]))
        let until = Date().addingTimeInterval(10)
        while try names(client) == [nil], Date() < until { usleep(70_000) }
        #expect(try names(client) == [words("Wicks")])
        let asked = library.asked
        reader.set(.success(UpNext(lines: [line("New Here", "Somebody", on: "Since", .library(database: 61, item: 105))])))
        usleep(70_000)
        #expect(try names(client) == [nil])
        #expect(library.asked == asked + 1)
    }

    /// Music may be asked before it has read its library.
    @Test func aLibraryWithNothingInItIsAskedForAgain() throws {
        let library = FakeLibrary()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Say It Plain", on: "Plain Spoken")])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: Shelf([]), libraryNumbers: library, libraryNumbersNotAskedAgainFor: 0)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try names(client) == [words("Plain Spoken")])
        // The station's track is one the listener has, as it turns out.
        library.set(.success([(101, "Say It Plain", Self.lanterns, "Plain Spoken", 11)]))
        for _ in 0..<3 { #expect(try names(client) == ["cover-11"]) }
        #expect(library.asked == 2)
    }

    @Test func coversLeaveEightOfAMinutesSearchesAndSayWhenToAskAgain() throws {
        let albums = (1...13).map { Shelf.album(100 + $0, "Volume \($0)", Self.lanterns) }
        // The twelfth is found by no search, so that the second question for it is the thirteenth of all.
        let shelf = Shelf(albums, leavingOut: [112]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: albums.map { line("Lamp Light", on: $0.title) })))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let given = try names(client)
        for name in given.prefix(11) { #expect(try picture(name, client)) }
        for name in [given[11], given[12], "cover-999"] {
            do {
                _ = try picture(name, client)
                Issue.record("The thirteenth question of a minute was let out.")
            } catch let RemoteClient.Failure.refused(code, _, fields) {
                #expect(code == "searchLimited")
                #expect((1...60).contains(fields["retryAfter"] as? Int ?? 0))
            }
        }
        #expect(shelf.asked.count == 12)
        // One whose address is known comes all the same, at any size, and whoever types is answered.
        #expect(try picture(given[0], client, size: 600))
        _ = try client.request(["type": "search", "text": "lanterns", "kind": "artists"])
        #expect(shelf.asked.last == "artists lanterns")
    }

    @Test func aCoverWhoseAddressIsKnownWaitsBehindNoSearch() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns), Shelf.album(15, "Under", Self.lanterns)]), covers = FakeCovers()
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks"), line("Far Down", on: "Under")])))
        let rig = try Rig(covers: covers, upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        rig.music.begin(FakeMusic.Album(title: "Wicks", tracks: ["Lamp Light"], artist: Self.lanterns), at: 60, length: 200)
        let one = try rig.client()
        defer { one.close() }
        let other = try rig.client()
        defer { other.close() }
        let given = try names(one)
        #expect(try picture(given[0], one))
        let state = try #require(try one.request(["type": "state"])["state"] as? [String: Any])
        let playing = (state["track"] as? [String: Any])?["artwork"] as? String

        let gate = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        shelf.hold(until: gate)
        Thread.detachNewThread {
            _ = try? other.request(["type": "artwork", "ref": given[1] ?? "", "size": 200])
            done.signal()
        }
        let until = Date().addingTimeInterval(5)
        while shelf.asked.count < 2, Date() < until { usleep(2_000) }
        #expect(shelf.asked.last == "albums The Tin Lanterns Under")
        // The search service is still to answer that one, and both of these come from the image host.
        #expect(try picture(given[0], one, size: 600))
        #expect(try picture(playing, one, size: 900))
        #expect(done.wait(timeout: .now()) == .timedOut)
        gate.signal()
        #expect(done.wait(timeout: .now() + 5) == .success)
    }

    /// A handset may ask for a cover under the name it had before the helper was started again.
    @Test func aHelperThatWasStartedAgainAsksMusicWhichLineHasThatName() throws {
        let shelf = Shelf([Shelf.album(13, "Wicks", Self.lanterns)])
        let reader = FakeUpNext(.success(UpNext(lines: [line("Lamp Light", on: "Wicks")])))
        let rig = try Rig(covers: FakeCovers(), upNext: reader, search: shelf, libraryNumbers: FakeLibrary())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try picture(words("Wicks"), client))
        #expect(reader.asked == 1)
        #expect(try picture(words("Wicks"), client))
        #expect(reader.asked == 1)
        // A name no line has is no picture, and Apple is not asked for it.
        #expect(code { _ = try picture(words("Under"), client) } == "badRequest")
        #expect(shelf.asked == ["albums The Tin Lanterns Wicks"])
        reader.set(.failure(.musicNotOpen))
        #expect(code { _ = try picture(words("Elsewhere"), client) } == "badRequest")
        // A name in no form of the helper's is a picture's of Music, which has none of that name.
        for name in ["words-", "words-0123", "words-0123456789ABCDEF", "words-0123456789abcdef0"] {
            #expect(code { _ = try picture(name, client) } == "badRequest", "\(name)")
        }
        #expect(shelf.asked.count == 1)
    }
}
