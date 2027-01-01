// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Music that a remote starts on a Mac that has slept, as the helper has it heard.
@Suite struct AfterASleepHelperTests {
    /// macOS, as far as the helper asks it and tells it here.
    private final class Mac: @unchecked Sendable {
        private let lock = NSLock()
        private var wokeAt = 1_000.0
        private var told: [[String]] = []
        private var lines: [String] = []
        var takesIt = true
        /// What Music had been sent when macOS was told.
        var sent: () -> [String] = { [] }

        var lastWake: Double { lock.withLock { wokeAt } }
        func sleepsAndWakes() { lock.withLock { wokeAt += 60 } }
        func aUserIsActive() -> Bool { let sent = sent(); return lock.withLock { told.append(sent); return takesIt } }
        func log(_ line: String) { lock.withLock { lines.append(line) } }
        var timesTold: Int { lock.withLock { told.count } }
        var sentBefore: [[String]] { lock.withLock { told } }
        var logged: [String] { lock.withLock { lines.filter { $0.contains("slept") } } }
    }

    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green", "All Blues"])

    private static func rig(_ mac: Mac) throws -> Rig {
        let rig = try Rig(lastWake: { mac.lastWake }, saySomebodyIsThere: { mac.aUserIsActive() })
        let music = rig.music
        mac.sent = { music.sent }
        rig.serverQueue.sync { rig.server.log = { mac.log($0) } }
        rig.musicQueue.sync { rig.music.begin(album, track: 1, at: 86.5, length: 589, state: .paused) }
        return rig
    }

    @Test(arguments: ["play", "playpause", "next", "back", "previous"])
    func aRemoteThatStartsMusicAfterASleepHasMacOSToldFirst(_ action: String) throws {
        let mac = Mac()
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        mac.sleepsAndWakes()
        #expect(try client.request(["type": "transport", "action": action])["ok"] as? Bool == true)
        #expect(mac.sentBefore == [[]], "Once, and before Music is sent anything.")
        rig.serverQueue.sync {}
        #expect(mac.logged == ["The Mac has slept since music was last heard. A remote starts music, so macOS was told that a user is active."])
    }

    @Test func aChoiceOfWhatToPlayDoesSoToo() throws {
        let mac = Mac()
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        mac.sleepsAndWakes()
        let item: [String: Any] = ["source": "library", "libraryId": "D1713CFD2CF13A31"]
        #expect(try client.request(["type": "play", "item": item])["ok"] as? Bool == true)
        let end = Date().addingTimeInterval(10)
        while mac.timesTold == 0, Date() < end { Thread.sleep(forTimeInterval: 0.02) }
        #expect(mac.sentBefore == [[]])
    }

    /// Music's window brings no track up while the Mac's screen is asleep, whether or not the Mac has slept.
    @Test func aTrackPutNextHasTheScreenTurnedOnFirst() throws {
        let mac = Mac()
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let item: [String: Any] = ["source": "library", "libraryId": "D1713CFD2CF13A31"]
        #expect(try client.request(["type": "playNext", "item": item])["ok"] as? Bool == true)
        #expect(mac.sentBefore == [[]], "Once, and before Music is sent anything.")
        #expect(!rig.sent.isEmpty)
        #expect(try client.request(["type": "playNext", "item": item])["ok"] as? Bool == true)
        #expect(mac.timesTold == 2, "The screen may have gone off again.")
        rig.serverQueue.sync {}
        #expect(mac.logged.isEmpty)
    }

    /// The track is tried all the same: the screen may be on.
    @Test func aTrackIsPutNextAlsoWhereMacOSDoesNotTakeTheWord() throws {
        let mac = Mac()
        mac.takesIt = false
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try client.request(["type": "playNext", "item": ["source": "library", "libraryId": "D1713CFD2CF13A31"]])["ok"] as? Bool == true)
        #expect(mac.timesTold == 1)
        #expect(!rig.sent.isEmpty)
    }

    /// The word turns the Mac's screen on, so it is kept for when it is needed.
    @Test func nothingElseTellsIt() throws {
        let mac = Mac()
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try client.request(["type": "transport", "action": "play"])["ok"] as? Bool == true)
        #expect(mac.timesTold == 0, "The Mac has not slept.")
        mac.sleepsAndWakes()
        #expect(try client.request(["type": "transport", "action": "pause"])["ok"] as? Bool == true)
        #expect(try client.request(["type": "transport", "action": "seek", "position": 20])["ok"] as? Bool == true)
        #expect(try client.request(["type": "state"])["ok"] as? Bool == true)
        #expect(mac.timesTold == 0, "Nothing starts music by these, nor by a remote that is open.")
    }

    @Test func onceMusicIsHeardItIsNotToldAgain() throws {
        let mac = Mac()
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        func ask(_ action: String) throws { #expect(try client.request(["type": "transport", "action": action])["ok"] as? Bool == true) }
        mac.sleepsAndWakes()
        try ask("play")
        // This Music says "playing" and stays where it is, as it does while macOS starts no sound.
        Thread.sleep(forTimeInterval: 2.5)
        try ask("play")
        #expect(mac.timesTold == 2, "It was not heard yet.")
        // Now it is, by the helper's own looks, which come every second while Music plays.
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 86.5, length: 589) }
        Thread.sleep(forTimeInterval: 3.5)
        try ask("pause")
        try ask("play")
        #expect(mac.timesTold == 2)
        mac.sleepsAndWakes()
        try ask("next")
        #expect(mac.timesTold == 3)
    }

    /// Music is sent the command all the same.
    @Test func aRefusalByMacOSIsInTheLog() throws {
        let mac = Mac()
        mac.takesIt = false
        let rig = try Self.rig(mac)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        mac.sleepsAndWakes()
        #expect(try client.request(["type": "transport", "action": "play"])["ok"] as? Bool == true)
        rig.serverQueue.sync {}
        #expect(mac.logged == ["The Mac has slept since music was last heard, and macOS did not take the word that a user is active. The music may be silent."])
        #expect(rig.sent.contains("play"))
    }

    @Test func macOSSaysWhenTheMacLastWoke() {
        let wake = MacAwake.lastWake()
        #expect(wake >= 0 && wake <= Date().timeIntervalSince1970)
        #expect(MacAwake.lastWake() == wake)
    }
}
