// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.text.Editable
import android.text.InputFilter
import android.text.Spanned
import android.text.TextWatcher
import android.text.style.ReplacementSpan
import android.util.AttributeSet
import android.widget.EditText
import kotlin.math.roundToInt

/**
 * Where the digits are typed that the Mac shows. They stand in groups of three, as they do there, so
 * that the two are compared group by group. The gaps are drawn and are not in the text: a step of
 * the keyboard's mark goes over one digit, and a screen reader has the digits alone.
 */
class DigitsField(context: Context, attributes: AttributeSet?) : EditText(context, attributes) {
    private val fitting = Fitting(this)

    init {
        // What is pasted may have spaces for its gaps. They go before the digits are counted, or the last digits would be cut off for them.
        filters = arrayOf(OnlyDigits, InputFilter.LengthFilter(MOST))
        addTextChangedListener(Groups)
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        fitting.into(widthSpec, listOf(WIDEST))
        super.onMeasure(widthSpec, heightSpec)
    }

    private object OnlyDigits : InputFilter {
        override fun filter(source: CharSequence, start: Int, end: Int, into: Spanned, from: Int, to: Int): CharSequence? {
            val given = source.subSequence(start, end)
            return if (given.all { it in '0'..'9' }) null else given.filter { it in '0'..'9' }.toString()
        }
    }

    private object Groups : TextWatcher {
        override fun beforeTextChanged(text: CharSequence, start: Int, count: Int, after: Int) = Unit

        override fun onTextChanged(text: CharSequence, start: Int, before: Int, count: Int) = Unit

        override fun afterTextChanged(text: Editable) {
            for (gap in text.getSpans(0, text.length, WithGap::class.java)) text.removeSpan(gap)
            for (at in 2 until text.length - 1 step 3) text.setSpan(WithGap(), at, at + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }

    /** The last digit of a group that another follows. */
    private class WithGap : ReplacementSpan() {
        override fun getSize(paint: Paint, text: CharSequence, start: Int, end: Int, metrics: Paint.FontMetricsInt?): Int =
            (paint.measureText(text, start, end) + paint.measureText(GAP)).roundToInt()

        override fun draw(canvas: Canvas, text: CharSequence, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int, paint: Paint) =
            canvas.drawText(text, start, end, x, y.toFloat(), paint)
    }

    private companion object {
        /** All that the Mac shows. A helper up to 0.3.16 shows half of them. */
        const val MOST = 12
        const val GAP = "  "

        /** What there has to be room for. Every digit is as wide as a zero. */
        const val WIDEST = "000${GAP}000${GAP}000${GAP}000"
    }
}
