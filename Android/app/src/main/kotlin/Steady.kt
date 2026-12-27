// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.os.SystemClock
import android.view.ViewConfiguration
import android.widget.ListView
import org.ratecue.remote.core.Staying
import org.ratecue.remote.core.TapWatch

/**
 * Keeps the listener's place in a list whose lines change by themselves while it is on show.
 *
 * The line that is looked at stays where it is. And a tap that began on one line does nothing when
 * another has come under the finger by its end.
 */
class Steady(private val list: ListView) {
    private val taps = TapWatch(lasts = ViewConfiguration.getLongPressTimeout().toLong() + ViewConfiguration.getPressedStateDuration())

    /** True where this line, at this place in the list, is the one that the finger came down on. */
    fun meant(place: Int, line: Any?): Boolean = taps.meant(place, line, SystemClock.uptimeMillis())

    /** Others have taken the place of these lines. */
    fun changed(from: List<Any>) = taps.changed(from, SystemClock.uptimeMillis())

    /** Has `show` put what there is now into the list. `lines` gives what is in it, before and after. */
    fun through(lines: () -> List<Any>, show: () -> Unit) {
        val before = lines()
        val first = list.firstVisiblePosition
        val tops = List(list.childCount) { list.getChildAt(it).top - list.listPaddingTop }
        show()
        val now = lines()
        val shown = first until first + tops.size
        if (now === before || shown.all { before.getOrNull(it) == now.getOrNull(it) }) return
        changed(before)
        // A list at its top stays there. What has come in over the first line is to be seen.
        if (first == 0) return
        val stays = Staying.line(before, now, shown) ?: return
        list.setSelectionFromTop(stays.now, tops[stays.before - first])
    }
}
