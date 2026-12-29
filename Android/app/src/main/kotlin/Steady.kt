// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.os.SystemClock
import android.view.ViewConfiguration
import android.widget.ListView
import org.ratecue.remote.core.SecondTap
import org.ratecue.remote.core.Staying
import org.ratecue.remote.core.TapWatch

/**
 * Keeps the listener's place in a list whose lines change by themselves while it is on show.
 *
 * The line that is looked at stays where it is. And a tap does nothing when another line has come
 * under the finger since it was on its way: because the lines are others, or because the whole list
 * has moved, as it does when words over it come or go.
 *
 * `lines` gives what is in the list, line by line.
 */
class Steady(private val list: ListView, private val touched: SecondTap, private val lines: () -> List<Any>) {
    private val taps = TapWatch(lasts = ViewConfiguration.getLongPressTimeout().toLong() + ViewConfiguration.getPressedStateDuration())

    /** What was in the list and what of it on the screen, as the listener has it before them until the screen is laid out anew. Null while nothing is about to change. */
    private var before: Pair<List<Any>, List<TapWatch.Seen>>? = null

    init {
        // The list has its lines and its height on the screen by now.
        list.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            val was = before
            before = null
            if (was != null && TapWatch.moved(was.second, seen())) taps.changed(was.first, was.second, SystemClock.uptimeMillis())
        }
    }

    /** True where this line, at this place in the list, is the one that the finger was on its way to. */
    fun meant(place: Int, line: Any?): Boolean {
        val at = SystemClock.uptimeMillis()
        return taps.meant(place, line, at, finger = touched.height(since = at - taps.lasts))
    }

    /** Has `show` put what there is now on the screen, in the list and over it. Nobody has chosen that, unless it says so by [chosen]. */
    fun through(show: () -> Unit) {
        // Where this comes twice before the screen is laid out, the listener still has what was there at first. And with a layout to come, what is drawn is not what is in the list.
        if (before == null && !list.isLayoutRequested) before = lines() to seen()
        show()
        // Android lays the screen out before it comes to this, where there is anything to lay out.
        list.post { before = null }
    }

    /** The listener has chosen another list, and expects its lines. */
    fun chosen() {
        before = null
        taps.chosen()
    }

    /** The lines that are on the screen now, each at its height. */
    private fun seen(): List<TapWatch.Seen> {
        val within = lines()
        val top = IntArray(2).also(list::getLocationOnScreen)[1]
        return (0 until list.childCount).mapNotNull { at ->
            val line = within.getOrNull(list.firstVisiblePosition + at) ?: return@mapNotNull null
            // A line that is partly out of the list ends where the list does.
            list.getChildAt(at).let { TapWatch.Seen(line, top + it.top.coerceAtLeast(0), top + it.bottom.coerceAtMost(list.height)) }
        }
    }

    /** Has `show` put what there is now into the list. The line that is looked at stays where it is. */
    fun keeping(show: () -> Unit) {
        val before = lines()
        val first = list.firstVisiblePosition
        val tops = List(list.childCount) { list.getChildAt(it).top - list.listPaddingTop }
        show()
        val now = lines()
        val shown = first until first + tops.size
        if (now === before || shown.all { before.getOrNull(it) == now.getOrNull(it) }) return
        // A list at its top stays there. What has come in over the first line is to be seen.
        if (first == 0) return
        val stays = Staying.line(before, now, shown) ?: return
        list.setSelectionFromTop(stays.now, tops[stays.before - first])
    }
}
