// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The position between the finger that let it go and the state that has it. */
class SeekTests {
    private val watch = SeekWatch()

    @Test
    fun thePlaceWhereItWasLetGoIsShownUntilTheStateHasIt() {
        assertEquals(12.0, watch.shown(12.0, "track-1", 0))
        val turn = watch.letGo(180.0, "track-1", 1_000)
        assertEquals(180.0, watch.shown(12.0, "track-1", 1_000))
        watch.answered(turn, taken = true, now = 1_080)
        // Music goes on with its old position for a moment, and the helper's first look has that.
        assertEquals(180.0, watch.shown(12.5, "track-1", 1_500))
        // The next has the new one, from where the track has played on.
        assertEquals(180.4, watch.shown(180.4, "track-1", 1_520))
        assertEquals(181.0, watch.shown(181.0, "track-1", 2_100))
        // Nothing is held any more, wherever a person at the Mac puts it.
        assertEquals(30.0, watch.shown(30.0, "track-1", 2_200))
    }

    @Test
    fun aRefusalAndALostAnswerShowWhereTheTrackIs() {
        watch.answered(watch.letGo(180.0, "track-1", 0), taken = false, now = 300)
        assertEquals(12.3, watch.shown(12.3, "track-1", 300))
    }

    @Test
    fun anotherTrackIsShownWhereItIs() {
        val turn = watch.letGo(320.0, "track-1", 0)
        assertEquals(0.2, watch.shown(0.2, "track-2", 400))
        // The answer to the asking before it holds nothing up in the new one, nor in the first when it is back.
        watch.answered(turn, taken = true, now = 500)
        assertEquals(0.4, watch.shown(0.4, "track-2", 600))
        assertEquals(12.0, watch.shown(12.0, "track-1", 700))
    }

    /**
     * What Music did at the Hi-Fi Mac on Dec 25, 2026: at the end of a track it begins the next one,
     * and after the last one there is none. The states come within about a second.
     */
    @Test
    fun atTheFarEndTheTrackThatComesIsShownFromItsBeginning() {
        watch.answered(watch.letGo(324.0, "track-1", 0), taken = true, now = 60)
        assertEquals(324.0, watch.shown(13.0, "track-1", 500))
        assertEquals(0.1, watch.shown(0.1, "track-2", 860))
        // After the last one a state has that track at its very end first, and the next has no track.
        watch.answered(watch.letGo(260.0, "track-7", 10_000), taken = true, now = 10_060)
        assertEquals(260.0, watch.shown(260.0, "track-7", 10_900))
        assertNull(watch.shown(null, null, 11_000))
        // The same without the state between them.
        watch.answered(watch.letGo(260.0, "track-7", 20_000), taken = true, now = 20_060)
        assertNull(watch.shown(null, null, 20_900))
    }

    @Test
    fun aMusicThatWentSomewhereElseIsShownThereAfterTwoSeconds() {
        val turn = watch.letGo(180.0, "track-1", 0)
        // Without an answer it is held for as long as the session waits for one.
        assertEquals(180.0, watch.shown(20.0, "track-1", 9_000))
        watch.answered(turn, taken = true, now = 9_000)
        assertEquals(180.0, watch.shown(22.0, "track-1", 9_000 + SeekWatch.WAITS - 1))
        assertEquals(24.0, watch.shown(24.0, "track-1", 9_000 + SeekWatch.WAITS))
    }

    @Test
    fun theSecondOfTwoCounts() {
        val first = watch.letGo(180.0, "track-1", 0)
        val second = watch.letGo(60.0, "track-1", 400)
        // The state has the first by now, and the first is refused or answered: the second is shown all the same.
        assertEquals(60.0, watch.shown(180.2, "track-1", 500))
        watch.answered(first, taken = false, now = 600)
        assertEquals(60.0, watch.shown(180.3, "track-1", 700))
        watch.answered(second, taken = true, now = 800)
        assertEquals(60.0, watch.shown(180.4, "track-1", 900))
        assertEquals(60.6, watch.shown(60.6, "track-1", 1_000))
    }

    @Test
    fun aStateWithoutAPositionEndsNothingBeforeItsTime() {
        val turn = watch.letGo(180.0, "track-1", 0)
        watch.answered(turn, taken = true, now = 100)
        assertEquals(180.0, watch.shown(null, "track-1", 200))
        assertNull(watch.shown(null, "track-1", 100 + SeekWatch.WAITS))
    }
}
