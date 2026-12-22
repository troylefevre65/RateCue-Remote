// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The protocol's times: ISO 8601 in UTC, with or without a fraction of a second.
 *
 * Read by hand, because the oldest Android this app runs on has no `java.time`.
 */
object Stamp {
    private val form = Regex("""(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(?:\.(\d{1,9}))?Z""")

    /** Milliseconds since 1970 in UTC, or null when `text` is not a time in the protocol's form. */
    fun millis(text: String?): Long? {
        val match = form.matchEntire(text ?: return null) ?: return null
        val parts = match.groupValues
        val year = parts[1].toInt()
        val month = parts[2].toInt()
        val day = parts[3].toInt()
        val hour = parts[4].toInt()
        val minute = parts[5].toInt()
        val second = parts[6].toInt()
        if (month !in 1..12 || day !in 1..31 || hour > 23 || minute > 59 || second > 60) return null
        val fraction = parts[7]
        val thousandths = if (fraction.isEmpty()) 0 else fraction.padEnd(3, '0').substring(0, 3).toInt()

        // Days since 1970-01-01, counted in 400-year eras that begin on March 1.
        val shifted = if (month <= 2) year - 1 else year
        val era = shifted / 400
        val yearOfEra = shifted - era * 400
        val dayOfYear = (153 * (month + (if (month > 2) -3 else 9)) + 2) / 5 + day - 1
        val dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        val days = era * 146_097L + dayOfEra - 719_468L
        return ((days * 24 + hour) * 60 + minute) * 60_000L + second * 1_000L + thousandths
    }
}
