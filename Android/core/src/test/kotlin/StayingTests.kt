// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Which line of a list stays where it is while others come in among them, and which tap on one counts then. A letter is a line. */
class StayingTests {
    private fun lines(text: String): List<Any> = text.split(' ')

    private fun stays(before: String, now: String, shown: IntRange) = Staying.line(lines(before), lines(now), shown)

    @Test
    fun theFirstLineOnShowStaysWhereOthersCameInOverIt() {
        assertEquals(Staying.Line(2, 4), stays("a b c d e f", "a x b y c d e f", 2..4))
        assertEquals(Staying.Line(2, 2), stays("a b c d e f", "a b c d x e f", 2..4), "What came in under it moves nothing over it.")
        assertEquals(Staying.Line(2, 1), stays("a b c d e f", "a c d e f", 2..4), "One over it has gone.")
    }

    @Test
    fun aCleanEditionThatWentToTheEndIsNotFollowed() {
        // The original has taken the place of the clean edition, which was the first line on show.
        assertEquals(Staying.Line(3, 3), stays("a b c d e f", "a b C d e f c", 2..4))
        // Two came in over them as well.
        assertEquals(Staying.Line(3, 5), stays("a b c d e f", "x y a b C d e f c", 2..4))
        // It was the only line on show.
        assertEquals(Staying.Line(2, 6), stays("a b c d e f", "a b C d e f c", 2..2))
    }

    @Test
    fun whereNoLineOnShowIsLeftNoneStays() {
        assertNull(stays("a b c", "x y z", 0..2))
        assertNull(stays("a b c", "a b c", IntRange.EMPTY))
        assertNull(Staying.line(emptyList(), lines("a b"), 0..3))
        // The list was drawn with more lines than it has now.
        assertEquals(Staying.Line(1, 0), stays("a b", "b", 1..6))
    }

    @Test
    fun aLineThatIsThereTwiceIsTakenForTheNearest() {
        assertEquals(Staying.Line(4, 5), stays("a b c d a e", "x a b c d a e", 4..5))
    }

    @Test
    fun aTapThatMayHaveBegunOnAnotherLineDoesNothing() {
        val taps = TapWatch(lasts = 464)
        assertTrue(taps.meant(1, "b", at = 1_000))
        // The original comes in over the second line, and the first stays the first.
        taps.changed(from = lines("a b c"), at = 1_000)
        assertFalse(taps.meant(1, "B", at = 1_000))
        assertFalse(taps.meant(2, "b", at = 1_463), "The finger may have come down on the line that was third.")
        assertFalse(taps.meant(3, "c", at = 1_200), "There was no fourth line.")
        assertTrue(taps.meant(0, "a", at = 1_001), "This one was there before, at the same place.")
        // By now a tap has begun after the change.
        assertTrue(taps.meant(1, "B", at = 1_464))
        assertTrue(taps.meant(2, "b", at = 1_464))
    }

    @Test
    fun aTapMayHaveBegunBeforeEachOfTwoChanges() {
        val taps = TapWatch(lasts = 464)
        taps.changed(from = lines("a b"), at = 1_000)
        taps.changed(from = lines("x y"), at = 1_300)
        // The line on show before the second change is there again, but not the one before the first.
        assertFalse(taps.meant(0, "x", at = 1_400))
        assertTrue(taps.meant(0, "x", at = 1_464))
        assertFalse(taps.meant(1, "b", at = 1_763))
        assertTrue(taps.meant(1, "b", at = 1_764))
    }
}
