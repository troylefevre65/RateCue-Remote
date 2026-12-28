// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// The position between the finger that let it go and the state that has it.
@Suite struct SeekTests {
    private let watch = SeekWatch()

    @Test func thePlaceWhereItWasLetGoIsShownUntilTheStateHasIt() {
        #expect(watch.shown(12, in: "track-1", now: 0) == 12)
        let turn = watch.letGo(at: 180, in: "track-1", now: 1_000)
        #expect(watch.shown(12, in: "track-1", now: 1_000) == 180)
        watch.answered(turn, taken: true, now: 1_080)
        // Music goes on with its old position for a moment, and the helper's first look has that.
        #expect(watch.shown(12.5, in: "track-1", now: 1_500) == 180)
        // The next has the new one, from where the track has played on.
        #expect(watch.shown(180.4, in: "track-1", now: 1_520) == 180.4)
        #expect(watch.shown(181, in: "track-1", now: 2_100) == 181)
        // Nothing is held any more, wherever a person at the Mac puts it.
        #expect(watch.shown(30, in: "track-1", now: 2_200) == 30)
    }

    @Test func aRefusalAndALostAnswerShowWhereTheTrackIs() {
        watch.answered(watch.letGo(at: 180, in: "track-1", now: 0), taken: false, now: 300)
        #expect(watch.shown(12.3, in: "track-1", now: 300) == 12.3)
    }

    @Test func anotherTrackIsShownWhereItIs() {
        let turn = watch.letGo(at: 320, in: "track-1", now: 0)
        #expect(watch.shown(0.2, in: "track-2", now: 400) == 0.2)
        // The answer to the asking before it holds nothing up in the new one, nor in the first when it is back.
        watch.answered(turn, taken: true, now: 500)
        #expect(watch.shown(0.4, in: "track-2", now: 600) == 0.4)
        #expect(watch.shown(12, in: "track-1", now: 700) == 12)
    }

    /// Music goes on to the next track from there, and after the last one it ends. The times are those of a
    /// trial with the real Music, Dec 25, 2026.
    @Test func atTheFarEndTheTrackThatComesIsShownFromItsBeginning() {
        watch.answered(watch.letGo(at: 324, in: "track-1", now: 0), taken: true, now: 60)
        #expect(watch.shown(13, in: "track-1", now: 500) == 324)
        #expect(watch.shown(0.1, in: "track-2", now: 860) == 0.1)
        // After the last one a state has that track at its very end first, and the next has no track.
        watch.answered(watch.letGo(at: 260, in: "track-7", now: 10_000), taken: true, now: 10_060)
        #expect(watch.shown(260, in: "track-7", now: 10_900) == 260)
        #expect(watch.shown(nil, in: nil, now: 11_000) == nil)
        // The same without the state between them.
        watch.answered(watch.letGo(at: 260, in: "track-7", now: 20_000), taken: true, now: 20_060)
        #expect(watch.shown(nil, in: nil, now: 20_900) == nil)
    }

    @Test func aMusicThatWentSomewhereElseIsShownThereAfterTwoSeconds() {
        let turn = watch.letGo(at: 180, in: "track-1", now: 0)
        // Without an answer it is held for as long as the session waits for one.
        #expect(watch.shown(20, in: "track-1", now: 9_000) == 180)
        watch.answered(turn, taken: true, now: 9_000)
        #expect(watch.shown(22, in: "track-1", now: 9_000 + SeekWatch.waits - 1) == 180)
        #expect(watch.shown(24, in: "track-1", now: 9_000 + SeekWatch.waits) == 24)
    }

    @Test func theSecondOfTwoCounts() {
        let first = watch.letGo(at: 180, in: "track-1", now: 0)
        let second = watch.letGo(at: 60, in: "track-1", now: 400)
        // The state has the first by now, and the first is refused or answered: the second is shown all the same.
        #expect(watch.shown(180.2, in: "track-1", now: 500) == 60)
        watch.answered(first, taken: false, now: 600)
        #expect(watch.shown(180.3, in: "track-1", now: 700) == 60)
        watch.answered(second, taken: true, now: 800)
        #expect(watch.shown(180.4, in: "track-1", now: 900) == 60)
        #expect(watch.shown(60.6, in: "track-1", now: 1_000) == 60.6)
    }

    @Test func aStateWithoutAPositionEndsNothingBeforeItsTime() {
        let turn = watch.letGo(at: 180, in: "track-1", now: 0)
        watch.answered(turn, taken: true, now: 100)
        #expect(watch.shown(nil, in: "track-1", now: 200) == 180)
        #expect(watch.shown(nil, in: "track-1", now: 100 + SeekWatch.waits) == nil)
    }

    // MARK: For words that go by with the music

    /// The helper read the state of 17.5 seconds at 500 by its clock, and the line that is chosen begins at 18.6.
    private func words(_ position: Double?, in track: String? = "track-1", readAt: Int = 500, plays: Bool = true, now: Int) -> Double? {
        watch.forWords(position, in: track, readAt: readAt, plays: plays, now: now)
    }

    @Test func forWordsTheStateOfBeforeSaysNothingOfAPlaceCloseBy() {
        let turn = watch.letGo(at: 18.6, in: "track-1", readAt: 500, now: 1_000)
        // On the bar that is about there, and that it goes by the state again takes nothing from the words.
        #expect(watch.shown(17.5, in: "track-1", now: 1_000) == 17.5)
        #expect(words(17.5, now: 1_000) == 18.6 && words(17.6, now: 1_100) == 18.6)
        watch.answered(turn, taken: true, now: 1_100)
        // From the answer on it goes on with the music.
        #expect(words(18, now: 1_500) == 19 && words(18.2, now: 1_700) == 18.6 + 0.6)
        #expect(words(19.4, readAt: 1_900, now: 1_900) == 19.4, "The helper has read it since.")
        #expect(words(18.5, now: 2_000) == 18.5, "And nothing is held any more.")
    }

    @Test func forWordsAPlaceInAPauseStaysWhereItIs() {
        watch.answered(watch.letGo(at: 18.6, in: "track-1", readAt: 500, now: 0), taken: true, now: 100)
        #expect(words(19.5, plays: false, now: 900) == 18.6)
        #expect(words(18.6, readAt: 700, plays: false, now: 1_000) == 18.6)
    }

    @Test func forWordsAMusicThatWentNowhereIsShownWhereItIsAfterTwoSeconds() {
        watch.answered(watch.letGo(at: 18.6, in: "track-1", readAt: 500, now: 0), taken: true, now: 100)
        #expect(words(19.4, now: 99 + SeekWatch.waits) == 18.6 + 1.999)
        #expect(words(19.5, now: 100 + SeekWatch.waits) == 19.5)
        #expect(words(19.6, now: 200) == 19.6)
    }

    @Test func forWordsARefusalAndAnotherTrackEndItAtOnce() {
        watch.answered(watch.letGo(at: 18.6, in: "track-1", readAt: 500, now: 0), taken: false, now: 300)
        #expect(words(17.8, now: 300) == 17.8)
        _ = watch.letGo(at: 18.6, in: "track-1", readAt: 500, now: 1_000)
        #expect(words(0.2, in: "track-2", now: 1_100) == 0.2 && words(17.9, now: 1_200) == 17.9)
    }

    @Test func forWordsAPlaceFarOffIsHeldAsOnTheBarWhenAStateStillHasTheOldOne() {
        watch.answered(watch.letGo(at: 180, in: "track-1", readAt: 500, now: 0), taken: true, now: 100)
        #expect(words(12.5, now: 200) == 180.1)
        // The helper's first look after the answer can still have the old position.
        #expect(words(12.6, readAt: 900, now: 500) == 180)
        #expect(words(180.4, readAt: 1_100, now: 520) == 180.4)
    }
}
