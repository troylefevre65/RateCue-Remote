// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

/**
 * The words of a track, line by line, as the reply to `lyrics` gives them.
 *
 * Every line has the time at which it is begun, or none has. A line with a time and no words is a
 * stretch with no singing.
 */
data class Lyrics(
    /** Empty where no words are known for the track. */
    val lines: List<Line>,
    /** Whom the words are from, as it is to stand beside them. Null where nobody is to be named. */
    val credit: String? = null,
    /** Who had them, for a program to read, as `lrclib`. Null where the helper did not say. */
    val from: String? = null,
    /** True where whoever had them says that nothing is sung in the track. There are no lines then. */
    val nothingSung: Boolean = false,
) {
    /** One line, and where in the track it is begun, in seconds. That is null for words without times. */
    data class Line(val at: Double?, val text: String)

    companion object {
        /** Null when the answer has no list of lines. What is no line is left out of it. */
        fun read(fields: JsonObject): Lyrics? {
            val sent = fields.list("lines") ?: return null
            val lines = sent.mapNotNull { it as? JsonObject }.mapNotNull { line ->
                line.text("text")?.let { Line(line.number("at")?.takeIf { at -> at >= 0 }, it.trim()) }
            }
            return Lyrics(
                lines = lines,
                credit = fields.text("credit")?.trim()?.ifEmpty { null },
                from = fields.text("from")?.trim()?.ifEmpty { null },
                nothingSung = fields.flag("instrumental") == true,
            )
        }
    }
}

/**
 * The words as a page shows them, one row under the other, and which row is sung at a time. The app
 * for the Apple TV has the same rules.
 */
class LyricsSheet private constructor(
    val rows: List<Row>,
    /** True where the rows have times, so that one of them is the one that is sung. */
    val isTimed: Boolean,
    /** Whom the words are from, where somebody is to be named. */
    val credit: String?,
    /** Who had them, for the program to read, as `lrclib`. Null where the helper did not say. */
    val from: String?,
) {
    /**
     * True for words that LRCLIB had. They belong to their writers and publishers, and the page says that after the last of them.
     * It is no row of the words.
     */
    val saysWhoseTheyAre: Boolean get() = from == LRCLIB

    /**
     * One row, and where in the track it is begun, in seconds, which is null for words without
     * times. The text is empty for a stretch with no singing, and for the room between two verses
     * of words without times.
     */
    data class Row(val at: Double?, val text: String)

    /**
     * The place of the row that is sung at this position in the track. Where two are begun at once
     * it is the first of them, so that both are read from there down. Null before the first row, and
     * for words without times.
     */
    fun rowAt(position: Double): Int? {
        if (!isTimed) return null
        val last = rows.lastOrNull { begins(it) <= position + AHEAD } ?: return null
        return rows.indexOfFirst { it.at == last.at }
    }

    /** How long after this position the next row is sung, in seconds. Null where none comes any more. */
    fun nextAfter(position: Double): Double? = rows.takeIf { isTimed }?.map { begins(it) - AHEAD - position }?.firstOrNull { it > 0 }

    /**
     * True for the row that is sung, which is the one at the place `sung`, and for another that is
     * begun with it. A place that is from another track's words, where these have no row, is none.
     */
    fun isSung(place: Int, sung: Int?): Boolean {
        val at = sung?.let(rows::getOrNull)?.at
        return isTimed && at != null && rows.getOrNull(place)?.at == at
    }

    override fun equals(other: Any?): Boolean = other is LyricsSheet && rows == other.rows && isTimed == other.isTimed && credit == other.credit && from == other.from

    override fun hashCode(): Int = rows.hashCode()

    companion object {
        /** How long a stretch with no singing has to be for a row of its own, in seconds. */
        const val RESTS_FROM = 5.0

        private const val LRCLIB = "lrclib"

        /** How long before its time a row comes to its place, in seconds: about half of what it takes to get there. */
        const val AHEAD = 0.2

        /**
         * Null where there are no words to show.
         *
         * Words of which some lines have a time are shown by their times, and the lines without one
         * are left out: they are what stands between, such as an empty line. A stretch with no
         * singing has a row of its own where it is [RESTS_FROM] long, the one before the first line
         * too, so that it is seen that something comes. A shorter one has none, and the line before
         * it goes on.
         */
        fun of(lyrics: Lyrics): LyricsSheet? {
            val timed = lyrics.lines.filter { it.at != null }
            val isTimed = timed.any { it.text.isNotEmpty() }
            val rows = if (isTimed) timed(timed) else plain(lyrics.lines)
            if (rows.all { it.text.isEmpty() }) return null
            return LyricsSheet(rows, isTimed, lyrics.credit, lyrics.from)
        }

        private fun begins(row: Row): Double = row.at ?: Double.POSITIVE_INFINITY

        private fun timed(lines: List<Lyrics.Line>): List<Row> {
            val rows = ArrayList<Row>()
            // Before the first line nothing is sung.
            var rest: Row? = Row(0.0, "")
            // Two at one time stay in the order they came in.
            for (line in lines.map { Row(it.at, it.text) }.sortedBy(::begins)) {
                if (line.text.isEmpty()) {
                    rest = rest ?: line
                    continue
                }
                if (rest != null && begins(line) - begins(rest) >= RESTS_FROM) rows.add(rest)
                rest = null
                rows.add(line)
            }
            // How long the music goes on after the last line is not known here. That the singing has ended is.
            if (rest != null) rows.add(rest)
            return rows
        }

        /** Several empty lines are one, and none stands at either end. */
        private fun plain(lines: List<Lyrics.Line>): List<Row> {
            val rows = ArrayList<Row>()
            for (line in lines) if (line.text.isNotEmpty() || rows.lastOrNull()?.text?.isEmpty() == false) rows.add(Row(null, line.text))
            if (rows.lastOrNull()?.text?.isEmpty() == true) rows.removeAt(rows.lastIndex)
            return rows
        }
    }
}
