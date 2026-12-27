// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals

/** A page of which 300 are seen, with 20 at each end where it fades out. */
class InSightTests {
    private fun at(now: Int, top: Int, bottom: Int, long: Int = 500): Int = InSight.at(now, long, room = 300, edge = 20, top, bottom)

    @Test
    fun aPageDoesNotMoveForWhatIsInSight() {
        assertEquals(0, at(now = 0, top = 100, bottom = 200))
        assertEquals(50, at(now = 50, top = 100, bottom = 200))
        // A page that has room for all of itself has no other place.
        assertEquals(0, at(now = 0, top = 180, bottom = 280, long = 280))
    }

    @Test
    fun itMovesAsLittleAsWillDoAndClearOfWhereItFadesOut() {
        assertEquals(120, at(now = 0, top = 300, bottom = 400))
        assertEquals(80, at(now = 200, top = 100, bottom = 200))
    }

    @Test
    fun atThePagesOwnEndsNothingFadesOut() {
        assertEquals(200, at(now = 0, top = 400, bottom = 500))
        assertEquals(200, at(now = 0, top = 390, bottom = 490))
        assertEquals(0, at(now = 200, top = 0, bottom = 100))
        assertEquals(0, at(now = 200, top = 10, bottom = 100))
    }

    @Test
    fun ofWhatIsHigherThanTheRoomTheBeginningIsShown() {
        assertEquals(80, at(now = 0, top = 100, bottom = 480))
        assertEquals(80, at(now = 200, top = 100, bottom = 480))
    }
}
