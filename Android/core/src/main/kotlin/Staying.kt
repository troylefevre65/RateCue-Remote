// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.abs

/**
 * Which line of a list stays where it is on the screen while others come in among them.
 *
 * Lines come by themselves into a list the listener is looking at: a search has the explicit songs
 * some seconds after the rest, and the start page has Home after the playlists. An explicit song
 * takes the place of its clean edition, which goes to the end of the list. So it will not do to
 * hold on to the first line on show: the listener would be taken to the end with it.
 */
object Staying {
    /** A line by its place in the list, before and now. */
    data class Line(val before: Int, val now: Int)

    /**
     * The one of the lines on show whose place has changed least, and of several the first. Null
     * where none of them is left. A line that is there more than once is taken for the nearest.
     */
    fun line(before: List<Any>, now: List<Any>, shown: IntRange): Line? =
        shown.filter { it in before.indices }
            .mapNotNull { at -> now.indices.filter { now[it] == before[at] }.minByOrNull { abs(it - at) }?.let { Line(at, it) } }
            .minByOrNull { abs(it.now - it.before) }
}

/**
 * Tells a tap that is meant for a line from one that began on the line before it, in a list whose
 * lines change by themselves. Android goes by the place in the list, and would have the line played
 * that is there by the tap's end.
 *
 * What the finger was on its way to is told by its height on the screen. The list can move as a
 * whole, and each line then has the place in it that it had: "Searching…" stands over what was found
 * for fewer letters, and goes as the answer comes.
 *
 * `lasts` is how long a tap can take, in milliseconds. A press that is held is told of within that
 * time as well.
 */
class TapWatch(val lasts: Long) {
    /** A line of the list that is on the screen, from the height `top` down to `bottom`. */
    data class Seen(val line: Any, val top: Int, val bottom: Int)

    /** What was in the list until then, and what of it was on the screen. */
    private class Gone(val at: Long, val lines: List<Any>, val seen: List<Seen>)

    private val gone = ArrayList<Gone>()

    /** Others have taken the place of these lines, or they are at other heights. `seen` has those that were on the screen. */
    fun changed(from: List<Any>, seen: List<Seen>, at: Long) {
        forget(at)
        gone.add(Gone(at, from, seen))
    }

    /** The listener has chosen another list. They expect other lines there. */
    fun chosen() = gone.clear()

    /**
     * True where a tap that ends now on this line, at this place in the list, is meant for it. While
     * it may have begun before a change, that is so only of the line that was under the finger then
     * too. Where none was, there was nothing else that it can have been meant for.
     *
     * `finger` is how far down the screen the finger is. It is null where a key has chosen the line,
     * or a screen reader. Then the line has to have been at that place in the list before.
     */
    fun meant(place: Int, line: Any?, at: Long, finger: Float? = null): Boolean {
        forget(at)
        return gone.all { was ->
            if (finger == null) return@all was.lines.getOrNull(place) == line
            val under = was.seen.firstOrNull { finger >= it.top && finger < it.bottom }
            under == null || under.line == line
        }
    }

    private fun forget(at: Long) {
        gone.removeAll { at - it.at >= lasts }
    }

    companion object {
        /** True where a line that was on the screen is not there any more, or is at another height. Lines that came where nothing was have moved none. */
        fun moved(before: List<Seen>, now: List<Seen>): Boolean = before.any { it !in now }
    }
}
