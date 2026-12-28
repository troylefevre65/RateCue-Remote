// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Outline
import android.util.AttributeSet
import android.view.GestureDetector
import android.view.MotionEvent
import android.view.View
import android.view.ViewOutlineProvider
import android.widget.ImageView
import kotlin.math.abs

/**
 * The track's picture, with its corners rounded. It asks for no room of its own: it takes the
 * shape of its picture, as large as fits in the room it is given, so that a large picture cannot
 * push the format or the transport off the screen. Given less than a thumbnail's room it takes
 * none and is not seen.
 *
 * It can be swept sideways with a finger, and says so to whoever asked to be told. A sweep is a
 * quick move across it that goes far more across than up or down, so that a touch in passing and
 * a move to scroll the screen are neither of them one.
 */
class ArtworkView(context: Context, attributes: AttributeSet?) : ImageView(context, attributes) {
    /** Told of a sweep across the picture: true for one to the left. While it is null the picture takes no touch. */
    var onSwept: ((toTheLeft: Boolean) -> Unit)? = null

    /** Drawn back a little, as the picture is while its track does not play. */
    var drawnBack = false
        set(value) {
            if (value == field) return
            field = value
            val scale = if (value) DRAWN_BACK else 1f
            animate().scaleX(scale).scaleY(scale).setDuration(DRAW_BACK_TAKES).start()
        }

    /** True once the present touch has turned out to be a tap. */
    private var tapped = false

    private val sweeps = GestureDetector(
        context,
        object : GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean = true

            // A touch let go where it began is a tap, however long it lasted, and a move that is no sweep is nothing.
            override fun onSingleTapUp(e: MotionEvent): Boolean {
                tapped = true
                return true
            }

            override fun onFling(e1: MotionEvent?, e2: MotionEvent, velocityX: Float, velocityY: Float): Boolean {
                e1 ?: return false
                val across = e2.x - e1.x
                val down = e2.y - e1.y
                if (abs(across) < SWEEP * resources.displayMetrics.density || abs(across) < 2 * abs(down)) return false
                onSwept?.invoke(across < 0)
                return true
            }
        },
    ).apply { setIsLongpressEnabled(false) }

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

    /** Shows a picture, or the mark that says there is none, which is given as the number of its drawing. With null it is empty. */
    fun show(picture: Any?) = when (picture) {
        is Bitmap -> setImageBitmap(picture)
        is Int -> setImageResource(picture)
        else -> setImageBitmap(null)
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

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (onSwept == null) return super.onTouchEvent(event)
        tapped = false
        sweeps.onTouchEvent(event)
        if (tapped) performClick()
        return true
    }

    override fun performClick(): Boolean = super.performClick()

    /** The room a measure offers, or null when it sets no limit. */
    private fun room(spec: Int): Int? =
        if (MeasureSpec.getMode(spec) == MeasureSpec.UNSPECIFIED) null else MeasureSpec.getSize(spec)

    private companion object {
        /** In dp. A picture lower than this says nothing and is left out. */
        const val SMALLEST = 64

        /** In dp. */
        const val CORNER = 10

        /** In dp. A move across the picture shorter than this is not a sweep. */
        const val SWEEP = 56

        /** The size of the picture while its track does not play, against its size while it does. */
        const val DRAWN_BACK = 0.86f
        const val DRAW_BACK_TAKES = 220L
    }
}
