// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * The color behind Now Playing, taken from the playing track's picture: what the picture is on
 * the whole, made deep enough for the dark look or pale enough for the light one that the words
 * over it read as they do over the plain ground.
 *
 * Colors are whole numbers of the form 0xAARRGGBB, as the phone has them.
 */
object Backdrop {
    /** The dark look's color is no lighter than this. Its dim words then stand off it as 4.5 to 1 or more. */
    const val DEEPEST_LIGHT = 0.045

    /** The light look's color is no darker than this, for the same reason. */
    const val PALEST_DARK = 0.65

    /**
     * The color for a picture, from some of its points. Null for a picture with nothing to see:
     * no points, or all of them clear. Points that are more than half clear are passed over.
     */
    fun tint(points: IntArray, light: Boolean): Int? {
        var red = 0.0
        var green = 0.0
        var blue = 0.0
        var counted = 0
        for (point in points) {
            if (point ushr 24 < 128) continue
            red += linear(point shr 16 and 0xFF)
            green += linear(point shr 8 and 0xFF)
            blue += linear(point and 0xFF)
            counted += 1
        }
        if (counted == 0) return null
        red /= counted
        green /= counted
        blue /= counted

        val lightness = lightness(red, green, blue)
        if (light) {
            // Mixed with white until it is pale enough.
            if (lightness < PALEST_DARK) {
                val white = (PALEST_DARK - lightness) / (1.0 - lightness)
                red += (1.0 - red) * white
                green += (1.0 - green) * white
                blue += (1.0 - blue) * white
            }
        } else if (lightness > DEEPEST_LIGHT) {
            // Made deeper with its hue kept.
            val by = DEEPEST_LIGHT / lightness
            red *= by
            green *= by
            blue *= by
        }
        return (0xFF shl 24) or (shown(red) shl 16) or (shown(green) shl 8) or shown(blue)
    }

    /** How light a color is to the eye, from 0 for black to 1 for white. */
    fun lightness(color: Int): Double =
        lightness(linear(color shr 16 and 0xFF), linear(color shr 8 and 0xFF), linear(color and 0xFF))

    /** A color part of the way from one to another: 0 gives the first, 1 the second. */
    fun between(from: Int, to: Int, part: Double): Int {
        val share = part.coerceIn(0.0, 1.0)
        fun mixed(shift: Int): Int {
            val a = from shr shift and 0xFF
            val b = to shr shift and 0xFF
            return (a + (b - a) * share).roundToInt().coerceIn(0, 255)
        }
        return (mixed(24) shl 24) or (mixed(16) shl 16) or (mixed(8) shl 8) or mixed(0)
    }

    private fun lightness(red: Double, green: Double, blue: Double): Double = 0.2126 * red + 0.7152 * green + 0.0722 * blue

    /** A part of a color as the light it stands for, from 0 to 1. */
    private fun linear(part: Int): Double {
        val share = part / 255.0
        return if (share <= 0.04045) share / 12.92 else ((share + 0.055) / 1.055).pow(2.4)
    }

    /** The other way: the light as the part of a color that shows it. */
    private fun shown(light: Double): Int {
        val share = light.coerceIn(0.0, 1.0)
        val part = if (share <= 0.0031308) share * 12.92 else 1.055 * share.pow(1 / 2.4) - 0.055
        return (part * 255).roundToInt().coerceIn(0, 255)
    }
}
