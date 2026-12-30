// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// The star between the helper's answer and the state that says the mark.
@Suite struct StarTests {
    @Test func theStarStaysClosedFromTheAnswerUntilTheStateSaysTheMark() {
        let watch = StarWatch()
        #expect(!watch.waiting(at: 0))

        // The answer comes half a second after the tap, and the state four and a half after that.
        watch.taken("track-5859", on: true, at: 500)
        #expect(watch.waiting(at: 500))
        // A state that comes meanwhile says the mark Music had, and ends nothing.
        #expect(!watch.state("track-5859", favorite: false))
        #expect(watch.waiting(at: 2_200))
        #expect(!watch.state("track-5859", favorite: false))
        #expect(watch.waiting(at: 4_400))
        #expect(watch.state("track-5859", favorite: true))
        #expect(!watch.waiting(at: 5_000))

        // Nothing is waited for after it, whatever a state says.
        #expect(!watch.state("track-5859", favorite: false))
        #expect(!watch.waiting(at: 5_100))
    }

    @Test func aMarkTakenOffIsWaitedForAsOneThatIsSet() {
        let watch = StarWatch()
        watch.taken("track-4102", on: false, at: 0)
        #expect(!watch.state("track-4102", favorite: true))
        #expect(watch.waiting(at: 100))
        #expect(watch.state("track-4102", favorite: false))
        #expect(!watch.waiting(at: 200))
    }

    @Test func aStateThatSaysTheMarkAlreadyLeavesNothingToWaitFor() {
        let watch = StarWatch()
        // The app holds the state it has against the answer, in case the state came first.
        watch.taken("track-4102", on: true, at: 0)
        #expect(watch.state("track-4102", favorite: true))
        #expect(!watch.waiting(at: 1))
    }

    @Test func anotherTrackOrNoneOrAHelperThatDoesNotSayEndsTheWait() {
        let watch = StarWatch()
        watch.taken("track-4102", on: true, at: 0)
        #expect(watch.state("track-4103", favorite: false), "Music has gone on, and the star is the next track's.")
        #expect(!watch.waiting(at: 1))

        watch.taken("track-4102", on: true, at: 0)
        #expect(watch.state(nil, favorite: nil), "Music has no track.")
        #expect(!watch.waiting(at: 1))

        watch.taken("track-4102", on: true, at: 0)
        #expect(watch.state("track-4102", favorite: nil), "The helper no longer says, and there is no star to show.")
        #expect(!watch.waiting(at: 1))
    }

    @Test func aMarkMusicDidNotMakeIsNotWaitedForWithoutEnd() {
        let watch = StarWatch(waits: 10_000)
        watch.taken("track-4102", on: true, at: 1_000)
        #expect(!watch.state("track-4102", favorite: false))
        #expect(watch.waiting(at: 10_999))
        #expect(!watch.waiting(at: 11_000))
        // And the state that comes late then ends nothing, since nothing is waited for.
        #expect(!watch.state("track-4102", favorite: true))
    }

    @Test func aHelperThatIsLostIsWaitedForNoLonger() {
        let watch = StarWatch()
        watch.taken("track-4102", on: true, at: 0)
        watch.forget()
        #expect(!watch.waiting(at: 1))
    }
}
