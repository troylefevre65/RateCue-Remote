// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.os.SystemClock
import android.text.TextPaint
import android.util.AttributeSet
import android.util.TypedValue
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.FrameLayout
import android.widget.TextView
import kotlin.math.floor

/**
 * A place no wider than its `android:maxWidth`, for words and controls that would be stretched
 * across a tablet. On a phone that width is more than any screen has, and the place is as wide as
 * it is given.
 */
class Column(context: Context, attributes: AttributeSet?) : FrameLayout(context, attributes) {
    private val widest: Int

    init {
        val given = context.obtainStyledAttributes(attributes, intArrayOf(android.R.attr.maxWidth))
        widest = given.getDimensionPixelSize(0, Int.MAX_VALUE)
        given.recycle()
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val mode = MeasureSpec.getMode(widthSpec)
        val tooWide = mode != MeasureSpec.UNSPECIFIED && MeasureSpec.getSize(widthSpec) > widest
        super.onMeasure(if (tooWide) MeasureSpec.makeMeasureSpec(widest, mode) else widthSpec, heightSpec)
    }
}

/**
 * The panel Up Next is on. It always has a height of its own to give to the list in it.
 *
 * On a very low screen the middle of Now Playing scrolls, and what is in it is asked how high it
 * would like to be. A list answers that with the height of one line, however many it has, and on
 * the first trial one line was all there was. So where nobody says how high the panel is, it is as
 * high as its `android:minHeight`, and the list in it moves under the finger.
 */
class UpNextFrame(context: Context, attributes: AttributeSet?) : FrameLayout(context, attributes) {
    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val given = MeasureSpec.getSize(heightSpec)
        val height = when (MeasureSpec.getMode(heightSpec)) {
            MeasureSpec.EXACTLY -> given
            MeasureSpec.AT_MOST -> minOf(given, minimumHeight)
            else -> minimumHeight
        }
        super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY))
    }
}

/**
 * Words that stay on one line, and are written smaller where they would be wider than their place.
 * The digits of a passcode are such words: beside the library on a 7-inch tablet the last of the
 * four once stood alone on a second line. Android does this by itself, and only since Android 8.
 */
class OneLine(context: Context, attributes: AttributeSet?) : TextView(context, attributes) {
    /** The size they have where there is room for it. */
    private val largest = textSize
    private val measuring = TextPaint()

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        if (MeasureSpec.getMode(widthSpec) != MeasureSpec.UNSPECIFIED) {
            val size = fitting(MeasureSpec.getSize(widthSpec) - compoundPaddingLeft - compoundPaddingRight)
            if (size != textSize) setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
        }
        super.onMeasure(widthSpec, heightSpec)
    }

    private fun fitting(room: Int): Float {
        val words = text.toString()
        measuring.set(paint)
        var size = largest
        while (size > 1f) {
            measuring.textSize = size
            val wide = measuring.measureText(words)
            if (wide <= room) break
            // Letters half as high are not exactly half as wide, so the smaller size is measured too.
            size = minOf(size - 1f, floor(size * room / wide))
        }
        return maxOf(size, 1f)
    }
}

/**
 * One side of a tablet's window, in which one screen takes the place of another at once. A second
 * tap that was meant for the line before would land on the new screen and play something there, so
 * for as long as Android waits for a second tap the side takes none.
 */
class Side(context: Context, attributes: AttributeSet?) : FrameLayout(context, attributes) {
    /** Told of each touch that begins on this side. */
    var onTouched: (() -> Unit)? = null

    private var settledAt = 0L

    /** Another screen has just come into this side. */
    fun settle() {
        settledAt = SystemClock.uptimeMillis() + ViewConfiguration.getDoubleTapTimeout()
    }

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            if (event.eventTime < settledAt) return true
            onTouched?.invoke()
        }
        return super.onInterceptTouchEvent(event)
    }
}
