// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.os.SystemClock
import android.text.StaticLayout
import android.text.TextPaint
import android.util.AttributeSet
import android.util.TypedValue
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.RadioButton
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
 * Writes the words of a view smaller where they would be wider than their place, and in their own
 * size wherever there is room for it. Android does this by itself, and only since Android 8.
 */
internal class Fitting(private val view: TextView) {
    /** The size they have where there is room for it. */
    private val largest = view.textSize
    private val measuring = TextPaint()

    /** To be called before the view measures itself. None of the pieces is then wider than its place. */
    fun into(widthSpec: Int, pieces: List<String>) {
        if (View.MeasureSpec.getMode(widthSpec) == View.MeasureSpec.UNSPECIFIED) return
        val size = size(View.MeasureSpec.getSize(widthSpec) - view.compoundPaddingLeft - view.compoundPaddingRight, pieces)
        if (size != view.textSize) view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
    }

    private fun size(room: Int, pieces: List<String>): Float {
        measuring.set(view.paint)
        var size = largest
        while (size > 1f) {
            measuring.textSize = size
            val wide = pieces.maxOfOrNull { measuring.measureText(it) } ?: 0f
            if (wide <= room) break
            // Letters half as high are not exactly half as wide, so the smaller size is measured too.
            size = minOf(size - 1f, floor(size * room / wide))
        }
        return maxOf(size, 1f)
    }
}

/**
 * Words that stay on one line, whatever room they have. The digits of a passcode are such words:
 * beside the library on a 7-inch tablet the last of the four once stood alone on a second line.
 */
class OneLine(context: Context, attributes: AttributeSet?) : TextView(context, attributes) {
    private val fitting = Fitting(this)

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        fitting.into(widthSpec, listOf(text.toString()))
        super.onMeasure(widthSpec, heightSpec)
    }
}

/**
 * One of a few choices that share a row, or one of the lists along the foot, with its name whole
 * and on one line. With the largest letters Android has, "Apple Music" was cut short there in the
 * library of a small tablet.
 */
class OneLineChoice(context: Context, attributes: AttributeSet?) : RadioButton(context, attributes) {
    private val fitting = Fitting(this)

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        fitting.into(widthSpec, listOf(text.toString()))
        super.onMeasure(widthSpec, heightSpec)
    }
}

/**
 * A button that shares a row with another. Its words may take several lines, and none of them is
 * broken. With the largest letters "Shuffle" had its last letter on a line of its own there.
 */
class WholeWordsButton(context: Context, attributes: AttributeSet?) : Button(context, attributes) {
    private val fitting = Fitting(this)

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        fitting.into(widthSpec, text.split(' '))
        super.onMeasure(widthSpec, heightSpec)
    }
}

/**
 * Why there is no track, in the picture's place: words, and under them a button where there is
 * something to do about it. With the largest letters on a phone held on its side the two are
 * higher than that place. The button is whole there, and the words are written smaller, for the
 * end of a reason is as good as all of it lost.
 */
class Reason(context: Context, attributes: AttributeSet?) : LinearLayout(context, attributes) {
    private val measuring = TextPaint()
    private var largest = 0f

    private val words: TextView get() = getChildAt(0) as TextView
    private val button: View get() = getChildAt(1)

    override fun onFinishInflate() {
        super.onFinishInflate()
        largest = words.textSize
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        if (MeasureSpec.getMode(heightSpec) != MeasureSpec.UNSPECIFIED) {
            var room = MeasureSpec.getSize(heightSpec) - paddingTop - paddingBottom
            if (button.visibility != View.GONE) {
                measureChildWithMargins(button, widthSpec, 0, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED), 0)
                val margins = button.layoutParams as LayoutParams
                room -= button.measuredHeight + margins.topMargin + margins.bottomMargin
            }
            val size = size(MeasureSpec.getSize(widthSpec) - paddingLeft - paddingRight, room)
            if (size != words.textSize) words.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
        }
        super.onMeasure(widthSpec, heightSpec)
    }

    /** The size at which the words fit into the room, and the one they have of their own wherever that does. */
    private fun size(width: Int, height: Int): Float {
        measuring.set(words.paint)
        val least = LEAST * resources.displayMetrics.density
        var size = largest
        while (size > least) {
            measuring.textSize = size
            val lines = StaticLayout.Builder.obtain(words.text, 0, words.length(), measuring, maxOf(width, 1)).setIncludePad(words.includeFontPadding).build()
            if (lines.height <= height) break
            size -= resources.displayMetrics.density
        }
        return maxOf(size, minOf(least, largest))
    }

    private companion object {
        /** The smallest the words are written, in dp. */
        const val LEAST = 12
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
