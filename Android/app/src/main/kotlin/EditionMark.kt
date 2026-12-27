// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.TextPaint
import android.text.style.ReplacementSpan
import org.ratecue.remote.core.Edition
import org.ratecue.remote.core.Says
import kotlin.math.ceil

/**
 * The mark after the name of a song or an album that has explicit words in it: a letter in a small
 * frame, in the color of the lesser words. It goes with the size of the name's letters, and stays
 * with the name's last word where the name has a second line.
 *
 * It stands in the place of the word it is read out as. So whatever reads the text reads that.
 */
class EditionMark(context: Context) : ReplacementSpan() {
    private val dp = context.resources.displayMetrics.density
    private val color = context.color(R.attr.remoteTextDim)
    private val frame = RectF()
    private val letters = TextPaint(Paint.ANTI_ALIAS_FLAG)

    private fun lettered(paint: Paint): TextPaint = letters.apply {
        set(paint)
        textSize = paint.textSize * SIZE
        isFakeBoldText = true
        color = this@EditionMark.color
        style = Paint.Style.FILL
    }

    /** It is as wide as it is tall. */
    private fun side(paint: Paint): Float = paint.textSize * SIDE

    override fun getSize(paint: Paint, text: CharSequence?, start: Int, end: Int, metrics: Paint.FontMetricsInt?): Int {
        // On a line of its own it is as tall as the name's letters are.
        if (metrics != null) paint.getFontMetricsInt(metrics)
        return ceil(side(paint) + dp).toInt()
    }

    override fun draw(canvas: Canvas, text: CharSequence?, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int, paint: Paint) {
        val side = side(paint)
        // In the middle of the name's capital letters.
        val middle = y - paint.textSize * CAPITALS / 2
        frame.set(x + dp / 2, middle - side / 2, x + side - dp / 2, middle + side / 2)
        val letters = lettered(paint)
        val at = x + (side - letters.measureText(Says.EXPLICIT_MARK)) / 2
        canvas.drawText(Says.EXPLICIT_MARK, at, middle + letters.textSize * CAPITALS / 2, letters)
        letters.style = Paint.Style.STROKE
        letters.strokeWidth = dp
        canvas.drawRoundRect(frame, CORNER * dp, CORNER * dp, letters)
    }

    companion object {
        /** How large the letter is, and how long the frame's side, of the size of the name's letters. */
        private const val SIZE = 0.64f
        private const val SIDE = 0.9f

        /** How tall a capital letter is, of its size. */
        private const val CAPITALS = 0.71f
        private const val CORNER = 3f

        /** A name with the mark after it where it is the explicit edition's, and the name alone for any other. That a song is the clean version is said under its name. */
        fun named(context: Context, name: String, edition: Edition?): CharSequence {
            if (edition != Edition.Explicit) return name
            // The space does not break, so the mark is never alone on a line that a word could be on.
            return SpannableStringBuilder(name).append('\u00A0').append(Says.EXPLICIT, EditionMark(context), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }
}
