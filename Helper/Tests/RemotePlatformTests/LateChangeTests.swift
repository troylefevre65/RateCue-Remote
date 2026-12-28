// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// A tap that has its turn in time, and then waits for what Music is asked before anything is changed. That time counts
/// as well: `commandWithin` is held against once more before the first thing Music is told to do.
@Suite struct LateChangeTests {
    private static let evening: [String: Any] = ["source": "playlist", "playlistId": "00000000000000AB"]
    private static let song: [String: Any] = ["source": "library", "libraryId": "D1713CFD2CF13A31"]

    /// A helper whose Music has something on, and takes `counting` seconds to say how many tracks a playlist has.
    private func rig(counting: Double) throws -> (rig: Rig, client: RemoteClient, log: () -> [String]) {
        let rig = try Rig(commandWithin: 0.5)
        rig.musicQueue.sync {
            rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"]))
            rig.music.whileItCounts = { Thread.sleep(forTimeInterval: counting) }
        }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        return (rig, try rig.client(), { rig.serverQueue.sync { log } })
    }

    /// What Music was told, without the questions.
    private func told(_ rig: Rig) -> [String] { rig.sent.filter { !$0.hasPrefix("look for ") } }

    @Test(arguments: [false, true]) func aPlaylistThatIsCountedForTooLongIsNotStarted(shuffled: Bool) throws {
        let (rig, client, log) = try rig(counting: 0.8)
        defer { rig.stop() }
        defer { client.close() }
        // With one track on repeat there is a repeat to end first, and with shuffle a setting to make.
        rig.musicQueue.sync { rig.music.repeats = .one }
        let events = try HelperTests().play(Self.evening, shuffled: shuffled, on: client)
        #expect(events.last?["stage"] as? String == "failed")
        #expect(events.last?["reason"] as? String == "musicTimeout")
        #expect(events.last?["message"] as? String == "Music was busy, and the command waited too long to be sent.")
        // What was playing plays on, with nothing changed about it.
        #expect(told(rig) == [])
        #expect(try rig.musicQueue.sync { try rig.music.nowPlaying() }.state == .playing)
        #expect(log().contains { $0.hasPrefix("Music was busy for ") && $0.hasSuffix(" seconds. Not sent: a choice.") })

        // The same tap at a Music that counts at once.
        rig.musicQueue.sync { rig.music.whileItCounts = nil }
        #expect(try HelperTests().play(Self.evening, shuffled: shuffled, on: client).last?["stage"] as? String == "playing")
        #expect(told(rig).contains("stop"))
    }

    /// A Music that is paused with nothing loaded is told to stop before anything is asked, so that it reads as stopped. The
    /// questions come after that stop, so the time is held against once more before what follows them.
    @Test func theStopForAMusicThatLooksStuckLeavesTheCheckStanding() throws {
        let (rig, client, log) = try rig(counting: 0.8)
        defer { rig.stop() }
        defer { client.close() }
        rig.musicQueue.sync { rig.music.pausedWithNothingLoaded = true }
        let events = try HelperTests().play(Self.evening, on: client)
        #expect(events.last?["stage"] as? String == "failed")
        #expect(events.last?["reason"] as? String == "musicTimeout")
        // The one stop that tells such a Music from one that does not act, and nothing after the count.
        #expect(told(rig) == ["stop"])
        #expect(log().contains { $0.hasPrefix("Music was busy for ") && $0.hasSuffix(" seconds. Not sent: a choice.") })

        // The same at a Music that counts at once: it is stopped, and then started.
        rig.musicQueue.sync { rig.music.whileItCounts = nil; rig.music.pausedWithNothingLoaded = true }
        #expect(try HelperTests().play(Self.evening, on: client).last?["stage"] as? String == "playing")
    }

    @Test func aTrackThatIsLookedForTooLongIsNotPutNext() throws {
        let (rig, client, log) = try rig(counting: 0.8)
        defer { rig.stop() }
        defer { client.close() }
        #expect(code { try client.request(["type": "playNext", "item": Self.song]) } == "musicTimeout")
        #expect(told(rig) == [])
        #expect(log().contains { $0.hasSuffix(" seconds. Not sent: play next.") })
        rig.musicQueue.sync { rig.music.whileItCounts = nil }
        #expect(code { try client.request(["type": "playNext", "item": Self.song]) } == nil)
        #expect(told(rig) == ["play next library D1713CFD2CF13A31"])
    }

    /// The time is that of the tap to the first change. What takes long after it is not cut off.
    @Test func whatHasBegunInTimeGoesOn() throws {
        let (rig, client, _) = try rig(counting: 0)
        defer { rig.stop() }
        defer { client.close() }
        // Music is told to stop at once, and takes its time to begin.
        rig.musicQueue.sync { rig.music.whileItCounts = nil; rig.music.holdsAStopFor = 0.8 }
        #expect(try HelperTests().play(Self.evening, on: client).last?["stage"] as? String == "playing")
        #expect(told(rig).first == "stop")
        // Nor does the time of one command count for the next.
        #expect(code { try client.request(["type": "shuffle", "on": true]) } == nil)
        #expect(told(rig).last == "shuffle on")
    }
}
