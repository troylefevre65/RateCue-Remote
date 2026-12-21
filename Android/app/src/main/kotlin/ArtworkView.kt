// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Outline
import android.util.AttributeSet
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.ImageView

/**
 * The track's picture, with its corners rounded. It asks for no room of its own: it takes the
 * shape of its picture, as large as fits in the room it is given, so that a large picture cannot
 * push the format or the transport off the screen. Given less than a thumbnail's room it takes
 * none and is not seen.
 */
class ArtworkView(context: Context, attributes: AttributeSet?) : ImageView(context, attributes) {
    init {
        // The view has the picture's shape, so the picture fills it and the corners cut are its own.
        scaleType = ScaleType.FIT_XY
        outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, CORNER * resources.displayMetrics.density)
            }
        }
        clipToOutline = true
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val wide = room(widthSpec)
        val high = room(heightSpec)
        // Asked what it would like, with no limit, it likes nothing: it is then given what is left.
        if (wide == null || high == null) return setMeasuredDimension(0, 0)

        val picture = drawable
        val shape = if (picture != null && picture.intrinsicWidth > 0 && picture.intrinsicHeight > 0) {
            picture.intrinsicWidth.toFloat() / picture.intrinsicHeight
        } else {
            1f
        }
        var width = wide
        var height = (width / shape).toInt()
        if (height > high) {
            height = high
            width = (height * shape).toInt()
        }
        if (height < SMALLEST * resources.displayMetrics.density) return setMeasuredDimension(0, 0)
        setMeasuredDimension(width, height)
    }

    /** The room a measure offers, or null when it sets no limit. */
    private fun room(spec: Int): Int? =
        if (MeasureSpec.getMode(spec) == MeasureSpec.UNSPECIFIED) null else MeasureSpec.getSize(spec)

    private companion object {
        /** In dp. A picture lower than this says nothing and is left out. */
        const val SMALLEST = 64

        /** In dp. */
        const val CORNER = 10
    }
}
