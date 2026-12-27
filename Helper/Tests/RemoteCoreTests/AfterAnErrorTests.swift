// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemoteTestSupport
import Testing

/// When the helper has Music go on with nobody asking.
@Suite struct AfterAnErrorTests {
    /// RateCue gives it in whole seconds.
    private static let paused = Date(timeIntervalSince1970: 1_798_399_932)

    private static func at(_ seconds: Double) -> Date { paused.addingTimeInterval(seconds) }

    @Test func itIsDueForSomeSecondsAndNotAtOnceOrLongAfter() {
        let rule = AfterAnError()
        for seconds in [-1, 0, 4.9] { #expect(!rule.isDue(Self.paused, at: Self.at(seconds))) }
        for seconds in [5, 12, 30.0] { #expect(rule.isDue(Self.paused, at: Self.at(seconds))) }
        for seconds in [30.1, 3_600] { #expect(!rule.isDue(Self.paused, at: Self.at(seconds))) }
    }

    @Test func onePauseIsSeenToOnce() {
        var rule = AfterAnError()
        rule.isSeenTo(Self.paused)
        #expect(!rule.isDue(Self.paused, at: Self.at(6)))
        // The next one is another.
        #expect(rule.isDue(Self.at(20), at: Self.at(26)))
    }

    /// The listener may have paused Music in the second in which it paused by itself.
    @Test func whatARemoteSaysThenOrAfterwardsStands() {
        for seconds in [0, 0.4, 3] {
            var rule = AfterAnError()
            rule.aRemoteActs(at: Self.at(seconds))
            #expect(!rule.isDue(Self.paused, at: Self.at(6)))
            // A later error is not about that.
            #expect(rule.isDue(Self.at(60), at: Self.at(66)))
        }
        var rule = AfterAnError()
        rule.aRemoteActs(at: Self.at(-0.1))
        #expect(rule.isDue(Self.paused, at: Self.at(6)), "What was asked before it is over with.")
    }

    /// Music may be on its way to the next track as it is paused, and find there what it cannot play.
    @Test func aPauseOfARemotesHoldsForThreeSecondsMore() {
        for seconds in [-3.0, -1, 0, 4] {
            var rule = AfterAnError()
            rule.aRemotePauses(at: Self.at(seconds))
            #expect(!rule.isDue(Self.paused, at: Self.at(6)), "paused \(seconds) seconds after the error")
        }
        var rule = AfterAnError()
        rule.aRemotePauses(at: Self.at(-3.1))
        #expect(rule.isDue(Self.paused, at: Self.at(6)))
        // Somebody who has had it play since has taken the pause back.
        rule.aRemotePauses(at: Self.at(-2))
        rule.aRemoteActs(at: Self.at(-1))
        #expect(rule.isDue(Self.paused, at: Self.at(6)))
    }

    @Test func afterThreeInTenMinutesSomebodyHasToSeeToIt() {
        var rule = AfterAnError()
        for (nth, seconds) in [0, 10, 300].enumerated() {
            #expect(rule.isDue(Self.at(Double(seconds)), at: Self.at(Double(seconds) + 5)), "the \(nth + 1). time")
            rule.isSeenTo(Self.at(Double(seconds)))
            rule.goesOn(at: Self.at(Double(seconds) + 5))
        }
        #expect(!rule.isDue(Self.at(590), at: Self.at(595)))
        // Ten minutes after the first there is room for one more, and for one alone.
        #expect(rule.isDue(Self.at(600), at: Self.at(605)))
        rule.goesOn(at: Self.at(605))
        #expect(!rule.isDue(Self.at(609), at: Self.at(614)))
    }

    /// What was looked at and let be does not count.
    @Test func onlyAMusicThatWasToldToGoOnCounts() {
        var rule = AfterAnError()
        for seconds in [0.0, 10, 20, 30] { rule.isSeenTo(Self.at(seconds)) }
        #expect(rule.isDue(Self.at(40), at: Self.at(45)))
    }

    // MARK: RateCue's word

    private static func status(_ more: String) throws -> RateCueStatus {
        try RateCueStatus.parse(Data("""
            {"schemaVersion": 2, "snapshotAt": "2026-12-27T19:32:14Z", "processIdentifier": 1, "playbackState": "paused"\(more)}
            """.utf8))
    }

    @Test func theTimeIsReadFromRateCuesStatus() throws {
        #expect(try Self.status(#", "pausedForErrorAt": "2026-12-27T19:32:12Z""#).pausedForErrorAt == Self.paused)
        // From a RateCue that does not say it, and from one that says it in a way that is not known.
        #expect(try Self.status("").pausedForErrorAt == nil)
        #expect(try Self.status(#", "pausedForErrorAt": 1798399932"#).pausedForErrorAt == nil)
        #expect(try Self.status(#", "pausedForErrorAt": "just now""#).pausedForErrorAt == nil)
    }

    // MARK: Where Music stands

    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green"])

    @Test func theServiceSaysAtWhichTrackMusicStands() throws {
        let music = FakeMusic()
        let service = MusicService(music: music, pacing: music)
        #expect(try service.standsAtTheBeginning() == nil)
        music.begin(Self.album, track: 1, at: 0, moving: false, state: .paused)
        let track = try #require(try music.nowPlaying().track?.databaseID)
        #expect(try service.standsAtTheBeginning() == track)
        #expect(try service.standsAtTheBeginning(of: track) == track)
        #expect(try service.standsAtTheBeginning(of: track + 1) == nil)
        // Paused by somebody inside it, or playing.
        music.begin(Self.album, track: 1, at: 2, moving: false, state: .paused)
        #expect(try service.standsAtTheBeginning() == nil)
        music.begin(Self.album, track: 1, at: 0, moving: false, state: .playing)
        #expect(try service.standsAtTheBeginning() == nil)
        #expect(music.sent.isEmpty)
    }
}
