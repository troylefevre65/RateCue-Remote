// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.abs
import kotlin.math.log10
import kotlin.math.roundToInt

/**
 * How the playing track was mastered, and what is left of its bits where Music turns it down.
 *
 * The owner asked for both on Dec 27, 2026, after a track that Music turned down to 32%: the apps
 * are to call out the loudness war, and what it costs. A track that is mastered well is worth more
 * to them than samples and bits, so the mastering stands first, and a good one is called out too.
 *
 * **The master.** How loud a track is and how high its peaks go is in Music's log, and RateCue
 * reads it there. A very loud one is of the loudness war, which took its dynamics, and turning it
 * down brings none of them back. A RateCue up to 0.11.3 does not say it. Then what Music turns the
 * track down to tells of the loudest ones: Music brings the tracks of a station to one loudness, so
 * one that it turns down by 10 dB was mastered 10 dB above that.
 *
 * **The bits.** Turned down, every sample is multiplied, and what comes of it has to fit the
 * device's bits. Every 6 dB cost one, counted from the device's. A device that has more of them than
 * the track has room for that. This is arithmetic: nobody has measured what reaches a device.
 *
 * All of it is worked out of numbers in the helper's state, and none of it is a format. The apps for
 * Apple's devices have the same rule, and the tests of both read `Protocol/rules/loudness.json`.
 */
object Loudness {
    /** From this loudness on, in LUFS, a master is of the loudness war. */
    private const val WAR_FROM = -9.0

    /** What Music brings a station's tracks to, in LUFS. */
    private const val STATION = -16.0

    /** No master is louder than this. A level that would have it so says nothing of the master. */
    private const val LOUDEST = -2.0

    /**
     * How far the peaks of a dynamic master stand above its loudness at least, and above its loudest
     * passage, in tenths of a decibel. The first alone would praise a track that is squeezed flat
     * wherever it is loud, and has some quiet passages.
     */
    private const val DYNAMIC_FROM = 140
    private const val DYNAMIC_IN_ITS_LOUDEST_FROM = 80

    /** What one bit is worth, in decibels. */
    private val bit = 20 * log10(2.0)

    /**
     * How far a track's peaks stand above its loudness, and above that of its loudest passage where
     * it is known, in tenths of a decibel. A passage as loud as the peaks are high has nothing for
     * the second, and zero stands there.
     */
    data class Peaks(val above: Int, val aboveLoudest: Int?)

    /** How many bits of a track reach the device, in tenths of one, and how many it has. */
    data class Kept(val tenths: Int, val of: Int) {
        val text: String get() = written(tenths)
    }

    /** A number in tenths. A half goes away from zero, and by itself Kotlin has it go up, which is another way for a number below zero. */
    fun tenths(number: Double): Int = (abs(number) * 10).roundToInt().let { if (number < 0) -it else it }

    /** Tenths as they are written, with a minus that is as wide as a figure. */
    fun written(tenths: Int): String = (if (tenths < 0) "−" else "") + "${abs(tenths) / 10}.${abs(tenths) % 10}"

    /** A loudness in whole LUFS, without the minus they all have. */
    private fun whole(loudness: Double): Int = (-loudness).roundToInt()

    /**
     * By how many decibels Music turns the playing track down. Its steps are a quarter of one, and
     * the state has the level in whole percent, so the nearest step is taken. Null where Music does
     * not turn it down.
     */
    private fun down(state: RemoteState): Double? = state.turnedTo?.takeIf { it in 1..99 }?.let { (80 * log10(100.0 / it)).roundToInt() / 4.0 }

    /** How loud a track of the loudness war was mastered: 6 for −6 LUFS. Null for any other track, and where nobody knows. */
    fun war(state: RemoteState): Int? {
        state.mastered?.let { return if (it.loudness >= WAR_FROM) whole(it.loudness) else null }
        val told = STATION + (down(state) ?: return null)
        return if (told in WAR_FROM..LOUDEST) whole(told) else null
    }

    /** Null where nobody says how high the peaks go. */
    fun peaks(state: RemoteState): Peaks? {
        val master = state.mastered ?: return null
        val peak = master.truePeak?.takeIf { it > master.loudness } ?: return null
        return Peaks(tenths(peak - master.loudness), master.loudestPassage?.let { tenths(peak - it).coerceAtLeast(0) })
    }

    /** How loud a dynamic master is: 16 for −16 LUFS. Null for any other track, and where nobody knows. */
    private fun dynamic(state: RemoteState): Int? {
        val master = state.mastered?.takeIf { war(state) == null } ?: return null
        val peaks = peaks(state) ?: return null
        if (peaks.above < DYNAMIC_FROM || (peaks.aboveLoudest ?: DYNAMIC_IN_ITS_LOUDEST_FROM) < DYNAMIC_IN_ITS_LOUDEST_FROM) return null
        return whole(master.loudness)
    }

    /**
     * What is left of the track's bits at the device, where that is fewer than it has. Null where one
     * of the numbers is not known. A lossy track and one in Dolby Atmos have no bits of their own.
     * A device that differs is said by itself, and Music's own volume takes more off than is known.
     */
    fun kept(state: RemoteState): Kept? {
        val down = down(state) ?: return null
        val format = state.format
        val bits = format.bitDepth?.takeIf { format.available && !format.lossy && !format.dolbyAtmos } ?: return null
        val device = state.device?.takeIf { it.match == DeviceMatch.Matches || it.match == DeviceMatch.OnPurpose }?.bitDepth ?: return null
        if (state.music.volume != 100) return null
        val tenths = tenths(device - down / bit)
        return Kept(tenths, bits).takeIf { tenths in 1 until bits * 10 }
    }

    /**
     * The line under the format, seen without a tap: how the track was mastered, where that is to be
     * called out, and after it the bits. [Says.level] has it in more words. Null where there is neither.
     */
    fun callOut(state: RemoteState): String? {
        val master = war(state)?.let { "Loudness war: −$it LUFS" } ?: dynamic(state)?.let { "Dynamic master: −$it LUFS" }
        val kept = kept(state)?.let { "${it.text} of ${it.of} bits" }
        return when {
            master != null && kept != null -> "$master · $kept"
            kept != null -> "$kept get through"
            else -> master
        }
    }

    /** True where that line tells of a dynamic master. It is good news, and has another color than what is lost. */
    fun praises(state: RemoteState): Boolean = dynamic(state) != null

    /** True where what is said tells of what the track lost, to the loudness war or to Music, which turns it down or up. A dynamic master is praised all the same. */
    fun warns(state: RemoteState): Boolean = !praises(state) && (war(state) != null || state.turnedTo != null)

    private val together = Regex("−[0-9.]+ LUFS( ·)?|[0-9.]+ of (its )?\\d+ bits|[0-9.]+ dB")

    /** That line, or the words of [Says.level], as they can stand in more than one line: each number held together with what it is of, and then broken at any space. */
    fun ways(words: String): List<String> = listOf(together.replace(words) { it.value.replace(' ', '\u00A0') }, words)
}
