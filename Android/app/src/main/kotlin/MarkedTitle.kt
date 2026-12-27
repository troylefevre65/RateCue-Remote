// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.os.Build
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextUtils
import android.util.AttributeSet
import android.widget.TextView

/**
 * A title that keeps its [EditionMark]. Android cuts off the end of a title that is too long for
 * its lines, and the mark is at the end. So it is cut before the mark here, with the dots there.
 */
class MarkedTitle(context: Context, attributes: AttributeSet?) : TextView(context, attributes) {
    /** The title as it was given. The view's own text is as much of it as there is room for. */
    private var whole: CharSequence? = null

    /** Shows this title, which may have the mark at its end. The same one again changes nothing. */
    fun show(title: CharSequence) {
        if (title.toString() == whole?.toString()) return
        whole = title
        text = title
        contentDescription = null
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val room = MeasureSpec.getSize(widthMeasureSpec) - compoundPaddingLeft - compoundPaddingRight
        val shown = whole?.let { if (room > 0) fitted(it, room) else it }
        // Set only where it differs: Android then measures once more, and would never come to an end.
        if (shown != null && shown.toString() != text.toString()) {
            text = shown
            // It is read out whole.
            contentDescription = whole.takeIf { it !== shown }
        }
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    private fun fitted(title: CharSequence, room: Int): CharSequence {
        val mark = (title as? Spanned)?.getSpans(0, title.length, EditionMark::class.java)?.firstOrNull() ?: return title
        if (fits(title, room)) return title
        // The space before the mark goes with it. It does not break.
        val at = title.getSpanStart(mark) - 1
        val words = title.substring(0, at)
        val marked = title.subSequence(at, title.length)
        var most = 0
        var tooMany = at
        while (most + 1 < tooMany) {
            val half = (most + tooMany) / 2
            if (fits(cut(words, half, marked), room)) most = half else tooMany = half
        }
        return cut(words, most, marked)
    }

    /** So many places of the words, and one fewer where the last would be half a character. */
    private fun cut(words: String, places: Int, marked: CharSequence): CharSequence {
        val end = if (places > 0 && words[places - 1].isHighSurrogate()) places - 1 else places
        return TextUtils.concat(words.substring(0, end).trimEnd(), "…", marked)
    }

    /** True when the title has room in the lines there are, broken into lines as this view breaks it. */
    private fun fits(title: CharSequence, room: Int): Boolean {
        val lines = StaticLayout.Builder.obtain(title, 0, title.length, paint, room)
            .setBreakStrategy(breakStrategy)
            .setHyphenationFrequency(hyphenationFrequency)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) lines.setUseBoundsForWidth(useBoundsForWidth)
        return lines.build().lineCount <= maxLines
    }
}
