// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.standin.MadeUpClock
import kotlin.test.Test
import kotlin.test.assertEquals

/** The stand-in's clock. What a remote shows after a Mac's clock was set back, or while it runs slow, is looked at by it. */
class MadeUpClockTests {
    private var timeOfDay = 5_000_000L
    private var running = 700.0
    private val clock = MadeUpClock({ timeOfDay }, { running })

    private fun pass(millis: Long) {
        timeOfDay += millis
        running += millis
    }

    @Test
    fun itIsThisComputersUntilACommandSaysOtherwise() {
        pass(1_000)
        assertEquals(5_001_000, clock())
        timeOfDay -= 1_585
        assertEquals(4_999_415, clock())
    }

    @Test
    fun oneThatWasSetBackGoesOnFromThereWhateverThisComputersDoes() {
        clock.setBack(1.0)
        assertEquals(4_999_000, clock())
        pass(10_000)
        timeOfDay -= 1_585
        assertEquals(5_009_000, clock())
        clock.beThisComputers()
        assertEquals(5_008_415, clock())
    }

    @Test
    fun itLosesWhatItIsToldToAndStillDoesOnceItWasSetBack() {
        clock.lose(50)
        pass(86_400_000)
        assertEquals(91_395_680, clock(), "4.32 seconds in a day")
        clock.setBack(1.0)
        pass(10_000_000)
        assertEquals(101_394_180, clock(), "a second at once, and half a second more")
    }
}
