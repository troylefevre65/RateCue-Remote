// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.log10
import kotlin.math.roundToInt

/**
 * What it costs a track that Music turns it down.
 *
 * Music brings the tracks of a station to one loudness. One that was mastered louder than that is
 * turned down by the difference, so how far it is turned down says how loud it was mastered. A very
 * loud one is called what it is: a move in the loudness war, which took its dynamics, and turning
 * it down brings none of them back. Turning it down costs bits besides. Every 6 dB are one bit less
 * of the track in what reaches the device, where the device has no more bits than the track.
 *
 * The owner asked for both on Dec 27, 2026, and that the mastering stands before the bits. All of
 * it is worked out of what the helper's state has, and none of it is a format. The apps for Apple's
 * devices have the same rule, and the tests of both read `Protocol/rules/loudness.json`.
 */
object Loudness {
    /** What Music brings a station's tracks to, in LUFS below zero. */
    private const val LEVELLED_TO = 16

    /** From so far down on, in quarters of a decibel, a master is called loud. It was mastered at −9 LUFS then. */
    private const val LOUD_FROM = 28

    /** No master is as loud as a level below this would have it, in percent. Such a level says nothing of the master. */
    private const val LOWEST = 20

    /** What one bit is worth, in decibels. */
    private const val BIT = 6.0206

    /** How many bits of a track reach the device, in tenths of one, and how many it has. */
    data class Kept(val tenths: Int, val of: Int) {
        val text: String get() = "${tenths / 10}.${tenths % 10}"
    }

    /**
     * How far Music turns the playing track down, in quarters of a decibel. Those are its steps, and
     * the state has the level in whole percent, so the nearest step is taken. Null where Music does
     * not turn it down.
     */
    private fun quartersDown(state: RemoteState): Int? = state.turnedTo?.takeIf { it in 1..99 }?.let { (80 * log10(100.0 / it)).roundToInt() }

    /** How loud a track of the loudness war was mastered, in whole LUFS, without the minus they all have. Null for any other track. */
    fun master(state: RemoteState): Int? {
        val quarters = quartersDown(state) ?: return null
        if (quarters < LOUD_FROM || (state.turnedTo ?: 0) < LOWEST) return null
        return (LEVELLED_TO - quarters / 4.0).roundToInt()
    }

    /**
     * What is left of the track's bits at the device, where that is fewer than it has. Null where one
     * of the numbers is not known. A lossy track and one in Dolby Atmos have no bits of their own.
     * A device that differs is said by itself, and Music's own volume takes more off than is known.
     */
    fun kept(state: RemoteState): Kept? {
        val quarters = quartersDown(state) ?: return null
        val format = state.format
        val bits = format.bitDepth?.takeIf { format.available && !format.lossy && !format.dolbyAtmos } ?: return null
        val device = state.device?.takeIf { it.match == DeviceMatch.Matches || it.match == DeviceMatch.OnPurpose }?.bitDepth ?: return null
        if (state.music.volume != 100) return null
        val tenths = ((device - quarters / 4.0 / BIT) * 10).roundToInt()
        return Kept(tenths, bits).takeIf { tenths < bits * 10 }
    }

    /** The line under the format, seen without a tap. [Says.level] has it in more words. Null where there is nothing to call out. */
    fun callOut(state: RemoteState): String? {
        val master = master(state)?.let { "Loudness war: −$it LUFS" }
        val kept = kept(state)?.let { "${it.text} of ${it.of} bits" }
        return when {
            master != null && kept != null -> "$master · $kept"
            kept != null -> "$kept get through"
            else -> master
        }
    }

    private val together = Regex("−\\d+ LUFS( ·)?|[0-9.]+ of (its )?\\d+ bits|\\d+ dB")

    /** That line, or the words of [Says.level], as they can stand in more than one line: each number held together with what it is of, and then broken at any space. */
    fun ways(words: String): List<String> = listOf(together.replace(words) { it.value.replace(' ', '\u00A0') }, words)
}
