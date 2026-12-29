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

    @Test(arguments: [1.2, -0.8])
    func aMoveOfAboutASecondReachesTheRemotes(_ seconds: Double) throws {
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
        #expect(abs(try place(state) - (try place(before) + seconds)) < 0.25)
        #expect(next(client, within: 2.5) == nil, "It is told once.")
    }

    /// The Mac's time of day, which can be set back.
    private final class TimeOfDay: @unchecked Sendable {
        private let lock = NSLock()
        private var setBackBy = 0.0
        var now: Date { lock.withLock { Date().addingTimeInterval(-setBackBy) } }
        func setBack(by seconds: Double) { lock.withLock { setBackBy += seconds } }
    }

    /// A remote takes the stamps for the helper's clock and keeps the state that was the shortest time on its way. After a step back
    /// each state looks late to it, so that it goes by the time from before and has the track ahead of the music.
    @Test func aMacsClockThatIsSetBackMovesNoStamp() throws {
        let timeOfDay = TimeOfDay()
        let rig = try Rig(clock: { timeOfDay.now })
        defer { rig.stop() }
        rig.music.begin(try #require(rig.music.albums.values.first), at: 100, length: 300)
        let client = try rig.client()
        defer { client.close() }
        func stamps(_ state: [String: Any]) throws -> (at: Date, read: Date) {
            let stamps = ISO8601DateFormatter()
            stamps.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let read = (state["track"] as? [String: Any])?["positionAt"] as? String
            return (try #require((state["at"] as? String).flatMap(stamps.date)), try #require(read.flatMap(stamps.date)))
        }
        func asked() throws -> (at: Date, read: Date) { try stamps(try #require(try client.request(["type": "state"])["state"] as? [String: Any])) }

        let began = Clocks.continuous(), before = try asked()
        timeOfDay.setBack(by: 1.6)
        #expect(next(client, within: 2.5) == nil, "The track only plays on, and no remote is told of a place that has not changed.")
        rig.musicQueue.sync { rig.music.volume = 40 }
        let told = try stamps(try #require(next(client, within: 6))), after = try asked(), passed = Clocks.continuous() - began
        for later in [told.at, told.read, after.at] {
            let counted = later.timeIntervalSince(before.at)
            #expect(counted > 1 && counted < passed + 0.1, "It counts what has passed: \(counted) s of \(passed).")
        }
    }
}
