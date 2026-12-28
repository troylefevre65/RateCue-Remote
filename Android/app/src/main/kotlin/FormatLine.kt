// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.text.Layout
import android.util.AttributeSet
import android.view.ViewGroup
import android.widget.TextView
import org.ratecue.remote.core.FormatWords

/**
 * A line with formats in it, each of them held together: where the line ends inside one, the whole
 * of it goes on in the next.
 *
 * In large letters beside a tablet's library a line can be narrower than one format. What is held
 * together and has no room is broken anywhere, and "44.1 kH" stood there with its "z" in the next
 * line. So a format goes on after its stroke then, and where there is no room for that either, at
 * any of its spaces. Which it is to be is known when the line is measured: the first way that has
 * room is taken.
 */
class FormatLine(context: Context, attributes: AttributeSet? = null) : TextView(context, attributes) {
    private var ways: List<CharSequence> = emptyList()

    /** The one of them that is on the line. */
    private var given: CharSequence? = null
    private var measuring = false
    private var fitting: Fitting? = null

    /**
     * How many lines it has the room of at least, each like one of its own under the other. Words
     * that take the place of two such lines move nothing then, though they need only one.
     */
    var roomOf = 1
        set(value) {
            if (value == field) return
            field = value
            requestLayout()
        }

    /** Has the letters written smaller where that keeps all the words on one line, down to this share of their size. */
    fun staysOnOneLine(least: Float) {
        fitting = Fitting(this, least)
    }

    /**
     * The words, as they came. A screen reader is given them so: the hyphen that no line is broken
     * at is a letter of its own, which a voice may not know.
     */
    var words: String = ""
        set(value) {
            if (value == field) return
            field = value
            contentDescription = value
            put(FormatWords.ways(value))
        }

    /** Puts words on the line that can stand in any of these ways, the best of them first. What is read out for them is given apart. */
    fun put(ways: List<CharSequence>) {
        this.ways = ways
        give(ways.first())
    }

    private fun give(way: CharSequence) {
        if (way === given) return
        given = way
        text = way
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        if (ways.isNotEmpty() && MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.UNSPECIFIED) {
            // A hair less than there is: since Android 15 a line is broken by the letters' own outlines, which can be wider than their places.
            val room = MeasureSpec.getSize(widthMeasureSpec) - compoundPaddingLeft - compoundPaddingRight - resources.displayMetrics.density
            measuring = true
            fitting?.into(widthMeasureSpec, listOf(ways.first().toString()))
            give(ways.firstOrNull { fits(it, room) } ?: ways.last())
            measuring = false
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        if (roomOf == 1) return
        val line = paint.fontMetricsInt.run { bottom - top } + paddingTop + paddingBottom
        val least = roomOf * line + (roomOf - 1) * (layoutParams as ViewGroup.MarginLayoutParams).topMargin
        if (measuredHeight < least) setMeasuredDimension(measuredWidth, least)
    }

    /** Words that are given while the line is measured are measured right then, and ask for no further round. */
    override fun requestLayout() {
        if (!measuring) super.requestLayout()
    }

    /** Whether each part that is held together has room in a line of its own. */
    private fun fits(words: CharSequence, room: Float): Boolean {
        var from = 0
        while (from < words.length) {
            val to = words.indexOf(' ', from).let { if (it < 0) words.length else it }
            if (words.subSequence(from, to).any(HELD::contains) && Layout.getDesiredWidth(words, from, to, paint) > room) return false
            from = to + 1
        }
        return true
    }

    private companion object {
        /** The space and the hyphen that no line is broken at. */
        const val HELD = "\u00A0\u2011"
    }
}
