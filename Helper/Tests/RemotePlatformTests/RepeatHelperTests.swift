// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Music's repeat, over a connection: what the state says of it, the request that sets it, and a
/// choice that ends a repeat of one track.
@Suite struct RepeatHelperTests {
    private func music(_ state: [String: Any]) -> [String: Any] {
        state["music"] as? [String: Any] ?? [:]
    }

    /// Waits until Music has been sent a line that begins so, five seconds at most.
    private func sent(_ rig: Rig, _ prefix: String) -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if rig.sent.contains(where: { $0.hasPrefix(prefix) }) { return true }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    @Test func theStateSaysHowMusicsRepeatStandsAndTheRequestSetsIt() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.repeats = .one }
        let client = rig.connection()
        defer { client.close() }
        let hello = try client.hello(token: Rig.token)
        #expect(music(try #require(hello["state"] as? [String: Any]))["repeat"] as? String == "one")

        try client.request(["type": "repeat", "mode": "off"])
        #expect(rig.sent == ["repeat off"])
        #expect(rig.musicQueue.sync { rig.music.repeats } == .off)
        try client.request(["type": "repeat", "mode": "all"])
        #expect(rig.musicQueue.sync { rig.music.repeats } == .all)
        #expect(code { try client.request(["type": "repeat", "mode": "sometimes"]) } == "badRequest")
        #expect(code { try client.request(["type": "repeat"]) } == "badRequest")
        #expect(rig.sent == ["repeat off", "repeat all"])
    }

    @Test func aPlaylistShuffledFromAHandsetEndsARepeatOfOneTrack() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.repeats = .one }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "playShuffled", "item": ["source": "playlist", "playlistId": "00000000000000AB"]])
        #expect(sent(rig, "play playlist 00000000000000AB"))
        let lines = rig.sent
        let ended = try #require(lines.firstIndex(of: "repeat off"))
        let stopped = try #require(lines.firstIndex(of: "stop"))
        #expect(ended < stopped)
        #expect(lines.contains("shuffle on"))
        #expect(rig.musicQueue.sync { rig.music.repeats } == .off)
    }

    @Test func aHelperSetToLeaveMusicsRepeatAloneLeavesItAtOne() throws {
        let rig = try Rig(playEndsRepeatOfOne: false)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.repeats = .one }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "play", "item": ["source": "playlist", "playlistId": "00000000000000AB"]])
        #expect(sent(rig, "play playlist 00000000000000AB"))
        #expect(!rig.sent.contains { $0.hasPrefix("repeat") })
        #expect(rig.musicQueue.sync { rig.music.repeats } == .one)
    }

    @Test func theAccessToMusicsWindowIsToldToThisMacAndNotToAHandset() throws {
        var list = HandsetList()
        let token = String(repeating: "ab", count: 32)
        let added = list.add(name: "Phone", token: token, at: Date())
        _ = try #require(added)
        let rig = try Rig(handsets: list)
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        #expect(try mac.request(["type": "windowAccess"])["allowed"] as? Bool == true)
        rig.musicQueue.sync { rig.music.windowAllowed = false }
        #expect(try mac.request(["type": "windowAccess"])["allowed"] as? Bool == false)
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: token)
        #expect(code { try phone.request(["type": "windowAccess"]) } == "unauthorized")
        // Asking about the window sends Music nothing.
        #expect(rig.sent.isEmpty)
    }
}
