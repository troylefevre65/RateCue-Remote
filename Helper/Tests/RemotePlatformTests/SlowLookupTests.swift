// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// What comes of a tap on a track of the catalog while Apple's search service takes its time to say what
/// album the track is on. That time counts: a tap is acted on within `commandWithin` of reaching the
/// helper, or not at all.
@Suite struct SlowLookupTests {
    private static let track: [String: Any] = ["source": "catalog", "albumId": 193085545, "trackId": 3]
    /// Longer than any test waits. A lookup held for so long ends only when it is given up.
    private static let forEver = 60.0

    /// A helper whose Music has an album on that no test asks for.
    private func rig(commandWithin: Double) throws -> Rig {
        let rig = try Rig(commandWithin: commandWithin)
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"])) }
        return rig
    }

    @Test func aChoiceThatIsLookedUpForTooLongIsNotPlayed() throws {
        let rig = try rig(commandWithin: 0.5)
        defer { rig.stop() }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        rig.catalog.holdsTheNextAlbumFor = Self.forEver
        let events = try HelperTests().play(Self.track, on: client)
        // The remote is told when the time a tap has is over. The service had not answered by then.
        #expect(events.map { $0["stage"] as? String } == ["failed"])
        #expect(events.last?["reason"] as? String == "searchUnavailable")
        #expect(events.last?["message"] as? String == "Apple's search service did not answer in time. Nothing was sent to Music.")
        // The lookup is over, so nothing can come of it later either.
        #expect(rig.catalog.albumsGivenUp == 1)
        #expect(rig.sent == [])
        #expect(rig.serverQueue.sync { log }.contains("Apple's search service took longer than 0.5 seconds. Not sent: a choice."))

        // The same tap, once the service answers.
        #expect(try HelperTests().play(Self.track, on: client).last?["stage"] as? String == "playing")
    }

    @Test func aTrackThatIsLookedUpForTooLongIsNotPutNext() throws {
        let rig = try rig(commandWithin: 0.5)
        defer { rig.stop() }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        rig.catalog.holdsTheNextAlbumFor = Self.forEver
        #expect(code { try client.request(["type": "playNext", "item": Self.track]) } == "searchUnavailable")
        #expect(rig.catalog.albumsGivenUp == 1)
        #expect(rig.sent == [])
        #expect(rig.serverQueue.sync { log }.contains("Apple's search service took longer than 0.5 seconds. Not sent: play next."))

        // An album the service does not have is still answered as that.
        let words = HelperTests().words { try client.request(["type": "playNext", "item": ["source": "catalog", "albumId": 5, "trackId": 6]]) }
        #expect(words == "Apple's search service did not answer.")
        #expect(code { try client.request(["type": "playNext", "item": Self.track]) } == nil)
        #expect(rig.sent == ["play next music://music.apple.com/us/album/193085545?i=3"])
    }

    /// Has the search service take a second over an album that somebody opens. What comes meanwhile waits.
    private func openAnAlbumThatTakesASecond(_ rig: Rig, _ client: RemoteClient) {
        rig.catalog.holdsTheNextAlbumFor = 1
        client.send(#"{"type": "album", "id": 900, "album": {"source": "catalog", "albumId": 5}}"#)
        waitForAQuestion(to: rig.catalog)
    }

    private func waitForAQuestion(to catalog: FakeCatalog) {
        let until = Clocks.continuous() + 10
        while catalog.questions == 0, Clocks.continuous() < until { Thread.sleep(forTimeInterval: 0.01) }
        #expect(catalog.questions == 1)
    }

    /// Hears what comes of a choice until `isOver`, and for ten seconds at most: Music's own state comes every
    /// second and would keep a wait for something else going for ever.
    private func listen(to client: RemoteClient, until isOver: () -> Bool, _ keep: ([String: Any]) -> Void) {
        let until = Clocks.continuous() + 10
        while !isOver(), Clocks.continuous() < until, let event = client.nextEvent(timeout: 1.5) { keep(event) }
    }

    /// Apple's search service answers only so many questions a minute, so none is put to it for nothing.
    @Test func aTapWhoseTimeIsOverBeforeItsLookupAsksAppleNothing() throws {
        let rig = try rig(commandWithin: 0.5)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        openAnAlbumThatTakesASecond(rig, client)
        #expect(code { try client.request(["type": "playNext", "item": Self.track]) } == "searchUnavailable")
        #expect(rig.catalog.questions == 1)
        #expect(rig.sent == [])
    }

    @Test func aChoiceThatIsReplacedBeforeItsLookupAsksAppleNothing() throws {
        let rig = try rig(commandWithin: Self.forEver)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        openAnAlbumThatTakesASecond(rig, client)
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": ["source": "catalog", "albumId": 6]], onEvent: keep)
        try client.request(["type": "play", "item": Self.track], onEvent: keep)
        listen(to: client, until: { events.last?["stage"] as? String == "playing" }, keep)
        #expect(events.first?["reason"] as? String == "replaced")
        #expect(events.last?["stage"] as? String == "playing")
        // The album that was opened, and the track that was chosen last.
        #expect(rig.catalog.questions == 2)
    }

    /// Each wait is shorter than the time a tap has, and the two together are not.
    @Test(arguments: ["play", "playNext"]) func theLookupAndMusicsTurnCountTogether(request: String) throws {
        let rig = try rig(commandWithin: 2)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        Thread.sleep(forTimeInterval: 0.3)
        // Music is busy from before the tap until half a second after its time is over.
        let free = DispatchSemaphore(value: 0)
        rig.musicQueue.async { free.wait() }
        Thread.detachNewThread {
            Thread.sleep(forTimeInterval: 2.5)
            free.signal()
        }
        rig.catalog.holdsTheNextAlbumFor = 1
        if request == "play" {
            let events = try HelperTests().play(Self.track, on: client)
            #expect(events.map { $0["reason"] as? String } == ["musicTimeout"])
        } else {
            let words = HelperTests().words { try client.request(["type": "playNext", "item": Self.track]) }
            #expect(words == "Music was busy, and the command waited too long to be sent.")
        }
        #expect(rig.sent == [])
    }

    @Test func aNewerChoiceDoesNotWaitForTheLookupOfTheOneBefore() throws {
        let rig = try rig(commandWithin: Self.forEver)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        rig.catalog.holdsTheNextAlbumFor = Self.forEver
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": ["source": "catalog", "albumId": 193085545]], onEvent: keep)
        // Its lookup is under way when another track is chosen.
        waitForAQuestion(to: rig.catalog)
        try client.request(["type": "play", "item": Self.track], onEvent: keep)
        listen(to: client, until: { events.last?["stage"] as? String == "playing" }, keep)
        #expect(rig.catalog.albumsGivenUp == 1)
        #expect(events.first?["stage"] as? String == "failed")
        #expect(events.first?["reason"] as? String == "replaced")
        #expect(events.last?["stage"] as? String == "playing")
        #expect(events.last?["request"] as? Int != events.first?["request"] as? Int)
        #expect(rig.sent == ["open music://music.apple.com/us/album/193085545?i=3", "stop", "play", "next", "next"])
    }

    /// Whoever pauses while a choice is looked up wants no music, and what was chosen is not played.
    @Test func aPauseEndsTheLookupOfAChoice() throws {
        let rig = try rig(commandWithin: Self.forEver)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        rig.catalog.holdsTheNextAlbumFor = Self.forEver
        var events: [[String: Any]] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { events.append($0) } }
        try client.request(["type": "play", "item": Self.track], onEvent: keep)
        waitForAQuestion(to: rig.catalog)
        try client.request(["type": "transport", "action": "pause"], onEvent: keep)
        listen(to: client, until: { !events.isEmpty }, keep)
        #expect(events.map { $0["reason"] as? String } == ["replaced"])
        #expect(rig.catalog.albumsGivenUp == 1)
        #expect(rig.sent == ["pause"])
    }
}
