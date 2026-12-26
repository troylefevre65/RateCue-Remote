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
}
