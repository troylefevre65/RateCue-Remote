// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.floor

/**
 * A format in words, in RateCue's form. The format of the playing track comes from the helper as
 * text already. This writes the two the helper gives as numbers, the next track's and the
 * device's, the way RateCue's own menu writes them. It works out no format.
 */
object FormatWords {
    const val DOLBY_ATMOS = "Dolby Atmos"

    /** `44100` reads `44.1 kHz`, and `96000` reads `96 kHz`. */
    fun rate(hertz: Int): String {
        val thousandths = (hertz % 1_000).toString().padStart(3, '0').trimEnd('0')
        return (hertz / 1_000).toString() + (if (thousandths.isEmpty()) "" else ".$thousandths") + " kHz"
    }

    /** A rate with its depth when known: `96 kHz / 24-bit`, or `96 kHz` alone. */
    fun format(rateHz: Int, bitDepth: Int?): String =
        if (bitDepth == null) rate(rateHz) else "${rate(rateHz)} / $bitDepth-bit"

    /**
     * The words after "Up Next:", as RateCue's menu has them. What Music has buffered is given
     * plainly. What Music has only queued is its first choice for the item and not necessarily
     * what it will play, so it carries `≈`.
     */
    fun upNext(next: RemoteState.Upcoming): String? {
        val format = when {
            next.dolbyAtmos -> DOLBY_ATMOS
            next.rateHz != null -> format(next.rateHz, next.bitDepth)
            else -> return null
        }
        return when (next.stage) {
            "prebuffered" -> "$format (buffered)"
            "queued" -> "≈$format (queued)"
            else -> format
        }
    }

    fun device(device: RemoteState.Device): String = format(device.rateHz, device.bitDepth)

    private val formats = Regex("[0-9.]+ kHz( / ($DOLBY_ATMOS|\\S+))?")

    /**
     * The same words with each format in them held together, by spaces and a hyphen that no line
     * is broken at. After an ordinary hyphen a line is broken as it is at a space, and "24-" stood
     * at the end of one with its "bit" on the next.
     */
    fun unbroken(words: String): String = formats.replace(words) { it.value.replace(' ', '\u00A0').replace('-', '\u2011') }

    /** The same for a line that has no room for the whole of one, which then goes on after its stroke and nowhere else. */
    fun parted(words: String): String = unbroken(words).replace("/\u00A0", "/ ")

    /** The words as they can stand, from the way that holds the most of a format together to the one that holds nothing. The first that has room is the one to take. */
    fun ways(words: String): List<String> = listOf(unbroken(words), parted(words), words)

    /**
     * What stands after the format while Music turns the playing track down or up by itself:
     * `↓58%`, or `↑129%`. Null while it does not. [Says.level] has it in words.
     */
    fun level(state: RemoteState): String? = state.turnedTo?.let { (if (it < 100) "↓" else "↑") + "$it%" }

    /**
     * What a screen reader says for the format: the format and how sure it is, as RateCue's menu
     * bar item is read.
     */
    fun spoken(format: RemoteState.Format): String? {
        val text = format.text ?: return null
        val certainty = format.certainty ?: return "$text."
        return "$text. $certainty."
    }

    /** A position or a duration as minutes and seconds: `5:28`, or `1:02:07` past the hour. */
    fun time(seconds: Double): String {
        val whole = if (seconds.isFinite() && seconds > 0) seconds.toLong() else 0L
        val hours = whole / 3_600
        val minutes = whole % 3_600 / 60
        val rest = (whole % 60).toString().padStart(2, '0')
        return if (hours > 0) "$hours:${minutes.toString().padStart(2, '0')}:$rest" else "$minutes:$rest"
    }

    /**
     * The time that is left of a track, with a minus before it. It is of whole seconds, as the time
     * gone is, so that the two add up to the track's length. With no position it is that length, and
     * nothing for a track with none.
     */
    fun timeLeft(at: Double?, duration: Double?): String = when {
        duration == null || duration <= 0 -> ""
        at == null -> time(duration)
        else -> "−" + time((floor(duration) - floor(at)).coerceAtLeast(0.0))
    }

    /**
     * The same as it is said: `5 minutes 28 seconds`, or `1 hour 2 minutes 7 seconds`. Digits with
     * a colon between them are read out as a time of the day.
     */
    fun timeSaid(seconds: Double): String {
        val whole = if (seconds.isFinite() && seconds > 0) seconds.toLong() else 0L
        val parts = listOf(whole / 3_600 to "hour", whole % 3_600 / 60 to "minute", whole % 60 to "second")
        return parts.filter { it.first > 0 }.ifEmpty { parts.takeLast(1) }
            .joinToString(" ") { (count, one) -> if (count == 1L) "1 $one" else "$count ${one}s" }
    }
}
