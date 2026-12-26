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
        // The last three are of phones with Android's display size set to the smallest.
        for (shorterSide in listOf(320, 360, 393, 411, 432, 448, 480, 485, 502)) assertFalse(Arrangement.isTablet(shorterSide), "$shorterSide")
        for (shorterSide in listOf(600, 673, 753, 768, 800, 924)) assertTrue(Arrangement.isTablet(shorterSide), "$shorterSide")
    }

    @Test
    fun aSmallTabletIsOneWithEverythingAStepLarger() {
        // An 8.7-inch one of 800 by 1340 pixels: as it comes, at 240 pixels to the inch, and with Android's display size a step larger.
        for ((shorter, longer) in listOf(601 to 1007, 533 to 893, 516 to 865)) {
            assertTrue(Arrangement.isTablet(shorter), "$shorter")
            val onItsSide = Arrangement.of(longer, shorter)
            assertEquals(Kind.SideBySide, onItsSide.kind, "$longer by $shorter")
            // The picture is beside the words, and is as large as the width lets it be: the library leaves it more.
            assertTrue(onItsSide.playing.sideways)
            assertTrue(onItsSide.library.wide <= longer * 0.42, "$longer by $shorter")
            assertEquals(Kind.OneAtATime, Arrangement.of(shorter, longer).kind, "$shorter by $longer")
        }
        assertEquals(383, Arrangement.of(1007, 601).library.wide)
        assertEquals(360, Arrangement.of(865, 516).library.wide)
        // Two steps larger there is no room for both, and it has a phone's screens.
        assertFalse(Arrangement.isTablet(451))
        assertEquals(Kind.OneAtATime, Arrangement.of(755, 451).kind)
    }

    @Test
    fun theSmallerTabletsHaveThePictureBesideTheWordsAndTheLargerOverThem() {
        // Of 7, 8.7 and 8.8 inches, the last at two scales, and with the system's bars taken off as before Android 15.
        for ((wide, high) in listOf(960 to 600, 1007 to 601, 1024 to 640, 1094 to 684, 1138 to 711, 1138 to 639)) {
            val shared = Arrangement.of(wide, high)
            assertTrue(shared.playing.sideways, "$wide by $high")
            assertFalse(shared.library.sideways, "$wide by $high")
            // The words and the margins take 324 of the width. The picture has the rest.
            assertTrue(shared.playing.wide - 324 >= 270, "$wide by $high")
        }
        // Of 10 inches, one that is four by three, and a phone opened out: a room nearly as high as it is wide, or higher.
        for ((wide, high) in listOf(1280 to 800, 1280 to 728, 1024 to 768, 1024 to 696, 841 to 701)) {
            assertFalse(Arrangement.of(wide, high).playing.sideways, "$wide by $high")
        }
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
        assertEquals(430, Arrangement.of(1024, 696).library.wide)
        assertEquals(365, Arrangement.of(960, 528).library.wide)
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
