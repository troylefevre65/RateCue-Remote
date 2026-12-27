// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteCore

private func music(_ state: PlayerState, _ track: Int?, at position: Double? = 0, of length: Double? = 200) -> NowPlaying {
    NowPlaying(state: state, position: position, track: track.map {
        TrackInfo(title: "A track", artist: "", album: "", duration: length, databaseID: $0, persistentID: "", fromCatalog: true)
    })
}

@Suite struct StandstillTests {
    /// The helper's looks at Music, one after another.
    private final class Looks {
        private(set) var standstill = Standstill()

        /// What the remotes are told after a look.
        @discardableResult
        func told(_ state: PlayerState, _ track: Int?, at position: Double? = 0, of length: Double? = 200, clock: Double) -> String? {
            standstill.take(music(state, track, at: position, of: length), at: clock)
            return standstill.told(at: clock)?.text
        }

        func aRemoteActs() { standstill.aRemoteActs() }
        func forget() { standstill.forget() }
        func wentOn(clock: Double) { standstill.wentOn(at: clock) }
        func didNotGoOn(_ now: NowPlaying, clock: Double) { standstill.didNotGoOn(now, at: clock) }
    }

    private let looks = Looks()

    /// As at 12:32 PM on Dec 27, 2026: a station's track ran out, and the next one stood at 0:00.
    @Test func aTrackThatMusicCameToAndDoesNotPlayIsToldAfterTwoSeconds() {
        #expect(looks.told(.playing, 1, at: 198.4, clock: 10) == nil)
        #expect(looks.told(.playing, 1, at: 199.4, clock: 11) == nil)
        #expect(looks.told(.paused, 2, clock: 12) == nil)
        #expect(looks.standstill.standsAt(12) == nil)
        #expect(looks.told(.paused, 2, clock: 13.9) == nil, "RateCue's pause between two tracks is over by then.")
        #expect(looks.told(.paused, 2, clock: 14) == Standstill.standsWords)
        #expect(looks.standstill.standsAt(14) == 2)
        #expect(looks.standstill.told(at: 14)?.over == false)
        // It stood so for twenty-one minutes once, and Music is looked at every five seconds after ten.
        #expect(looks.told(.paused, 2, clock: 1_300) == Standstill.standsWords)
        #expect(looks.told(.playing, 3, at: 0.4, clock: 1_301) == nil)
        #expect(looks.standstill.standsAt(1_301) == nil)
    }

    /// Music says "playing" before a track is heard, and a request that waits for Apple can take long.
    @Test func oneThatMusicSaidWasPlayingFirstIsToldAsWell() {
        looks.told(.playing, 1, at: 198.5, clock: 10)
        for second in 11...25 { looks.told(.playing, 2, clock: Double(second)) }
        looks.told(.paused, 2, clock: 26)
        #expect(looks.told(.paused, 2, clock: 28) == Standstill.standsWords)
    }

    /// RateCue pauses Music with a tenth of a second of the track left, and Music goes on from there.
    @Test func andOneThatCameAfterRateCuesPause() {
        looks.told(.playing, 1, at: 199.2, clock: 10)
        looks.told(.paused, 1, at: 199.9, clock: 11)
        looks.told(.paused, 1, at: 200.05, clock: 11.4)
        looks.told(.paused, 2, clock: 11.8)
        #expect(looks.told(.paused, 2, clock: 13.8) == Standstill.standsWords)
    }

    /// What the pauses of that month were that were somebody's, or RateCue's: the track before with
    /// more of it left, and a place a part of a second in.
    @Test(arguments: [(196.9, 0.0), (99, 0), (199, 0.05), (199, 0.46), (199, 12)])
    func aSkipFromAPauseAndAPauseInTheTrackAreSomebodys(_ before: Double, _ position: Double) {
        looks.told(.playing, 1, at: before, clock: 10)
        for second in 1...9 { #expect(looks.told(.paused, 2, at: position, clock: 10.5 + Double(second) / 2) == nil) }
        #expect(looks.standstill.standsAt(20) == nil)
    }

    @Test func theTimeSinceTheLastLookCountsForItsEnd() {
        looks.told(.playing, 1, at: 194.5, clock: 10)
        looks.told(.paused, 2, clock: 13.4)
        #expect(looks.told(.paused, 2, clock: 15.4) == nil, "2.1 seconds were left.")
        looks.told(.playing, 1, at: 194.5, clock: 20)
        looks.told(.paused, 2, clock: 23.6)
        #expect(looks.told(.paused, 2, clock: 25.6) == Standstill.standsWords)
    }

    /// With no remote connected Music is not looked at, and much may have happened since.
    @Test func aTrackFoundStandingLongAfterTheLastLookIsNotSaidToBeUnplayed() {
        looks.told(.playing, 1, at: 199, clock: 10)
        for second in 0...5 { #expect(looks.told(.paused, 2, clock: 14.1 + Double(second)) == nil) }
    }

    @Test(arguments: [Double?.none, 0])
    func aTrackOfNoLengthHasNoEndToHaveCome(_ length: Double?) {
        looks.told(.playing, 1, at: 199, of: length, clock: 10)
        for second in 1...5 { #expect(looks.told(.paused, 2, clock: 10 + Double(second)) == nil) }
    }

    @Test func theTrackThatPlayedDoesNotStandWhereMusicCameToByItself() {
        looks.told(.playing, 1, at: 199, clock: 10)
        for second in 1...5 { #expect(looks.told(.paused, 1, clock: 10 + Double(second)) == nil) }
    }

    @Test(arguments: [(PlayerState.stopped, Int?.none), (.stopped, 2), (.paused, nil), (.other, 2)])
    func theEndOfAListAndAMusicWithNothingLoadedAreNoSuchTrack(_ state: PlayerState, _ track: Int?) {
        looks.told(.playing, 1, at: 199, clock: 10)
        #expect(looks.told(state, track, clock: 11) == nil)
        for second in 2...5 { #expect(looks.told(.paused, 2, clock: 10 + Double(second)) == nil) }
    }

    /// A pause that a remote asked for as the next track began is the listener's.
    @Test func whatFollowsACommandOfARemoteIsTheListeners() {
        looks.told(.playing, 1, at: 199, clock: 10)
        looks.aRemoteActs()
        for second in 1...5 { #expect(looks.told(.paused, 2, clock: 10 + Double(second)) == nil) }
    }

    @Test func oneThatHasBegunStaysWhateverARemoteSends() {
        looks.told(.playing, 1, at: 199, clock: 10)
        looks.told(.paused, 2, clock: 11)
        looks.aRemoteActs()
        #expect(looks.told(.paused, 2, clock: 13) == Standstill.standsWords)
        looks.aRemoteActs()
        #expect(looks.told(.paused, 2, clock: 14) == Standstill.standsWords)
    }

    /// As a play made in Music's window had it that day: Music let go of the track.
    @Test func aMusicThatStopsThereIsSaidToHaveStoppedUntilItHasATrack() {
        looks.told(.playing, 1, at: 199, clock: 10)
        looks.told(.paused, 2, clock: 11)
        #expect(looks.told(.stopped, nil, clock: 12) == Standstill.stoppedWords)
        #expect(looks.standstill.standsAt(12) == nil, "There is nothing to go on from.")
        #expect(looks.told(.stopped, nil, clock: 60) == Standstill.stoppedWords)
        #expect(looks.told(.paused, 3, at: 20, clock: 61) == nil)
        #expect(looks.told(.stopped, nil, clock: 62) == nil)
    }

    @Test(arguments: [(PlayerState.paused, 2, 3.5), (.paused, 3, 0), (.stopped, 2, 0)])
    func somebodyWhoMovesMusicElsewhereEndsIt(_ state: PlayerState, _ track: Int, _ position: Double) {
        looks.told(.playing, 1, at: 199, clock: 10)
        looks.told(.paused, 2, clock: 11)
        #expect(looks.told(.paused, 2, clock: 13) != nil)
        #expect(looks.told(state, track, at: position, clock: 14) == nil)
        #expect(looks.told(.paused, 2, clock: 15) == nil)
    }

    @Test func whatWasChosenSinceIsNotHeldAgainstIt() {
        looks.told(.playing, 1, at: 199, clock: 10)
        looks.told(.paused, 2, clock: 11)
        looks.forget()
        for second in 2...5 { #expect(looks.told(.paused, 2, clock: 10 + Double(second)) == nil) }
        looks.told(.playing, 1, at: 199, clock: 20)
        looks.forget()
        for second in 1...5 { #expect(looks.told(.paused, 2, clock: 20 + Double(second)) == nil) }
    }

    @Test func whatMusicWasLeftAtAfterItWasToGoOnIsToldAtOnce() {
        looks.didNotGoOn(music(.paused, 3), clock: 10)
        #expect(looks.standstill.told(at: 10)?.text == Standstill.standsWords)
        #expect(looks.standstill.standsAt(10) == 3)
        looks.didNotGoOn(music(.stopped, nil), clock: 20)
        #expect(looks.standstill.told(at: 20)?.text == Standstill.stoppedWords)
        // It says that it plays, or somebody was quicker at the Mac.
        looks.didNotGoOn(music(.playing, 3), clock: 30)
        #expect(looks.standstill.told(at: 30) == nil)
        looks.didNotGoOn(music(.paused, 3, at: 40), clock: 40)
        #expect(looks.standstill.told(at: 40) == nil)
    }

    // MARK: The helper had it go on

    @Test func thatMusicWentOnIsToldForTwentySeconds() {
        looks.wentOn(clock: 100)
        #expect(looks.told(.playing, 3, at: 1, clock: 101) == Standstill.wentOnWords)
        #expect(looks.standstill.told(at: 101)?.over == true)
        #expect(looks.told(.playing, 3, at: 19.9, clock: 119.9) == Standstill.wentOnWords)
        #expect(looks.told(.playing, 3, at: 20, clock: 120) == nil)
    }

    /// Music may stand still at a later track within that time, and that is what counts then.
    @Test func aMusicThatStandsStillAgainIsToldInstead() {
        looks.wentOn(clock: 100)
        looks.told(.playing, 3, at: 199, clock: 110)
        looks.told(.paused, 4, clock: 111)
        #expect(looks.told(.paused, 4, clock: 113) == Standstill.standsWords)
        #expect(looks.standstill.told(at: 113)?.over == false)
    }

    @Test func aChoiceTakesItBack() {
        looks.wentOn(clock: 100)
        looks.forget()
        #expect(looks.told(.playing, 3, at: 1, clock: 101) == nil)
    }
}

/// How Music is had to go on past such a track.
@Suite struct GoingPastTests {
    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green", "All Blues"])
    /// The number this Music gives the track it stands at, the second of the album.
    private static let left = 10_001

    /// A Music that stands at the second track, which Apple did not give it.
    private func music() -> FakeMusic {
        let music = FakeMusic()
        music.notGiven = ["Freddie Freeloader"]
        music.begin(Self.album, track: 1, at: 0, state: .paused)
        return music
    }

    private func run(_ music: FakeMusic, past track: Int = left, isCancelled: () -> Bool = { false }) throws -> PlayOutcome {
        try PlaySequence().runPast(track, music: music, pacing: music, isCancelled: isCancelled)
    }

    @Test func musicIsSentOnAndToldToPlayTheTrackItComesTo() throws {
        let music = music()
        let outcome = try run(music)
        #expect(outcome.played)
        #expect(outcome.failure == nil)
        #expect(outcome.leftOn?.title == "Blue in Green")
        #expect(music.sent == ["next", "play"])
        // The play is not kept back: the skip takes this Music 0.3 seconds, and the track 1.2 to be heard.
        let seconds = try #require(outcome.secondsToSound)
        #expect((1.5...2).contains(seconds))
    }

    @Test func aMusicThatPlaysAfterTheSkipIsToldNothingMore() throws {
        let music = music()
        music.playsAfterASkip = true
        music.buffering = 6
        let outcome = try run(music)
        #expect(outcome.played)
        #expect(music.sent == ["next"])
        #expect(outcome.resumes == 0)
    }

    @Test func aSkipMusicLetsGoByIsSentOnceMoreAndNotAThirdTime() throws {
        let music = music()
        music.skipsNotActedOn = [1]
        let outcome = try run(music)
        #expect(outcome.played)
        #expect(outcome.skipsRepeated == 1)
        #expect(music.sent == ["next", "next", "play"])

        let deaf = self.music()
        deaf.skipsNotActedOn = [1, 2, 3]
        let left = try run(deaf)
        #expect(!left.played)
        #expect(left.failure == .skipNotActedOn)
        #expect(left.leftOn?.title == "Freddie Freeloader")
        #expect(deaf.sent == ["next", "next"], "A play there would have Music stop and let go of the track.")
    }

    @Test func aMusicThatStopsAtTheNextTrackTooIsSentNothingMore() throws {
        let stops = self.music()
        stops.stopsAtASkip = true
        #expect(try run(stops).failure == .musicDidNotStart)
        #expect(stops.sent == ["next"])

        let music = music()
        music.notGiven = ["Freddie Freeloader", "Blue in Green"]
        let outcome = try run(music)
        #expect(!outcome.played)
        #expect(outcome.failure == .musicDidNotStart)
        #expect(outcome.leftOn == nil)
        #expect(music.sent == ["next", "play"])
        #expect(outcome.secondsTotal < 3)
    }

    @Test func oneThatStaysPausedIsToldToPlayAgainUntilTheTimeIsUp() throws {
        let music = music()
        music.staysPaused = true
        let outcome = try run(music)
        #expect(outcome.failure == .noSound)
        #expect(outcome.leftOn?.title == "Blue in Green")
        #expect(music.sent.first == "next")
        #expect((6...8).contains(outcome.resumes))
        #expect(music.sent.count == outcome.resumes + 1)
        #expect((10...12).contains(outcome.secondsTotal))
    }

    /// Somebody at the Mac was quicker, between the look that found it and the command.
    @Test func aMusicThatNoLongerStandsThereIsSentNothing() throws {
        for (track, position, state) in [(1, 0.0, PlayerState.playing), (1, 3, .paused), (2, 0, .paused)] {
            let music = music()
            music.begin(Self.album, track: track, at: position, moving: false, state: state)
            let outcome = try run(music)
            #expect(outcome.failure == .replaced)
            #expect(music.sent.isEmpty)
        }
    }

    @Test func aChoiceMadeMeanwhileEndsItWithNothingMoreSent() throws {
        let music = music()
        let early = try run(music, isCancelled: { true })
        #expect(early.failure == .replaced)
        #expect(music.sent.isEmpty)
        let late = try run(music, isCancelled: { music.sent.contains("play") })
        #expect(late.failure == .replaced)
        #expect(!late.played)
        #expect(music.sent == ["next", "play"])
    }

    @Test func nothingIsSentIntoAnAlert() throws {
        let music = music()
        music.showsAnAlert = true
        #expect(try run(music).failure == .musicShowsAnAlert)
        #expect(music.sent.isEmpty)
        // One that comes up at the play is not played into again.
        let late = self.music()
        late.alertComesAtPlay = 1
        #expect(try run(late).failure == .musicShowsAnAlert)
        #expect(late.sent == ["next", "play"])
    }

    @Test func aMusicThatIsSlowToAnswerIsAskedAgainAndNotGivenUp() throws {
        let music = music()
        music.playsAfterASkip = true
        music.readsUnanswered = 1
        let outcome = try run(music)
        #expect(outcome.played)
        #expect(outcome.readsUnanswered == 1)
    }

    // MARK: Before it

    @Test func theServiceSaysWhetherMusicStillStandsThere() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        #expect(try service.stands(at: Self.left))
        #expect(try !service.stands(at: Self.left + 1))
        music.begin(Self.album, track: 1, at: 2, moving: false, state: .paused)
        #expect(try !service.stands(at: Self.left))
        music.begin(Self.album, track: 1, at: 0, moving: false, state: .playing)
        #expect(try !service.stands(at: Self.left))
        #expect(music.sent.isEmpty)
    }

    @Test func andWhyMusicIsNotFitToGoOn() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        func refusal() -> ErrorCode? {
            do { _ = try service.stands(at: Self.left) } catch { return (error as? RemoteError)?.code }
            return nil
        }
        music.volume = 0
        #expect(refusal() == .musicVolumeZero)
        music.volume = 100
        music.showsAnAlert = true
        #expect(refusal() == .playFailed)
        music.showsAnAlert = false
        music.fails = .notRunning
        #expect(refusal() == .musicNotRunning)
        #expect(music.sent.isEmpty)
    }

    // MARK: The state

    @Test func theStateHasTheWordsAndDiffersByThem() throws {
        let now = NowPlaying(state: .paused, position: 0, track: nil)
        func state(_ standstill: RemoteState.Standstill?) -> RemoteState {
            StateBuilder.make(music: .success(now), rateCue: nil, now: Date(timeIntervalSince1970: 0), standstill: standstill)
        }
        #expect(state(nil).json["standstill"] == nil)
        let told = try #require(state(.init(text: "Some words.")).json["standstill"] as? [String: Any])
        #expect(told["text"] as? String == "Some words.")
        #expect(told["over"] as? Bool == false)
        #expect(state(nil).looksTheSame(as: state(nil)))
        #expect(!state(.init(text: "Some words.")).looksTheSame(as: state(nil)))
        #expect(!state(.init(text: "Some words.")).looksTheSame(as: state(.init(text: "Others."))))
    }
}
