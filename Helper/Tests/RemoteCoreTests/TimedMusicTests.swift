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
