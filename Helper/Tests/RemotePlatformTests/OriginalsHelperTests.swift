// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import Testing
@testable import RemotePlatform

/// Apple's search service as it was on Dec 26, 2026: its searches leave out what Apple marks
/// explicit, and its lists of an artist's songs and albums have it. The songs are made up.
final class LeavingOutCatalog: CatalogSearching, @unchecked Sendable {
    static let lanterns = 71, others = 72, endless = 73

    private static let names = [lanterns: "The Tin Lanterns", others: "Some Others", endless: "Many Songs"]

    static func song(_ number: Int, _ title: String, by artist: Int = lanterns, on album: String, _ edition: Edition? = nil) -> CatalogTrack {
        CatalogTrack(
            trackID: number, albumID: number / 10, title: title, artist: names[artist] ?? "", album: album,
            trackNumber: 1, duration: 200, artistID: artist, edition: edition
        )
    }

    static let plain = song(111, "Say It Plain", on: "Plain Spoken", .explicit), cleanPlain = song(121, "Say It Plain", on: "Plain Spoken", .clean)
    static let othersPlain = song(211, "Say It Plain", by: others, on: "Elsewhere"), light = song(131, "Lamp Light", on: "Wicks")
    static let kettle = song(141, "Kettle Song", on: "Kettle Song - Single", .explicit)
    static let deep = song(151, "Deep Cut", on: "Under", .explicit), cleanDeep = song(161, "Deep Cut", on: "Under", .clean)

    static func album(_ number: Int, _ title: String, by artist: Int = lanterns, _ edition: Edition? = nil) -> CatalogAlbumSummary {
        CatalogAlbumSummary(albumID: number, title: title, artist: names[artist] ?? "", trackCount: 9, artistID: artist, edition: edition)
    }

    private let lock = NSLock()
    private var questions: [String] = []
    private var listsFail = false
    private var gate: DispatchSemaphore?
    private var listsAreSlow = false
    private var leavesLanternsOut = false

    /// Each question as it came, in a few words.
    var asked: [String] {
        get { lock.withLock { questions } }
        set { lock.withLock { questions = newValue } }
    }
    /// True for a service that gives no artist's list.
    var failsLists: Bool {
        get { lock.withLock { listsFail } }
        set { lock.withLock { listsFail = newValue } }
    }
    /// True for searches that give nothing by The Tin Lanterns, as where all of theirs with these words are explicit.
    var hasNothingByTheLanterns: Bool {
        get { lock.withLock { leavesLanternsOut } }
        set { lock.withLock { leavesLanternsOut = newValue } }
    }
    /// True for a service that keeps whoever asks for a list waiting for as long as it is wanted.
    var keepsListsBack: Bool {
        get { lock.withLock { listsAreSlow } }
        set { lock.withLock { listsAreSlow = newValue } }
    }
    /// The next search is not answered until this is signalled.
    func hold(until gate: DispatchSemaphore) { lock.withLock { self.gate = gate } }

    private func note(_ question: String) { lock.withLock { questions.append(question) } }

    private func list<Line>(_ lists: [Int: [Line]], of artists: [Int], limit: Int = 200, while wanted: () -> Bool) throws -> [Int: [Line]] {
        if failsLists { throw SearchService.Failure.noAnswer("the stand-in is set to give no lists") }
        while keepsListsBack {
            guard wanted() else {
                note("given up")
                throw SearchService.Failure.givenUp
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return Dictionary(uniqueKeysWithValues: artists.map { ($0, Array((lists[$0] ?? []).prefix(limit))) })
    }

    func songs(matching text: String, limit: Int) throws -> [CatalogTrack] {
        note("songs \(text)")
        let held = lock.withLock { () -> DispatchSemaphore? in
            defer { gate = nil }
            return gate
        }
        _ = held?.wait(timeout: .now() + 10)
        if hasNothingByTheLanterns { return [Self.othersPlain] }
        if text.contains("plain") { return [Self.othersPlain, Self.cleanPlain] }
        if text.contains("kettle") { return [Self.song(221, "Kettle Song", by: Self.others, on: "Elsewhere"), Self.light] }
        if text.contains("deep") { return [Self.cleanDeep] }
        if text.contains("light") { return [Self.light] }
        if text == "trio" { return [Self.light, Self.othersPlain, Self.song(411, "The First", by: Self.endless, on: "Volumes")] }
        if text == "some others" {
            return [Self.song(251, "Some Others (The Tin Lanterns Cover)", by: Self.endless, on: "Volumes"), Self.song(261, "Some Others", by: Self.others, on: "Elsewhere")]
        }
        if text.contains("murmur") { return [Self.song(231, "Murmur (Made Famous by The Tin Lanterns)", by: Self.others, on: "Karaoke"), Self.song(241, "Murmur", by: Self.others, on: "Elsewhere")] }
        if text.contains("endless") { return [Self.song(411, "The First", by: Self.endless, on: "Volumes")] }
        return []
    }

    func albums(matching text: String, limit: Int) throws -> [CatalogAlbumSummary] {
        note("albums \(text)")
        return (hasNothingByTheLanterns ? [] : [Self.album(12, "Plain Spoken", .clean)]) + [Self.album(21, "Plainly", by: Self.others)]
    }

    /// As Apple's service does, it finds whoever is named in more words than the name, and others with some of the words.
    func artists(matching text: String, limit: Int, while wanted: () -> Bool) throws -> [CatalogArtistSummary] {
        note("artists \(text)")
        let others = CatalogArtistSummary(artistID: Self.others, name: "Some Others")
        return text.lowercased().contains("tin lanterns") ? [others, CatalogArtistSummary(artistID: Self.lanterns, name: "The Tin Lanterns")] : [others]
    }

    func albums(ofArtist artistID: Int) throws -> CatalogArtistAlbums {
        note("one artist's albums")
        return CatalogArtistAlbums(artistID: artistID, name: "The Tin Lanterns", albums: [Self.album(11, "Plain Spoken", .explicit), Self.album(12, "Plain Spoken", .clean), Self.album(13, "Wicks")])
    }

    func album(_ albumID: Int, while wanted: () -> Bool) throws -> CatalogAlbum {
        note("album \(albumID)")
        return CatalogAlbum(albumID: 12, title: "Plain Spoken", artist: "The Tin Lanterns", edition: .clean, tracks: [Self.cleanPlain, Self.song(122, "Murmur", on: "Plain Spoken")])
    }

    func albums(numbered albumIDs: [Int]) throws -> [CatalogAlbumSummary] { note("albums numbered \(albumIDs)"); return [] }

    /// A hundred songs and one, and after them the kettle song, which nobody finds in the first hundred.
    static let theirs: [CatalogTrack] = [plain, light, song(181, "Murmur", on: "Wicks", .explicit), song(191, "Some Others", on: "Wicks", .explicit)] + (0..<96).map { song(3_000 + $0, "Filler \($0)", on: "Filler") } + [song(171, "Far Down", on: "Under", .explicit)]

    func songs(ofArtists artistIDs: [Int], limit: Int, while wanted: () -> Bool) throws -> [Int: [CatalogTrack]] {
        note("\(limit) songs of \(artistIDs)")
        let endless = (0..<300).map { Self.song(4_000 + $0, "Number \($0)", by: Self.endless, on: "Volumes") }
        return try list([Self.lanterns: Self.theirs + [Self.kettle], Self.others: [Self.othersPlain], Self.endless: endless], of: artistIDs, limit: limit, while: wanted)
    }

    func albums(ofArtists artistIDs: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]] {
        note("albums of \(artistIDs)")
        return try list([Self.lanterns: [Self.album(13, "Wicks"), Self.album(15, "Under", .explicit), Self.album(16, "Under", .clean), Self.album(11, "Plain Spoken", .explicit)]], of: artistIDs, while: wanted)
    }

    func songs(ofAlbums albumIDs: [Int], while wanted: () -> Bool) throws -> [CatalogTrack] {
        note("songs of albums \(albumIDs)")
        return [Self.song(152, "Its Neighbour", on: "Under", .explicit), Self.deep]
    }
}

@Suite struct OriginalsHelperTests {
    private static let noList = "A search was answered without the originals that Apple's search leaves out: Apple's search service did not give an artist's list in time."

    private func ask(_ client: RemoteClient, _ text: String, _ kind: String = "songs", limit: Int = 50) throws -> (tracks: [Int], editions: [String?], originals: Bool?, again: Int?) {
        let reply = try client.request(["type": "search", "text": text, "kind": kind, "limit": limit])
        let results = try #require(reply["results"] as? [[String: Any]])
        let numbers = results.compactMap { line in (line["item"] as? [String: Any]).flatMap { $0["trackId"] ?? $0["albumId"] } as? Int }
        return (numbers, results.map { $0["edition"] as? String }, reply["originals"] as? Bool, reply["retryAfter"] as? Int)
    }

    /// A helper, its log and its client, against the stand-in for Apple's service.
    private func with(
        originalsWithin: Double? = nil, originalsUntil: Double? = nil, _ body: (LeavingOutCatalog, RemoteClient, () -> [String]) throws -> Void
    ) throws {
        let catalog = LeavingOutCatalog()
        let rig = try Rig(search: catalog, originalsWithin: originalsWithin, originalsUntil: originalsUntil)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { line in written.append(line) } }
        let client = try rig.client()
        defer { client.close() }
        try body(catalog, client) { rig.serverQueue.sync { written } }
    }

    @Test func aSearchAsksForTheOriginalsOnceAndPutsThemIn() throws {
        try with { catalog, client, _ in
            let found = try ask(client, "tin lanterns plain")
            #expect(found.tracks == [111, 211, 121])
            #expect(found.editions == ["explicit", nil, "clean"])
            #expect(found.originals == true)
            #expect(found.again == nil)
            #expect(catalog.asked == ["songs tin lanterns plain", "100 songs of [71]"])
            // The same is answered as it was, and whoever types on for the same artist has the list already.
            #expect(try ask(client, "Tin Lanterns plain").tracks == [111, 211, 121])
            #expect(catalog.asked.count == 2)
            #expect(try ask(client, "tin lanterns light").tracks == [131])
            #expect(catalog.asked.last == "songs tin lanterns light")
        }
    }

    @Test func anArtistWithNothingInTheAnswerIsAskedForByTheText() throws {
        try with { catalog, client, _ in
            catalog.hasNothingByTheLanterns = true
            let found = try ask(client, "plain tin lanterns")
            #expect(found.tracks == [111, 211])
            #expect(found.originals == true)
            #expect(catalog.asked == ["songs plain tin lanterns", "artists plain tin lanterns", "100 songs of [71]"])
            // Whoever types on is asked for by the name that is known by now.
            #expect(try ask(client, "say plain tin lanterns").tracks == [111, 211])
            #expect(catalog.asked.last == "songs say plain tin lanterns")
            // So it is with albums.
            let albums = try ask(client, "tin lanterns plain spoken", "albums")
            #expect(albums.tracks == [11, 21])
            #expect(catalog.asked.suffix(2) == ["albums tin lanterns plain spoken", "albums of [71]"])
        }
    }

    @Test func theArtistWhomTheCoversCreditIsAskedForByName() throws {
        try with { catalog, client, _ in
            // The text is a song's title, and nobody of the original's is in the answer.
            let found = try ask(client, "murmur")
            #expect(found.tracks == [181, 231, 241])
            #expect(catalog.asked == ["songs murmur", "artists The Tin Lanterns", "100 songs of [71]"])
            // The name is known from then on.
            #expect(try ask(client, "murmur", limit: 40).tracks == [181, 231, 241])
            #expect(catalog.asked.count == 4)
            #expect(try ask(client, "murmur karaoke").tracks == [231, 241])
            #expect(catalog.asked.suffix(2) == ["songs murmur karaoke", "artists murmur karaoke"])
        }
        try with { catalog, client, _ in
            // Named in the text and credited by the covers: that is one question.
            let found = try ask(client, "tin lanterns murmur")
            #expect(found.tracks == [181, 231, 241])
            #expect(catalog.asked == ["songs tin lanterns murmur", "artists The Tin Lanterns", "100 songs of [71]"])
        }
    }

    @Test func whereTheTextIsATitleNobodyIsAskedFor() throws {
        try with { catalog, client, _ in
            _ = try ask(client, "Say it plain")
            #expect(catalog.asked == ["songs Say it plain", "100 songs of [71, 72]"])
        }
    }

    @Test func withNobodyNamedTheListsOfSeveralAreAskedForInOneQuestion() throws {
        try with { catalog, client, _ in
            let found = try ask(client, "plain")
            #expect(found.tracks == [211, 111, 121])
            #expect(catalog.asked == ["songs plain", "artists plain", "100 songs of [71, 72]"])
            #expect(try ask(client, "plain say").originals == true)
            #expect(catalog.asked.suffix(2) == ["songs plain say", "artists plain say"])
        }
        // Of each of three it is fifty songs, and those are too few where the artist is named.
        try with { catalog, client, _ in
            _ = try ask(client, "trio")
            #expect(catalog.asked == ["songs trio", "artists trio", "50 songs of [71, 72, 73]"])
            _ = try ask(client, "tin lanterns plain")
            #expect(catalog.asked.suffix(2) == ["songs tin lanterns plain", "100 songs of [71]"])
        }
    }

    @Test func aSongCalledAsABandIsNotTakenForTheBand() throws {
        try with { catalog, client, _ in
            // The first line is by somebody else, and the covers credit the one who is meant.
            let found = try ask(client, "some others")
            #expect(found.tracks == [191, 251, 261])
            #expect(catalog.asked == ["songs some others", "artists The Tin Lanterns", "100 songs of [71]"])
        }
    }

    @Test func aSongFarDownInItsArtistsListIsFoundByAskingForMore() throws {
        try with { catalog, client, _ in
            // Nothing that was found has what was typed, so the artist's list is asked for as far as it goes.
            let found = try ask(client, "tin lanterns kettle song")
            #expect(found.tracks == [141, 221, 131])
            #expect(catalog.asked == ["songs tin lanterns kettle song", "100 songs of [71]", "200 songs of [71]"])
            // It is not asked for again, not even for a song it does not have.
            let without = try ask(client, "tin lanterns kettle nothing")
            #expect(without.originals == true)
            #expect(catalog.asked.count == 4)
        }
    }

    @Test func twoHundredSongsAreAllThatIsEverAskedForOfAnArtist() throws {
        try with { catalog, client, _ in
            _ = try ask(client, "many songs endless nothing")
            #expect(catalog.asked == ["songs many songs endless nothing", "100 songs of [73]", "200 songs of [73]"])
            // There are more than the two hundred, and the service gives no more.
            _ = try ask(client, "many songs endless something")
            #expect(catalog.asked.count == 4)
        }
    }

    @Test func aCleanEditionWhoseOriginalNoListHasIsLookedForByItsAlbum() throws {
        try with { catalog, client, _ in
            let found = try ask(client, "deep cut")
            #expect(found.tracks == [151, 161])
            #expect(catalog.asked == ["songs deep cut", "100 songs of [71]", "albums of [71]", "songs of albums [15]"])
        }
    }

    @Test func albumsHaveTheirOriginalsToo() throws {
        try with { catalog, client, _ in
            let found = try ask(client, "plain spoken", "albums")
            #expect(found.tracks == [11, 21, 12])
            #expect(found.editions == ["explicit", nil, "clean"])
            #expect(found.originals == true)
            #expect(catalog.asked == ["albums plain spoken", "albums of [71, 72]"])
        }
    }

    @Test func aSearchHasItsAnswerWithoutTheOriginalsWhenTheirListDoesNotCome() throws {
        try with { catalog, client, written in
            catalog.failsLists = true
            let found = try ask(client, "tin lanterns plain")
            #expect(found.tracks == [211, 121])
            #expect(found.originals == nil)
            // It may be sent again soon, and says so.
            #expect(found.again == 3)
            #expect(try ask(client, "tin lanterns light").originals == nil)
            // Said once, and with none of the words that were searched for.
            let lines = written().filter { $0.contains("originals") }
            #expect(lines == [Self.noList])
            // They are looked for the next time the same is searched for, and the search itself is kept.
            catalog.failsLists = false
            catalog.asked = []
            let again = try ask(client, "tin lanterns plain")
            #expect(again.tracks == [111, 211, 121])
            #expect(again.originals == true)
            #expect(again.again == nil)
            #expect(catalog.asked == ["100 songs of [71]"])
        }
    }

    @Test func theOriginalsLeaveEightSearchesOfAMinuteToWhoeverTypes() throws {
        // The twelfth question of a minute may be for a list, and the thirteenth may not.
        try with { catalog, client, _ in
            for number in 1...10 { _ = try ask(client, "nobody \(number)", "artists") }
            #expect(try ask(client, "tin lanterns plain").originals == true)
            #expect(catalog.asked.count == 12)
        }
        // So too for what is asked further on for a song that is far down: the answer has what there is by then.
        try with { catalog, client, _ in
            for number in 1...9 { _ = try ask(client, "nobody \(number)", "artists") }
            let found = try ask(client, "deep cut")
            #expect(found.tracks == [161])
            #expect(found.originals == nil)
            #expect(catalog.asked.suffix(3) == ["songs deep cut", "100 songs of [71]", "albums of [71]"])
        }
        try with { catalog, client, written in
            for number in 1...11 { _ = try ask(client, "nobody \(number)", "artists") }
            let found = try ask(client, "tin lanterns plain")
            #expect(found.tracks == [211, 121])
            #expect(found.originals == nil)
            // All twelve went out a moment ago, so it is most of a minute until two more may.
            #expect((40...60).contains(found.again ?? 0))
            #expect(catalog.asked.count == 12)
            #expect(written().filter { $0.contains("originals") } == ["A search was answered without the originals that Apple's search leaves out: too many searches were made a moment ago."])
            // Eight more typed searches go out in that minute, and then no more.
            for number in 13...20 { _ = try ask(client, "nothing \(number)") }
            #expect(code { _ = try ask(client, "nothing 21") } == "searchLimited")
        }
    }

    /// One question is free a minute after the first of twelve went out. The lists take two, so what is said is
    /// the time until the second one is as old.
    @Test func whenToAskAgainIsWhenTwoQuestionsMayGoOut() throws {
        try with { catalog, client, _ in
            _ = try ask(client, "nobody 1", "artists")
            Thread.sleep(forTimeInterval: 1.1)
            let second = Date()
            for number in 2...11 { _ = try ask(client, "nobody \(number)", "artists") }
            let found = try ask(client, "tin lanterns plain")
            #expect(found.originals == nil)
            #expect(Double(found.again ?? 0) >= 60 - Date().timeIntervalSince(second))
            #expect(catalog.asked.count == 12)
        }
    }

    @Test func aNewerSearchDoesNotWaitForTheOriginalsOfAnOlderOne() throws {
        try with { catalog, client, _ in
            let gate = DispatchSemaphore(value: 0)
            catalog.hold(until: gate)
            client.send(Messages.text(["type": "search", "id": 901, "text": "tin lanterns pl plain", "limit": 50]))
            client.send(Messages.text(["type": "search", "id": 902, "text": "tin lanterns plain", "limit": 50]))
            // The helper has read both once it answers what came after them.
            _ = try client.request(["type": "state"])
            gate.signal()
            var replies: [Int: [String: Any]] = [:]
            while replies.count < 2, let event = client.nextEvent(timeout: 10) {
                if let id = event["id"] as? Int, id > 900 { replies[id] = event }
            }
            #expect(replies[901]?["ok"] as? Bool == true)
            #expect(replies[901]?["originals"] == nil)
            #expect(replies[902]?["originals"] as? Bool == true)
            #expect(catalog.asked == ["songs tin lanterns pl plain", "songs tin lanterns plain", "100 songs of [71]"])
        }
    }

    @Test func aNewerSearchEndsWhatIsBeingAskedForAnOlderOne() throws {
        try with { catalog, client, written in
            catalog.keepsListsBack = true
            client.send(Messages.text(["type": "search", "id": 901, "text": "tin lanterns pl plain", "limit": 50]))
            while !catalog.asked.contains("100 songs of [71]") { Thread.sleep(forTimeInterval: 0.002) }
            client.send(Messages.text(["type": "search", "id": 902, "text": "plain", "limit": 50]))
            while !catalog.asked.contains("given up") { Thread.sleep(forTimeInterval: 0.002) }
            catalog.keepsListsBack = false
            var replies: [Int: [String: Any]] = [:]
            while replies.count < 2, let event = client.nextEvent(timeout: 10) {
                if let id = event["id"] as? Int, id > 900 { replies[id] = event }
            }
            #expect(replies[901]?["ok"] as? Bool == true)
            #expect(replies[901]?["originals"] == nil)
            #expect(replies[901]?["retryAfter"] == nil)
            #expect(replies[902]?["originals"] as? Bool == true)
            #expect(catalog.asked == ["songs tin lanterns pl plain", "100 songs of [71]", "given up", "songs plain", "artists plain", "100 songs of [71, 72]"])
            // That is nothing for the log: nobody waits for the older one's answer.
            #expect(written().filter { $0.contains("originals") }.isEmpty)
        }
    }

    /// Whoever taps has found what they wanted. What is tapped has its turn at once, whichever handset it was tapped on, and
    /// the search is answered with what it has.
    @Test(arguments: ["album", "artist", "play", "playNext"], [true, false])
    func whatSomebodyTapsWaitsForNoOriginals(_ tap: String, onTheSameHandset: Bool) throws {
        let catalog = LeavingOutCatalog()
        let rig = try Rig(search: catalog)
        defer { rig.stop() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { line in written.append(line) } }
        let client = try rig.client(), other = try rig.client()
        defer {
            client.close()
            other.close()
        }
        catalog.keepsListsBack = true
        client.send(Messages.text(["type": "search", "id": 901, "text": "tin lanterns plain", "limit": 50]))
        while !catalog.asked.contains("100 songs of [71]") { Thread.sleep(forTimeInterval: 0.002) }
        let tapped = Date()
        (onTheSameHandset ? client : other).send(Messages.text(["type": tap, "id": 902].merging(
            tap == "album" ? ["album": ["source": "catalog", "albumId": 12]]
                : tap == "artist" ? ["artist": ["source": "catalogArtist", "artistId": 71]]
                : ["item": ["source": "catalog", "albumId": 12, "trackId": 121]]
        ) { $1 }))
        let its = tap == "artist" ? "one artist's albums" : "album 12"
        while !catalog.asked.contains(its), Date().timeIntervalSince(tapped) < 10 { Thread.sleep(forTimeInterval: 0.002) }
        // The list alone would have been waited for as long as six seconds.
        #expect(Date().timeIntervalSince(tapped) < 3)
        #expect(catalog.asked == ["songs tin lanterns plain", "100 songs of [71]", "given up", its])
        var answer: [String: Any]?
        while answer == nil, let event = client.nextEvent(timeout: 10) {
            if event["id"] as? Int == 901 { answer = event }
        }
        #expect((answer?["results"] as? [[String: Any]])?.count == 2)
        #expect(answer?["originals"] == nil)
        #expect(answer?["retryAfter"] as? Int == 3)
        let lines = rig.serverQueue.sync { written.filter { $0.contains("originals") } }
        #expect(lines.isEmpty)
        // Sent again, the search has them, and only their list is asked for once more.
        catalog.keepsListsBack = false
        #expect(try ask(client, "tin lanterns plain").tracks == [111, 211, 121])
        #expect(catalog.asked.suffix(1) == ["100 songs of [71]"])
        let searches = catalog.asked.filter { $0.hasPrefix("songs ") }
        #expect(searches.count == 1)
    }

    @Test func whoIsNamedIsAskedOnceForTheSameText() throws {
        try with { catalog, client, _ in
            catalog.failsLists = true
            let first = try ask(client, "plain")
            #expect(first.originals == nil)
            catalog.failsLists = false
            let second = try ask(client, "Plain")
            #expect(second.originals == true)
            #expect(catalog.asked == ["songs plain", "artists plain", "100 songs of [71, 72]", "100 songs of [71, 72]"])
        }
    }

    @Test(arguments: [(within: 0.1, until: 10.0), (within: 10.0, until: 0.1)])
    func aSearchIsAnsweredInTimeWhenAnArtistsListIsSlow(_ limits: (within: Double, until: Double)) throws {
        try with(originalsWithin: limits.within, originalsUntil: limits.until) { catalog, client, written in
            catalog.keepsListsBack = true
            let began = Date()
            let found = try ask(client, "tin lanterns plain")
            #expect(Date().timeIntervalSince(began) < 5)
            #expect(found.tracks == [211, 121])
            #expect(found.originals == nil)
            #expect(found.again == 3)
            #expect(catalog.asked == ["songs tin lanterns plain", "100 songs of [71]", "given up"])
            #expect(written().filter { $0.contains("originals") } == [Self.noList])
        }
    }

    @Test func aSearchThatWasSlowItselfAsksForNoList() throws {
        try with(originalsUntil: 0) { catalog, client, _ in
            let found = try ask(client, "tin lanterns plain")
            #expect(found.tracks == [211, 121])
            #expect(found.originals == nil)
            #expect(catalog.asked == ["songs tin lanterns plain"])
        }
    }

    @Test func anAlbumAndAnArtistsAlbumsSayWhichEditionTheyAre() throws {
        try with { _, client, _ in
            let album = try #require(try client.request(["type": "album", "album": ["source": "catalog", "albumId": 12]])["album"] as? [String: Any])
            #expect(album["edition"] as? String == "clean")
            #expect((album["tracks"] as? [[String: Any]])?.map { $0["edition"] as? String } == ["clean", nil])
            let artist = try #require(try client.request(["type": "artist", "artist": ["source": "catalogArtist", "artistId": 71]])["artist"] as? [String: Any])
            #expect((artist["albums"] as? [[String: Any]])?.map { $0["edition"] as? String } == ["explicit", "clean", nil])
        }
    }

    @Test func aSearchForArtistsAndOneOfTheLibraryLookForNone() throws {
        try with { catalog, client, _ in
            let artists = try ask(client, "tin lanterns", "artists")
            #expect(artists.originals == nil)
            #expect(artists.again == nil)
            #expect(catalog.asked == ["artists tin lanterns"])
            let library = try client.request(["type": "search", "scope": "library", "text": "blue"])
            #expect(library["originals"] == nil)
        }
    }
}
