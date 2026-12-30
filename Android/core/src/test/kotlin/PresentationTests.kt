// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Presentation Mode: when the screen is kept on, and when what plays is shown alone. */
class PresentationTests {
    private val timer = FakeTimer()

    /** What the screen says when it is asked, and how often it was told of something. */
    private var isFree = true
    private var changes = 0
    private val watch = PresentationWatch(timer, mayBegin = { isFree }) { changes += 1 }

    private fun plays() = watch.music(plays = true, hasTrack = true)
    private fun pauses() = watch.music(plays = false, hasTrack = true)
    private fun stops() = watch.music(plays = false, hasTrack = false)

    @Test
    fun untilItIsTurnedOnNothingIsSo() {
        plays()
        timer.pass(3_600_000)
        assertFalse(watch.keepsOn)
        assertFalse(watch.isAlone)
        assertEquals(0, changes)
        assertEquals(0, timer.waiting)
    }

    // MARK: The screen that is kept on

    @Test
    fun theScreenStaysOnWhileMusicPlaysAndFiveMinutesAfter() {
        watch.isOn = true
        assertFalse(watch.keepsOn, "Nothing has played.")
        plays()
        assertTrue(watch.keepsOn)
        // No state comes while one long track plays. The five minutes count from its end.
        timer.pass(7_200_000)
        assertTrue(watch.keepsOn)
        stops()
        timer.pass(PresentationWatch.LINGERS - 1)
        assertTrue(watch.keepsOn)
        val told = changes
        timer.pass(1)
        assertFalse(watch.keepsOn)
        assertEquals(told + 1, changes, "No state comes because the time is up. The screen is told.")
        assertEquals(0, timer.waiting)
        plays()
        assertTrue(watch.keepsOn)
    }

    @Test
    fun aPageThatIsReadAlongWithTheMusicKeepsItOnByItself() {
        plays()
        watch.follows = true
        assertTrue(watch.keepsOn)
        assertEquals(1, changes)
        timer.pass(3_600_000)
        assertTrue(watch.keepsOn)
        assertFalse(watch.isAlone, "What plays is shown alone in Presentation Mode only.")
        pauses()
        timer.pass(PresentationWatch.LINGERS - 1)
        assertTrue(watch.keepsOn)
        timer.pass(1)
        assertFalse(watch.keepsOn, "Nothing plays that could be read along with.")
        plays()
        assertTrue(watch.keepsOn)
        watch.follows = false
        assertFalse(watch.keepsOn)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aPauseBetweenTwoRecordsStartsTheFiveMinutesAnewEachTime() {
        watch.isOn = true
        repeat(4) {
            plays()
            timer.pass(200_000)
            pauses()
            timer.pass(PresentationWatch.LINGERS - 1)
            assertTrue(watch.keepsOn)
        }
        // A touch is nothing to it: Android counts those itself.
        watch.touched()
        timer.pass(1)
        assertFalse(watch.keepsOn)
    }

    @Test
    fun turnedOffItLetsGoAtOnce() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS)
        assertTrue(watch.isAlone)
        watch.isOn = false
        assertFalse(watch.keepsOn)
        assertFalse(watch.isAlone)
        assertEquals(0, timer.waiting)
    }

    // MARK: What plays, shown alone

    @Test
    fun whatPlaysIsShownAloneOnceTheDeviceWasLeftAloneForFifteenSeconds() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS - 1)
        assertFalse(watch.isAlone)
        val told = changes
        timer.pass(1)
        assertTrue(watch.isAlone)
        assertEquals(told + 1, changes)
        assertEquals(0, timer.waiting, "Nothing more is to come by itself.")
        timer.pass(3_600_000)
        assertTrue(watch.isAlone)
    }

    @Test
    fun aTouchBringsTheRestBackAndTheTimeBeginsAnew() {
        watch.isOn = true
        plays()
        repeat(3) {
            timer.pass(PresentationWatch.WAITS)
            assertTrue(watch.isAlone)
            val told = changes
            watch.touched()
            assertFalse(watch.isAlone)
            assertEquals(told + 1, changes)
            assertTrue(watch.keepsOn)
        }
        // Somebody who goes on touching it has the controls for as long.
        repeat(20) {
            timer.pass(PresentationWatch.WAITS - 1)
            watch.touched()
            assertFalse(watch.isAlone)
        }
    }

    @Test
    fun whereSomebodyMayBeReadingItTakesAMinute() {
        watch.isOn = true
        plays()
        watch.reads = true
        timer.pass(PresentationWatch.WAITS_READING - 1)
        assertFalse(watch.isAlone)
        timer.pass(1)
        assertTrue(watch.isAlone)
        // Back on Now Playing, which is come to by a touch.
        watch.touched()
        watch.reads = false
        timer.pass(PresentationWatch.WAITS)
        assertTrue(watch.isAlone)
    }

    @Test
    fun itBeginsWithTheMusicAndStaysThroughAPause() {
        watch.isOn = true
        pauses()
        timer.pass(3_600_000)
        assertFalse(watch.isAlone, "Whoever has paused is about to do something.")
        // The device was not touched for an hour. The fifteen seconds count from the music all the same: it was begun at another remote.
        plays()
        timer.pass(PresentationWatch.WAITS - 1)
        assertFalse(watch.isAlone)
        timer.pass(1)
        assertTrue(watch.isAlone)
        pauses()
        assertTrue(watch.isAlone)
        timer.pass(PresentationWatch.LINGERS)
        assertTrue(watch.isAlone, "The device puts its screen out over it.")
        assertFalse(watch.keepsOn)
        plays()
        assertTrue(watch.isAlone)
        assertTrue(watch.keepsOn)
    }

    @Test
    fun withoutATrackThereIsNothingToShow() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS)
        assertTrue(watch.isAlone)
        val told = changes
        stops()
        assertFalse(watch.isAlone)
        assertEquals(told + 1, changes)
        timer.pass(1_000)
        plays()
        timer.pass(PresentationWatch.WAITS - 1)
        assertFalse(watch.isAlone)
        timer.pass(1)
        assertTrue(watch.isAlone)
    }

    @Test
    fun whatWaitsForTheListenerIsNotCovered() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS)
        assertTrue(watch.isAlone)
        watch.isHeld = true
        assertFalse(watch.isAlone, "It gives way to what comes.")
        timer.pass(3_600_000)
        assertFalse(watch.isAlone)
        assertTrue(watch.keepsOn)
        watch.isHeld = false
        timer.pass(PresentationWatch.WAITS - 1)
        assertFalse(watch.isAlone)
        timer.pass(1)
        assertTrue(watch.isAlone)
    }

    /** A question of the app's, one of Android's, its list of notices pulled down. Nobody tells of some of those. */
    @Test
    fun whatLiesOverTheScreenIsLookedForAtTheMoment() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS - 1)
        isFree = false
        timer.pass(1)
        assertFalse(watch.isAlone)
        // It has gone by the next look, which comes after the whole time.
        isFree = true
        timer.pass(PresentationWatch.WAITS - 1)
        assertFalse(watch.isAlone)
        timer.pass(1)
        assertTrue(watch.isAlone)
    }

    @Test
    fun theSameToldTwiceMovesNothing() {
        watch.isOn = true
        plays()
        timer.pass(PresentationWatch.WAITS - 1)
        plays()
        watch.isOn = true
        watch.reads = false
        watch.isHeld = false
        timer.pass(1)
        assertTrue(watch.isAlone)
        val told = changes
        plays()
        watch.isOn = true
        assertTrue(watch.isAlone)
        assertEquals(told, changes)
    }

    /** A screen that is told goes over what it shows, and tells then whether somebody may be reading there. */
    @Test
    fun whoeverIsToldMayTellSomethingInTurn() {
        lateinit var telling: PresentationWatch
        telling = PresentationWatch(timer, mayBegin = { true }) { telling.reads = telling.isAlone }
        telling.isOn = true
        telling.music(plays = true, hasTrack = true)
        assertEquals(1, timer.waiting)
        timer.pass(PresentationWatch.WAITS)
        assertTrue(telling.isAlone)
        telling.touched()
        assertFalse(telling.isAlone)
        assertFalse(telling.reads)
        assertEquals(1, timer.waiting, "One look is waited for, and not the one from before as well.")
        timer.pass(PresentationWatch.WAITS)
        assertTrue(telling.isAlone)
    }

    // MARK: What moves about

    @Test
    fun whatPlaysMovesAboutSlowlyAndNotFar() {
        val wide = 1340
        val high = 800
        var before = PresentationWatch.drift(0, wide, high)
        assertEquals(0 to 0, before)
        val across = HashSet<Int>()
        val down = HashSet<Int>()
        // Two hours, a second at a time.
        for (second in 1..7_200L) {
            val now = PresentationWatch.drift(second * 1_000, wide, high)
            assertTrue(abs(now.first - before.first) <= 1 && abs(now.second - before.second) <= 1, "At $second s it goes from $before to $now.")
            across.add(now.first)
            down.add(now.second)
            before = now
        }
        assertEquals((-27..27).toSet(), across)
        assertEquals((-16..16).toSet(), down)
    }
}
