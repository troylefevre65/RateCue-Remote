// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView

/** True where the listener has letters well over the usual size. Up to Android 13 the largest there are is 1.3 times that size, and since then twice it. */
val Context.largeLetters: Boolean get() = resources.configuration.fontScale >= 1.3f

/**
 * Gives words at most this many lines. One is a single line and not a most of one, here and in
 * the layouts: with a most of one, Android 6 leaves a space out of its sum, and then cuts off the
 * last letter of words that are too wide by less than that, with no dots for it.
 */
fun TextView.atMost(lines: Int) {
    isSingleLine = lines == 1
    if (lines > 1) maxLines = lines
}

/**
 * The names in a line of a list, and what stands at the line's end: a length, or how many tracks
 * there are. A title has two lines, for two recordings of a song often differ only in its last
 * words. With large letters it has four, and what stood at the end is under the names, which then
 * have the width of the line.
 */
open class Names(line: View) {
    val title: MarkedTitle = line.findViewById(R.id.row_title)
    val beside: TextView = line.findViewById(R.id.row_beside)
    private val under: TextView = line.findViewById(R.id.row_under)
    private val large = line.context.largeLetters

    init {
        if (large) {
            title.atMost(4)
            under.atMost(3)
            (beside.parent as ViewGroup).removeView(beside)
            val wrapped = ViewGroup.LayoutParams.WRAP_CONTENT
            (title.parent as ViewGroup).addView(beside, LinearLayout.LayoutParams(wrapped, wrapped))
        }
    }

    /** Fills the three. Any but the title may be empty, and the title may have a mark at its end. */
    fun name(title: CharSequence, under: String, beside: String) {
        this.title.show(title)
        this.under.text = under
        this.under.visibility = if (under.isEmpty()) View.GONE else View.VISIBLE
        this.beside.text = beside
        // At the line's end an empty one still keeps the names off the mark there. Under the names it would be an empty line.
        this.beside.visibility = if (large && beside.isEmpty()) View.GONE else View.VISIBLE
    }
}
