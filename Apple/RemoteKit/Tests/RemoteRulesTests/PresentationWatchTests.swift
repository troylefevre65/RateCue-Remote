// SPDX-License-Identifier: GPL-3.0-only
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// Presentation Mode on an Apple TV: when the screen saver is held off, and when what plays is shown alone.
@MainActor @Suite struct PresentationWatchTests {
    private let clock = HandClock()
    private let watch: PresentationWatch
    private let around = Around()

    /// What the screen says when it is asked, and how often it was told of something.
    private final class Around {
        var isFree = true
        var changes = 0
    }

    init() {
        watch = PresentationWatch(clock: clock, mayBegin: { [around] in around.isFree }) { [around] in around.changes += 1 }
    }

    private func plays() { watch.music(plays: true, hasTrack: true) }
    private func pauses() { watch.music(plays: false, hasTrack: true) }
    private func stops() { watch.music(plays: false, hasTrack: false) }

    @Test func untilItIsTurnedOnNothingIsSo() {
        plays()
        clock.pass(3_600_000)
        #expect(!watch.keepsOn)
        #expect(!watch.isAlone)
        #expect(around.changes == 0)
        #expect(clock.waiting == 0)
    }

    // MARK: The screen saver and the sleep

    @Test func theScreenStaysOnWhileMusicPlaysAndFiveMinutesAfter() {
        watch.isOn = true
        #expect(!watch.keepsOn, "Nothing has played.")
        plays()
        #expect(watch.keepsOn)
        // No state comes while one long track plays. The five minutes count from its end.
        clock.pass(7_200_000)
        #expect(watch.keepsOn)
        stops()
        clock.pass(PresentationWatch.lingers - 1)
        #expect(watch.keepsOn)
        let told = around.changes
        clock.pass(1)
        #expect(!watch.keepsOn)
        #expect(around.changes == told + 1, "No state comes because the time is up. The screen is told.")
        #expect(clock.waiting == 0)
        plays()
        #expect(watch.keepsOn)
    }

    @Test func aPageThatIsReadAlongWithTheMusicKeepsItOnByItself() {
        plays()
        watch.follows = true
        #expect(watch.keepsOn && around.changes == 1)
        clock.pass(3_600_000)
        #expect(watch.keepsOn && !watch.isAlone, "What plays is shown alone in Presentation Mode only.")
        pauses()
        clock.pass(PresentationWatch.lingers - 1)
        #expect(watch.keepsOn)
        clock.pass(1)
        #expect(!watch.keepsOn, "Nothing plays that could be read along with.")
        plays()
        #expect(watch.keepsOn)
        watch.follows = false
        #expect(!watch.keepsOn && clock.waiting == 0)
    }

    @Test func aPauseBetweenTwoRecordsStartsTheFiveMinutesAnewEachTime() {
        watch.isOn = true
        for _ in 1...4 {
            plays()
            clock.pass(200_000)
            pauses()
            clock.pass(PresentationWatch.lingers - 1)
            #expect(watch.keepsOn)
        }
        // A touch is nothing to it: the Apple TV counts those itself.
        watch.touched()
        clock.pass(1)
        #expect(!watch.keepsOn)
    }

    @Test func turnedOffItLetsGoAtOnce() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits)
        #expect(watch.isAlone)
        watch.isOn = false
        #expect(!watch.keepsOn)
        #expect(!watch.isAlone)
        #expect(clock.waiting == 0)
    }

    // MARK: What plays, shown alone

    @Test func whatPlaysIsShownAloneOnceTheRemoteWasLeftAloneForFifteenSeconds() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits - 1)
        #expect(!watch.isAlone)
        let told = around.changes
        clock.pass(1)
        #expect(watch.isAlone)
        #expect(around.changes == told + 1)
        #expect(clock.waiting == 0, "Nothing more is to come by itself.")
        clock.pass(3_600_000)
        #expect(watch.isAlone)
    }

    @Test func aTouchBringsTheRestBackAndTheTimeBeginsAnew() {
        watch.isOn = true
        plays()
        for _ in 1...3 {
            clock.pass(PresentationWatch.waits)
            #expect(watch.isAlone)
            let told = around.changes
            watch.touched()
            #expect(!watch.isAlone)
            #expect(around.changes == told + 1)
            #expect(watch.keepsOn)
        }
        // Somebody who goes on touching it has the controls for as long.
        for _ in 1...20 {
            clock.pass(PresentationWatch.waits - 1)
            watch.touched()
            #expect(!watch.isAlone)
        }
    }

    @Test func whereSomebodyMayBeReadingItTakesAMinute() {
        watch.isOn = true
        plays()
        watch.reads = true
        clock.pass(PresentationWatch.waitsReading - 1)
        #expect(!watch.isAlone)
        clock.pass(1)
        #expect(watch.isAlone)
        // Back on Now Playing, which is come to by a touch.
        watch.touched()
        watch.reads = false
        clock.pass(PresentationWatch.waits)
        #expect(watch.isAlone)
    }

    @Test func itBeginsWithTheMusicAndStaysThroughAPause() {
        watch.isOn = true
        pauses()
        clock.pass(3_600_000)
        #expect(!watch.isAlone, "Whoever has paused is about to do something.")
        // The remote was not touched for an hour. The fifteen seconds count from the music all the same: it was begun at a phone.
        plays()
        clock.pass(PresentationWatch.waits - 1)
        #expect(!watch.isAlone)
        clock.pass(1)
        #expect(watch.isAlone)
        pauses()
        #expect(watch.isAlone)
        clock.pass(PresentationWatch.lingers)
        #expect(watch.isAlone, "The Apple TV's own screen saver comes over it.")
        #expect(!watch.keepsOn)
        plays()
        #expect(watch.isAlone)
        #expect(watch.keepsOn)
    }

    @Test func withoutATrackThereIsNothingToShow() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits)
        #expect(watch.isAlone)
        let told = around.changes
        stops()
        #expect(!watch.isAlone)
        #expect(around.changes == told + 1)
        clock.pass(1_000)
        plays()
        clock.pass(PresentationWatch.waits - 1)
        #expect(!watch.isAlone)
        clock.pass(1)
        #expect(watch.isAlone)
    }

    @Test func whatWaitsForTheListenerIsNotCovered() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits)
        #expect(watch.isAlone)
        watch.isHeld = true
        #expect(!watch.isAlone, "It gives way to what comes.")
        clock.pass(3_600_000)
        #expect(!watch.isAlone)
        #expect(watch.keepsOn)
        watch.isHeld = false
        clock.pass(PresentationWatch.waits - 1)
        #expect(!watch.isAlone)
        clock.pass(1)
        #expect(watch.isAlone)
    }

    /// An alert, a list to choose from, a keyboard. The system shows some of them, and nobody tells of those.
    @Test func whatLiesOverTheScreenIsLookedForAtTheMoment() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits - 1)
        around.isFree = false
        clock.pass(1)
        #expect(!watch.isAlone)
        // It has gone by the next look, which comes after the whole time.
        around.isFree = true
        clock.pass(PresentationWatch.waits - 1)
        #expect(!watch.isAlone)
        clock.pass(1)
        #expect(watch.isAlone)
    }

    @Test func theSameToldTwiceMovesNothing() {
        watch.isOn = true
        plays()
        clock.pass(PresentationWatch.waits - 1)
        plays()
        watch.isOn = true
        watch.reads = false
        watch.isHeld = false
        clock.pass(1)
        #expect(watch.isAlone)
        let told = around.changes
        plays()
        watch.isOn = true
        #expect(watch.isAlone)
        #expect(around.changes == told)
    }
}
