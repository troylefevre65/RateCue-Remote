// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.Drawable
import android.text.style.ReplacementSpan
import kotlin.math.roundToInt

/**
 * A mark among the words of a line, in the middle of their height and `high` times the size of
 * their letters. The line is as high with it as without. Android's own span for a picture puts it
 * on the line or at its foot, and in the middle only since Android 10.
 */
class MarkSpan(private val mark: Drawable, private val high: Float) : ReplacementSpan() {
    override fun getSize(paint: Paint, text: CharSequence?, start: Int, end: Int, metrics: Paint.FontMetricsInt?): Int {
        // A line with nothing but the mark in it is as high as one with words.
        metrics?.let(paint::getFontMetricsInt)
        return side(paint)
    }

    override fun draw(canvas: Canvas, text: CharSequence?, start: Int, end: Int, x: Float, top: Int, y: Int, bottom: Int, paint: Paint) {
        val side = side(paint)
        canvas.save()
        canvas.translate(x, y + (paint.ascent() + paint.descent() - side) / 2)
        mark.setBounds(0, 0, side, side)
        mark.draw(canvas)
        canvas.restore()
    }

    private fun side(paint: Paint): Int = (paint.textSize * high).roundToInt()
}
