// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** The star between the helper's answer and the state that says the mark. */
class StarTests {
    @Test
    fun theStarStaysClosedFromTheAnswerUntilTheStateSaysTheMark() {
        val watch = StarWatch()
        assertFalse(watch.waiting(0))

        // As it went on Dec 24, 2026: the answer half a second after the tap, and the state four and a half after that.
        watch.taken("track-5859", on = true, now = 500)
        assertTrue(watch.waiting(500))
        // A state that comes meanwhile says the mark Music had, and ends nothing.
        assertFalse(watch.state("track-5859", false))
        assertTrue(watch.waiting(2_200))
        assertFalse(watch.state("track-5859", false))
        assertTrue(watch.waiting(4_400))
        assertTrue(watch.state("track-5859", true))
        assertFalse(watch.waiting(5_000))

        // Nothing is waited for after it, whatever a state says.
        assertFalse(watch.state("track-5859", false))
        assertFalse(watch.waiting(5_100))
    }

    @Test
    fun aMarkTakenOffIsWaitedForAsOneThatIsSet() {
        val watch = StarWatch()
        watch.taken("track-4102", on = false, now = 0)
        assertFalse(watch.state("track-4102", true))
        assertTrue(watch.waiting(100))
        assertTrue(watch.state("track-4102", false))
        assertFalse(watch.waiting(200))
    }

    @Test
    fun aStateThatSaysTheMarkAlreadyLeavesNothingToWaitFor() {
        val watch = StarWatch()
        // The controller holds the state it has against the answer, in case the state came first.
        watch.taken("track-4102", on = true, now = 0)
        assertTrue(watch.state("track-4102", true))
        assertFalse(watch.waiting(1))
    }

    @Test
    fun anotherTrackOrNoneOrAHelperThatDoesNotSayEndsTheWait() {
        val watch = StarWatch()
        watch.taken("track-4102", on = true, now = 0)
        assertTrue(watch.state("track-4103", false), "Music has gone on, and the star is the next track's.")
        assertFalse(watch.waiting(1))

        watch.taken("track-4102", on = true, now = 0)
        assertTrue(watch.state(null, null), "Music has no track.")
        assertFalse(watch.waiting(1))

        watch.taken("track-4102", on = true, now = 0)
        assertTrue(watch.state("track-4102", null), "The helper no longer says, and the app shows no star.")
        assertFalse(watch.waiting(1))
    }

    @Test
    fun aMarkMusicDidNotMakeIsNotWaitedForWithoutEnd() {
        val watch = StarWatch(waits = 10_000)
        watch.taken("track-4102", on = true, now = 1_000)
        assertFalse(watch.state("track-4102", false))
        assertTrue(watch.waiting(10_999))
        assertFalse(watch.waiting(11_000))
        // And the state that comes late then ends nothing, since nothing is waited for.
        assertFalse(watch.state("track-4102", true))
    }

    @Test
    fun aHelperThatIsLostIsWaitedForNoLonger() {
        val watch = StarWatch()
        watch.taken("track-4102", on = true, now = 0)
        watch.forget()
        assertFalse(watch.waiting(1))
    }
}
