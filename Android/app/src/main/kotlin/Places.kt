// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.os.SystemClock
import android.util.AttributeSet
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.FrameLayout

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
