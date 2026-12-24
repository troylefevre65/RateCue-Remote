// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class BackdropTests {
    private val red = 0xFFC82828.toInt()
    private val white = 0xFFFFFFFF.toInt()
    private val black = 0xFF000000.toInt()

    /** The dim words of each look, which have to be read over the color. */
    private val dimOnDark = 0xFFA3ACB8.toInt()
    private val dimOnLight = 0xFF525C68.toInt()

    private fun contrast(one: Int, other: Int): Double {
        val a = Backdrop.lightness(one)
        val b = Backdrop.lightness(other)
        return (maxOf(a, b) + 0.05) / (minOf(a, b) + 0.05)
    }

    @Test
    fun aPictureGivesADeepColorOfItsOwnHueInTheDarkLook() {
        val tint = assertNotNull(Backdrop.tint(IntArray(16) { red }, light = false))
        assertTrue(Backdrop.lightness(tint) <= Backdrop.DEEPEST_LIGHT + 0.005, "as light as ${Backdrop.lightness(tint)}")
        assertTrue((tint shr 16 and 0xFF) > (tint shr 8 and 0xFF) * 2, "its red leads")
        assertTrue(contrast(tint, dimOnDark) >= 4.5, "the dim words stand off it as ${contrast(tint, dimOnDark)}")
    }

    @Test
    fun aPictureGivesAPaleColorOfItsOwnHueInTheLightLook() {
        val tint = assertNotNull(Backdrop.tint(IntArray(16) { red }, light = true))
        assertTrue(Backdrop.lightness(tint) >= Backdrop.PALEST_DARK - 0.005, "as dark as ${Backdrop.lightness(tint)}")
        assertTrue((tint shr 16 and 0xFF) > (tint shr 8 and 0xFF), "its red leads")
        assertTrue(contrast(tint, dimOnLight) >= 4.5, "the dim words stand off it as ${contrast(tint, dimOnLight)}")
    }

    @Test
    fun theBrightestPictureAndTheDarkestAreKeptReadableInBothLooks() {
        for (picture in listOf(white, black, 0xFFFFFF00.toInt(), 0xFF0000FF.toInt(), 0xFF808080.toInt())) {
            val deep = assertNotNull(Backdrop.tint(intArrayOf(picture), light = false))
            assertTrue(contrast(deep, dimOnDark) >= 4.5, "dark look, picture ${picture.toUInt().toString(16)}")
            val pale = assertNotNull(Backdrop.tint(intArrayOf(picture), light = true))
            assertTrue(contrast(pale, dimOnLight) >= 4.5, "light look, picture ${picture.toUInt().toString(16)}")
        }
    }

    @Test
    fun aDarkPictureIsLeftAsDarkAsItIsAndAGreyOneStaysGrey() {
        val dark = 0xFF101418.toInt()
        assertEquals(dark, Backdrop.tint(intArrayOf(dark, dark), light = false))
        val grey = assertNotNull(Backdrop.tint(intArrayOf(0xFF808080.toInt()), light = false))
        assertEquals(grey shr 16 and 0xFF, grey shr 8 and 0xFF)
        assertEquals(grey shr 8 and 0xFF, grey and 0xFF)
    }

    @Test
    fun aPictureWithNothingToSeeGivesNoColor() {
        assertNull(Backdrop.tint(IntArray(0), light = false))
        // Clear points are passed over, and with nothing else there is no color.
        assertNull(Backdrop.tint(intArrayOf(0x00FF0000, 0x40FF0000), light = true))
        val tint = assertNotNull(Backdrop.tint(intArrayOf(0x00FFFFFF, red), light = false))
        assertTrue((tint shr 16 and 0xFF) > (tint and 0xFF) * 2, "the clear white point is not counted")
    }

    @Test
    fun aColorBetweenTwoIsTheFirstAtNoneAndTheSecondAtAll() {
        assertEquals(black, Backdrop.between(black, white, 0.0))
        assertEquals(white, Backdrop.between(black, white, 1.0))
        assertEquals(0xFF808080.toInt(), Backdrop.between(black, white, 0.5))
        assertEquals(white, Backdrop.between(black, white, 7.0))
    }

    @Test
    fun musicsRepeatGoesRoundFromNothingToEverythingToTheOneTrack() {
        assertEquals(MusicRepeat.All, MusicRepeat.Off.next)
        assertEquals(MusicRepeat.One, MusicRepeat.All.next)
        assertEquals(MusicRepeat.Off, MusicRepeat.One.next)
    }
}
