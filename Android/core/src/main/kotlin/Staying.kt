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
 * `lasts` is how long a tap can take, in milliseconds. A press that is held is told of within that
 * time as well.
 */
class TapWatch(private val lasts: Long) {
    /** The lines there were before each of the last changes, and when they went. */
    private val gone = ArrayList<Pair<Long, List<Any>>>()

    /** Others have taken the place of these lines. */
    fun changed(from: List<Any>, at: Long) {
        forget(at)
        gone.add(at to from)
    }

    /** True where a tap that ends now on this line, at this place in the list, is meant for it. While it may have begun before a change, that is so only of a line that was at that place before too. */
    fun meant(place: Int, line: Any?, at: Long): Boolean {
        forget(at)
        return gone.all { (_, lines) -> lines.getOrNull(place) == line }
    }

    private fun forget(at: Long) {
        gone.removeAll { (since, _) -> at - since >= lasts }
    }
}
