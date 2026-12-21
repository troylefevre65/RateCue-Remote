// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Canvas
import android.util.AttributeSet
import android.widget.ImageView

/**
 * The track's picture. It asks for no room of its own and is drawn in what it is given, so that
 * a large picture cannot push the format or the transport off the screen. Given less than a
 * thumbnail's room it is not drawn at all.
 */
class ArtworkView(context: Context, attributes: AttributeSet?) : ImageView(context, attributes) {
    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        setMeasuredDimension(room(suggestedMinimumWidth, widthSpec), room(suggestedMinimumHeight, heightSpec))
    }

    override fun onDraw(canvas: Canvas) {
        if (height >= SMALLEST * resources.displayMetrics.density) super.onDraw(canvas)
    }

    /** All of an exact size, and of any other no more than the least this view may have. */
    private fun room(least: Int, spec: Int): Int = when (MeasureSpec.getMode(spec)) {
        MeasureSpec.EXACTLY -> MeasureSpec.getSize(spec)
        MeasureSpec.AT_MOST -> minOf(least, MeasureSpec.getSize(spec))
        else -> least
    }

    private companion object {
        /** In dp. A picture lower than this says nothing and is left out. */
        const val SMALLEST = 64
    }
}
