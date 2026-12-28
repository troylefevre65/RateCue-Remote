// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteCore

@Suite struct TimedMusicTests {
    @Test func aCallThatMusicLeavesUnansweredIsReportedWithWhatWasAsked() throws {
        let music = FakeMusic()
        music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]))
        // The next question about what is playing takes its ten seconds and goes unanswered.
        music.readsUnanswered = 1
        var calls: [TimedMusic.SlowCall] = []
        let timed = TimedMusic(music, clock: music.now) { calls.append($0) }

        #expect(throws: MusicError.timedOut) { try timed.nowPlaying() }
        #expect(timed.leftUnanswered)
        #expect(calls == [TimedMusic.SlowCall(what: "what is playing", seconds: 10, answered: false)])
        #expect(calls[0].line == "Music gave no answer in 10.0 seconds: what is playing.")

        // Answered at once, the next one is not reported, and Music is no longer silent.
        #expect(try timed.nowPlaying().state == .playing)
        #expect(!timed.leftUnanswered)
        #expect(calls.count == 1)
    }

    @Test func aSlowAnswerIsReportedAndAQuickOneIsNot() throws {
        let music = FakeMusic()
        var calls: [TimedMusic.SlowCall] = []
        let timed = TimedMusic(music, clock: music.now) { calls.append($0) }

        try timed.pause()
        try timed.timed("the picture") { music.sleep(1.9) }
        #expect(calls.isEmpty)
        try timed.timed("the picture") { music.sleep(3) }
        #expect(calls.map(\.what) == ["the picture"])
        #expect(calls.first?.answered == true)
        #expect(abs((calls.first?.seconds ?? 0) - 3) < 0.001)
        #expect(calls.first?.line == "Music was slow, 3.0 seconds: the picture.")
    }

    @Test func whatIsAskedForLateIsHeldBackBeforeItsFirstChangeAndNotAfterIt() throws {
        struct TooLate: Error {}
        let music = FakeMusic()
        music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]))
        let timed = TimedMusic(music, clock: music.now) { _ in }
        var asked = 0
        var isLate = true
        timed.beforeTheFirstChange = {
            asked += 1
            if isLate { throw TooLate() }
        }
        // A question changes nothing, and may come at any time.
        _ = try timed.nowPlaying()
        _ = try timed.userPlaylists()
        _ = try timed.look(intoPlaylist: "00000000000000AB", forTrack: nil)
        #expect(asked == 0)
        // Late, nothing of it is sent, whatever is tried next.
        #expect(throws: TooLate.self) { try timed.setShuffle(true) }
        #expect(throws: TooLate.self) { try timed.stop() }
        #expect(asked == 2)
        #expect(music.sent == ["playlists"])
        // In time, it is asked once, and what follows belongs to what has begun.
        isLate = false
        try timed.stop()
        isLate = true
        try timed.setShuffle(true)
        #expect(asked == 3)
        #expect(music.sent == ["playlists", "stop", "shuffle on"])
    }

    @Test func anErrorOfMusicsOwnIsAnAnswer() throws {
        let music = FakeMusic()
        music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]))
        music.readsUnanswered = 1
        let timed = TimedMusic(music, clock: music.now) { _ in }
        #expect(throws: MusicError.timedOut) { try timed.nowPlaying() }
        #expect(timed.leftUnanswered)

        // Music is not running: it said so, or the system did for it. That is told in its own words.
        music.fails = .notRunning
        #expect(throws: MusicError.notRunning) { try timed.nextTrack() }
        #expect(!timed.leftUnanswered)
    }
}
