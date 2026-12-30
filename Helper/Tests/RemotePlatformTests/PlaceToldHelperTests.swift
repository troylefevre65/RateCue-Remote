// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Where a remote has the track once Music was moved along by little, with a made-up Music.
@Suite struct PlaceToldHelperTests {
    /// Where a remote that was told this state has the track by now.
    private func place(_ state: [String: Any]) throws -> Double {
        let track = try #require(state["track"] as? [String: Any])
        let stamps = ISO8601DateFormatter()
        stamps.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let stamp = try #require(track["positionAt"] as? String)
        let read = try #require(stamps.date(from: stamp))
        let position = try #require(track["position"] as? Double)
        return position + Date().timeIntervalSince(read)
    }

    /// The next state that the client is told by itself.
    private func next(_ client: RemoteClient, within seconds: Double) -> [String: Any]? {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end, let event = client.nextEvent(timeout: max(0.01, end.timeIntervalSinceNow)) {
            if event["type"] as? String == "state" { return event }
        }
        return nil
    }

    /// RateCue's status is read once Music has answered, and the state is made after that. Up to helper 0.4.0 the position was stamped
    /// then, and every remote was behind the music by as much: words that go by with it lit up late.
    @Test func thePositionIsStampedAsMusicGaveIt() throws {
        let rig = try Rig(rateCue: {
            Thread.sleep(forTimeInterval: 0.4)
            return nil
        })
        defer { rig.stop() }
        let album = try #require(rig.music.albums.values.first)
        rig.musicQueue.sync { rig.music.begin(album, at: 100, length: 300) }
        let began = ProcessInfo.processInfo.systemUptime
        let client = try rig.client()
        defer { client.close() }
        let answer = try client.request(["type": "state"])
        let had = try place(try #require(answer["state"] as? [String: Any]))
        #expect(abs(had - (100 + ProcessInfo.processInfo.systemUptime - began)) < 0.15)
    }

    @Test(arguments: [1.2, -0.8, 0.25])
    func aMoveOfASecondAndLessReachesTheRemotes(_ seconds: Double) throws {
        let rig = try Rig()
        defer { rig.stop() }
        let album = try #require(rig.music.albums.values.first)
        rig.music.begin(album, at: 100, length: 300)
        let client = try rig.client()
        defer { client.close() }
        let answer = try client.request(["type": "state"])
        let before = try #require(answer["state"] as? [String: Any])
        #expect(next(client, within: 2.5) == nil, "While it only plays on, nothing is told.")
        let there = try place(before) + seconds
        rig.musicQueue.sync { rig.music.begin(album, at: there, length: 300) }
        let state = try #require(next(client, within: 6))
        #expect(abs(try place(state) - (try place(before) + seconds)) < 0.15)
        #expect(next(client, within: 2.5) == nil, "It is told once.")
    }
}
