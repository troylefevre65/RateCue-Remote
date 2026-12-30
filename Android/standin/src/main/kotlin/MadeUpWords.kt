// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

/**
 * Words for the made-up Mac's tracks, for the page that shows the lyrics. They were made up for this
 * and are from no song. Every track has the same ones, as many of them as its length has room for.
 *
 * They have in them what such a page has to stand: verses, a line that comes again, a stretch with
 * no singing in front, between and behind, two lines at one time, a line of one word and one that
 * needs several rows.
 */
object MadeUpWords {
    /** One line, and the second at which it is begun, which is null for words without times. */
    data class Line(val at: Double?, val text: String)

    /** When the first line of a track is begun, in seconds. */
    const val FIRST_AT = 12.4

    /** How long after one line the next is begun, in seconds. */
    const val APART = 4.5

    /** How long nothing is sung between two parts, in seconds. */
    const val REST = 12.0

    /** How long before its end the last line of a track is begun, in seconds, or longer. */
    const val ENDS_BEFORE = 15.0

    private val verse = listOf(
        "The kettle hums before the street is light",
        "A paper map is folded on the chair",
        "You said the road would still be here tonight",
        "And half of what we need is nearly there",
    )
    private val chorus = listOf(
        "So turn it up, the needle finds the line",
        "The room is small, the evening takes its time",
        "Every window holds a different sign",
        "And none of them is mine",
    )
    private val second = listOf(
        "The ferry leaves a ribbon on the bay",
        "The harbor lamps are counting down to four",
        "I wrote it out and put the pen away",
        "And left the letter lying by the door",
    )
    private const val WORD = "Oh"
    private const val CALL = "Hold on"
    private const val ANSWER = "(hold on)"
    private const val LONG = "And if the morning comes before the song is over, leave the radio on for me"

    /** The words of a track that is so many seconds long. One too short for a line has none. */
    fun timed(duration: Double): List<Line> {
        val lines = ArrayList<Line>()
        val until = duration - ENDS_BEFORE
        var at = FIRST_AT
        // False when there is no room for the line any more.
        fun sing(vararg texts: String): Boolean {
            if (at > until) return false
            for (text in texts) lines.add(Line(at, text))
            at += APART
            return true
        }
        fun rest(): Boolean {
            if (at > until) return false
            lines.add(Line(at, ""))
            at += REST
            return true
        }
        while (true) {
            val goesOn = (verse + chorus).all { sing(it) } && rest() && (second + chorus).all { sing(it) } && rest() &&
                sing(WORD) && sing(CALL, ANSWER) && sing(LONG) && chorus.all { sing(it) } && rest()
            if (!goesOn) break
        }
        // What the singing ends with. The time after the last line is when it is over.
        if (lines.isNotEmpty() && lines.last().text.isNotEmpty()) lines.add(Line(at, ""))
        return lines
    }

    /** The same words without times: the parts of a song, with an empty line between them. */
    fun plain(): List<Line> =
        listOf(verse, chorus, second, chorus, listOf(WORD, CALL, ANSWER, LONG), chorus)
            .flatMap { part -> listOf("") + part }.drop(1).map { Line(null, it) }
}
