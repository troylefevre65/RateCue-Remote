// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.graphics.Rect
import android.view.View
import android.widget.ScrollView
import org.ratecue.remote.core.InSight

/**
 * Has the page of Now Playing go to what came under its edge, and back once that has gone.
 *
 * On a small phone in large letters the page is longer than its room. A notice that goes by itself
 * was gone there before anybody had moved the page to it, and what a tap on the format opens came
 * where nobody saw it. `inside` is a view on the page.
 */
class Sight(inside: View) {
    private val page: ScrollView? = generateSequence(inside.parent) { it.parent }.filterIsInstance<ScrollView>().firstOrNull()

    /** What the page is to go to or went to last, and how often it is still waited for. */
    private var view: View? = null
    private var waits = 0

    /** Where the page stood before it went anywhere, and where it stands for that. Null where it did not have to. */
    private var moved: Pair<Int, Int>? = null

    private val going = Runnable { go() }

    /** This view of the page has just come, and the page goes to it once its room is open. */
    fun bring(view: View) {
        this.view = view
        waits = WAITS
        page?.removeCallbacks(going)
        page?.post(going)
    }

    private fun go() {
        val page = page ?: return
        val view = view?.takeIf { it.isShown } ?: return
        val whole = page.getChildAt(0)
        // Android opens the room bit by bit, and until then the page is shorter than it was measured. It cannot be moved to where it has no length yet.
        if (whole.height < whole.measuredHeight && waits-- > 0) {
            page.postDelayed(going, WAIT)
            return
        }
        val place = Rect(0, 0, view.width, view.height)
        page.offsetDescendantRectToMyCoords(view, place)
        val now = page.scrollY
        val to = InSight.at(now, whole.measuredHeight, page.height, page.verticalFadingEdgeLength, place.top, place.bottom)
        if (to == now) return
        // From one view to the next it is still the first place that the page goes back to.
        moved = (moved?.takeIf { it.second == now }?.first ?: now) to to
        page.smoothScrollTo(0, to)
    }

    /**
     * This view is going. Where the page went to it, the page goes back to where it stood before
     * that. Whoever has moved it since has it where they want it. True where it moves, which takes
     * [BACK_IN] when it does so `slowly`.
     */
    fun back(from: View, slowly: Boolean): Boolean {
        if (from !== view) return false
        page?.removeCallbacks(going)
        val (before, here) = moved ?: return false
        moved = null
        val page = page?.takeIf { it.scrollY == here } ?: return false
        if (slowly) page.smoothScrollTo(0, before) else page.scrollTo(0, before)
        return true
    }

    companion object {
        /** How long to wait before the page is looked at again, in milliseconds, and how often at most. The room for something new is open after 300 of them, or after 600 where something else went for it. */
        private const val WAIT = 30L
        private const val WAITS = 60

        /** By when the page is back. Android takes 250. */
        const val BACK_IN = 270L
    }
}
