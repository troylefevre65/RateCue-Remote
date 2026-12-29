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

    // MARK: A move along a track that has ended

    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader"])

    /// Sends a move along the track just as Music goes on to the next one by itself. The Music queue is busy as the move
    /// comes, so that no look tells the remotes of that one before.
    private func moveAsTheNextTrackBegins(_ rig: Rig, on client: RemoteClient) -> String? {
        rig.musicQueue.async {
            Thread.sleep(forTimeInterval: 0.5)
            rig.music.begin(Self.album, track: 1, at: 0.1, length: 300)
        }
        return code { try client.request(["type": "transport", "action": "seek", "position": 200]) }
    }

    private func title(on client: RemoteClient) throws -> String? {
        ((try client.request(["type": "state"])["state"] as? [String: Any])?["track"] as? [String: Any])?["title"] as? String
    }

    /// Somebody lets go of the position's bar in the last moment of a track. The next one has begun, and their remote is
    /// told of it with the next look. The place was one in the track that has ended.
    @Test func aMoveThatComesAsTheNextTrackBeginsDoesNotMoveThatOne() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.music.begin(Self.album, at: 290, length: 300)
        let client = try rig.client()
        defer { client.close() }
        #expect(moveAsTheNextTrackBegins(rig, on: client) == "wrongTrack")
        #expect(rig.sent == [])

        // The look that follows tells them of the track, and a move along that one counts. The state is asked for ten
        // times a second, and no more once it names the track: a remote that asks without end is let go.
        var named = try title(on: client)
        for _ in 0..<80 where named != "Freddie Freeloader" {
            Thread.sleep(forTimeInterval: 0.1)
            named = try title(on: client)
        }
        #expect(named == "Freddie Freeloader")
        #expect(code { try client.request(["type": "transport", "action": "seek", "position": 30]) } == nil)
        #expect(rig.sent == ["seek 30.0"])
    }

    /// Whoever had Music go to another track can ask for a place in that one before the state names it, as `remotectl` does
    /// where one command follows the other.
    @Test(arguments: ["next", "back", "previous", "a choice"])
    func aMoveRightAfterARemotesOwnChangeOfTrackIsForTheTrackThatPlays(by: String) throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.music.begin(Self.album, at: 60, length: 300)
        let client = try rig.client()
        defer { client.close() }
        if by == "a choice" {
            #expect(try HelperTests().play(Self.evening, on: client).last?["stage"] as? String == "playing")
        } else {
            try client.request(["type": "transport", "action": by])
        }
        #expect(moveAsTheNextTrackBegins(rig, on: client) == nil)
        #expect(rig.sent.last == "seek 200.0")
    }
}
