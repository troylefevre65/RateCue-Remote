// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import org.ratecue.remote.core.Arrangement.Kind
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** How the library and Now Playing share a tablet's window. Each size is one a device gives, in dp. */
class ArrangementTests {
    @Test
    fun aPhoneIsNoTablet() {
        for (shorterSide in listOf(320, 360, 393, 411, 432, 480)) assertFalse(Arrangement.isTablet(shorterSide), "$shorterSide")
        for (shorterSide in listOf(600, 673, 753, 768, 800, 924)) assertTrue(Arrangement.isTablet(shorterSide), "$shorterSide")
    }

    @Test
    fun aTabletOnItsSideHasTheTwoSideBySide() {
        // A 10-inch tablet, before Android 15 without the system's bars and from it with them.
        for (high in listOf(728, 800)) {
            val shared = Arrangement.of(1280, high)
            assertEquals(Kind.SideBySide, shared.kind)
            assertEquals(520, shared.library.wide)
            assertEquals(760, shared.playing.wide)
            assertFalse(shared.library.sideways)
            // Its Now Playing is nearly square, and has the height for the picture over the words.
            assertFalse(shared.playing.sideways)
        }
        // One of 9 inches that is four by three, and one of 7 inches.
        assertEquals(Kind.SideBySide, Arrangement.of(1024, 696).kind)
        assertEquals(Kind.SideBySide, Arrangement.of(960, 528).kind)
        assertEquals(403, Arrangement.of(960, 528).library.wide)
        // The smaller one has too little height for that, and has the picture beside the words.
        assertFalse(Arrangement.of(1024, 696).playing.sideways)
        assertTrue(Arrangement.of(960, 528).playing.sideways)
        // A phone that folds, opened out and on its side.
        assertEquals(Kind.SideBySide, Arrangement.of(841, 701).kind)
    }

    @Test
    fun aLargeTabletHeldUprightHasTheLibraryOverNowPlaying() {
        for ((wide, high) in listOf(800 to 1280, 800 to 1208, 768 to 952, 753 to 1205, 924 to 1480)) {
            val shared = Arrangement.of(wide, high)
            assertEquals(Kind.OneOverTheOther, shared.kind, "$wide by $high")
            assertEquals(wide, shared.library.wide)
            assertEquals(wide, shared.playing.wide)
            // The picture is beside the words there, as with a phone on its side, and the library has the larger part.
            assertTrue(shared.playing.sideways)
            assertFalse(shared.library.sideways)
            assertTrue(shared.library.high > shared.playing.high, "$wide by $high")
        }
    }

    @Test
    fun aWindowTooSmallForBothHasOneAtATime() {
        // A 7-inch tablet held upright, half of a 10-inch one's screen, a phone that folds held upright, and folded.
        for ((wide, high) in listOf(600 to 888, 640 to 800, 701 to 841, 373 to 841)) {
            val shared = Arrangement.of(wide, high)
            assertEquals(Kind.OneAtATime, shared.kind, "$wide by $high")
            assertEquals(Arrangement.Room(wide, high), shared.library)
            assertEquals(Arrangement.Room(wide, high), shared.playing)
        }
        // A phone on its side is wide enough for both and too low.
        assertEquals(Kind.OneAtATime, Arrangement.of(915, 412).kind)
    }

    @Test
    fun wherePlaceIsSharedEachOfTheTwoHasAPhonesWidthAtLeast() {
        for (wide in 320..1600 step 8) {
            for (high in 320..1600 step 8) {
                val shared = Arrangement.of(wide, high)
                if (shared.kind == Kind.OneAtATime) continue
                assertTrue(shared.library.wide >= 360 && shared.playing.wide >= 360, "$wide by $high")
                assertTrue(shared.library.high >= 480 && shared.playing.high >= 320, "$wide by $high")
                // Nothing is given out twice.
                if (shared.kind == Kind.SideBySide) {
                    assertEquals(wide, shared.library.wide + shared.playing.wide)
                } else {
                    assertEquals(high, shared.library.high + shared.playing.high + Arrangement.TOP)
                }
            }
        }
    }
}
