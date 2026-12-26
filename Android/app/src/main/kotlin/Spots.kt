// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.widget.ListView
import org.ratecue.remote.core.SearchWatch

/**
 * Where each of the library screen's lists was left, so that one that is come back to is where it
 * was: after a look at another of them, and on a phone after a look at Now Playing, for which the
 * library screen goes and is made again.
 *
 * A list is known by what is in it: one of the three places, or the words that were searched for.
 */
class Spots {
    /** The first line on show, and how far below the list's top it begins. That is less than nothing for a line that is partly gone. */
    class Spot(val line: Int, val top: Int)

    private val left = HashMap<Any, Spot>()

    fun keep(of: Any, spot: Spot) {
        // Of the searches of one place the last is kept. What an earlier one found is not shown again.
        if (of is SearchWatch.Query) left.keys.removeAll { it is SearchWatch.Query && it.scope == of.scope }
        left[of] = spot
    }

    /** Where this list was left. Null for one that is new. */
    fun of(list: Any): Spot? = left[list]

    fun forget() = left.clear()
}

/** Where the list is now. Null while it has not been laid out with what is in it. */
val ListView.spot: Spots.Spot?
    get() {
        val first = getChildAt(0) ?: return null
        return if (isLayoutRequested) null else Spots.Spot(firstVisiblePosition, first.top - listPaddingTop)
    }

/** Puts the list where it was left, or at its top. */
fun ListView.goTo(spot: Spots.Spot?) = setSelectionFromTop(spot?.line ?: 0, spot?.top ?: 0)
