// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.content.res.Configuration
import android.graphics.Canvas
import android.graphics.Rect
import android.os.Build
import android.os.SystemClock
import android.text.StaticLayout
import android.text.TextPaint
import android.util.AttributeSet
import android.util.TypedValue
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.TextView
import java.util.WeakHashMap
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
 * Words, and under them a foot with what there is to do, which is whole and in sight whatever the
 * words need. They have the rest of the room, and are in a view that moves them under the finger
 * where that is too little. Where it is more than the two need, they are in the middle of it together.
 */
class Footed(context: Context, attributes: AttributeSet?) : ViewGroup(context, attributes) {
    private val words: View get() = getChildAt(0)
    private val foot: View get() = getChildAt(1)

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val wide = MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(widthSpec), MeasureSpec.EXACTLY)
        val room = if (MeasureSpec.getMode(heightSpec) == MeasureSpec.UNSPECIFIED) Int.MAX_VALUE else MeasureSpec.getSize(heightSpec)
        foot.measure(wide, atMost(room))
        words.measure(wide, atMost(if (room == Int.MAX_VALUE) room else room - foot.measuredHeight))
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), resolveSize(words.measuredHeight + foot.measuredHeight, heightSpec))
    }

    private fun atMost(room: Int) =
        if (room == Int.MAX_VALUE) MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED) else MeasureSpec.makeMeasureSpec(room, MeasureSpec.AT_MOST)

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val from = (height - words.measuredHeight - foot.measuredHeight) / 2
        val between = from + words.measuredHeight
        words.layout(0, from, width, between)
        foot.layout(0, between, width, between + foot.measuredHeight)
    }

    /** It moves nothing itself, so what is on it shows a touch at once. */
    override fun shouldDelayChildPressedState(): Boolean = false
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
 * `least` is the smallest share of that size: words that would have to be smaller keep it, and go on
 * in another line.
 */
internal class Fitting(private val view: TextView, private val least: Float = 0f) {
    /** The size they have where there is room for it. */
    private val largest = view.textSize
    private val measuring = TextPaint()

    /** To be called before the view measures itself. None of the pieces is then wider than its place. */
    fun into(widthSpec: Int, pieces: List<String>) {
        if (View.MeasureSpec.getMode(widthSpec) == View.MeasureSpec.UNSPECIFIED) return
        // A hair less than there is: since Android 15 a line is broken by the letters' own outlines, which can be wider than their places.
        val room = View.MeasureSpec.getSize(widthSpec) - view.compoundPaddingLeft - view.compoundPaddingRight - view.resources.displayMetrics.density
        val size = size(room, pieces).let { if (it < largest * least) largest else it }
        if (size != view.textSize) view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
    }

    private fun size(room: Float, pieces: List<String>): Float {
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
    private var fitting = Fitting(this)

    /** Has words that would have to be smaller than this share of their size keep it, and go on in another line. */
    fun goesOnBelow(least: Float) {
        fitting = Fitting(this, least)
    }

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
    /** Told of each touch that begins on this side, and of a wheel that is turned over it. */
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

    /** A mouse's wheel moves what is on this side, and nothing comes down on it for that. */
    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_SCROLL) onTouched?.invoke()
        return super.dispatchGenericMotionEvent(event)
    }
}

/**
 * Lines of words where nobody can move them to read the rest. All of them are in sight, whatever
 * there is to say: where they need more height than there is, every one of them is written smaller.
 * Letters that the listener made larger for all of Android go back towards the usual size first, so
 * that no line comes out smaller for them than without. After that all lines are written smaller by
 * the same part. Letters much under their size are not to be read from where one stands, and what
 * then has no room yet is left out from the end, a line as a whole or not at all.
 */
class WholeLines(context: Context, attributes: AttributeSet?) : LinearLayout(context, attributes) {
    /** The size a line has of its own, and the one it has with the usual letters where the listener has larger ones. */
    private class Size(val own: Float, val usual: Float)

    private val sizes = WeakHashMap<TextView, Size>()
    private var measuring = false

    /** From where on nothing is drawn: the top of the first line that would be cut. */
    private var cut = Int.MAX_VALUE
    private val place = Rect()

    /** The part of [LARGER] or [SMALLER] that the lines are written in. More is larger. */
    var part = 1f
        private set

    /** True where they have the size of their own. */
    var hadRoom = true
        private set

    /** How many letters are left out, at the end of a line that has all the lines it may have. */
    val leftOut: Int get() = lines(this).sumOf { line -> line.layout?.run { if (lineCount > 0) getEllipsisCount(lineCount - 1) else 0 } ?: 0 }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val room = if (MeasureSpec.getMode(heightSpec) == MeasureSpec.UNSPECIFIED) Int.MAX_VALUE else MeasureSpec.getSize(heightSpec)
        val lines = sized()
        val tried = if (lines.any { (_, size) -> size.own > size.usual }) LARGER + SMALLER else SMALLER
        measuring = true
        for (one in tried) {
            part = one
            for ((line, size) in lines) {
                val now = if (part > 1) size.usual + (part - 1) * (size.own - size.usual) else size.usual * part
                if (now != line.textSize) line.setTextSize(TypedValue.COMPLEX_UNIT_PX, now)
            }
            super.onMeasure(widthSpec, MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
            hadRoom = measuredHeight <= room && part == tried.first()
            if (measuredHeight <= room) break
        }
        measuring = false
        if (measuredHeight > room) setMeasuredDimension(measuredWidth, room)
    }

    private fun sized(): List<Pair<TextView, Size>> = lines(this).map { it to sizes.getOrPut(it) { Size(it.textSize, usual(it.textSize)) } }

    /** What letters of this size are with the usual ones. Since Android 14 large ones do not all grow by the same part. */
    private fun usual(size: Float): Float {
        val metrics = resources.displayMetrics
        val without = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            TypedValue.deriveDimension(TypedValue.COMPLEX_UNIT_SP, size, metrics) * metrics.density
        } else {
            size / resources.configuration.fontScale
        }
        return minOf(size, without)
    }

    /** Words that are written in another size while they are measured are measured right then, and ask for no further round. */
    override fun requestLayout() {
        if (!measuring) super.requestLayout()
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        cut = Int.MAX_VALUE
        for (line in lines(this)) {
            place.set(0, 0, line.width, line.height)
            offsetDescendantRectToMyCoords(line, place)
            if (place.bottom > height) cut = minOf(cut, place.top)
        }
    }

    override fun dispatchDraw(canvas: Canvas) {
        if (cut >= height) return super.dispatchDraw(canvas)
        canvas.save()
        canvas.clipRect(0, 0, width, cut)
        super.dispatchDraw(canvas)
        canvas.restore()
    }

    /** The lines that are shown, from the first to the last. */
    private fun lines(of: ViewGroup): List<TextView> = (0 until of.childCount).map(of::getChildAt).filter { it.visibility != GONE }.flatMap {
        when (it) {
            is ViewGroup -> lines(it)
            is TextView -> listOf(it)
            else -> emptyList()
        }
    }

    private companion object {
        /** The parts of their usual size that the letters are tried in, from all of it down. */
        val SMALLER = listOf(1f, 0.92f, 0.84f, 0.76f, 0.68f, 0.6f)

        /** Before those, how far larger letters go beyond the usual ones: 2 is as large as the listener has them. */
        val LARGER = listOf(2f, 1.8f, 1.6f, 1.4f, 1.2f)
    }
}

/**
 * What plays where it is shown alone: its picture, and its words beside it, or under it on a screen
 * that is held upright. The two are in the middle of the room there is.
 *
 * The last of the words' parts is for what comes and goes, the notices. It hangs under the rest,
 * which stays where it is meanwhile, as long as there is room for it there.
 *
 * Whoever has large letters wants to read them. So where the words would have to be written smaller,
 * the picture gives way to them, by as much as the letters are larger than usual. If it kept its
 * room, a long title would come out no larger with the largest letters than with the usual ones.
 * Where the words are no larger for it and no more of them are in sight, as on a phone's low screen,
 * the picture keeps its room.
 */
class AlonePlace(context: Context, attributes: AttributeSet?) : ViewGroup(context, attributes) {
    private val beside = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
    private val margin = resources.getDimensionPixelSize(R.dimen.alone_margin)
    private val gap = resources.getDimensionPixelSize(R.dimen.alone_gap)

    /** How far the picture gives way: not at all with letters of the usual size, and all it can with ones half as large again. */
    private val gives = ((resources.configuration.fontScale - 1) * 2).coerceIn(0f, 1f)

    /** The side of the square that is the picture's, whatever shape the picture has. */
    private var square = 0

    private val picture: View get() = getChildAt(0)
    private val words: WholeLines get() = getChildAt(1) as WholeLines

    init {
        keepClear(0, 0, 0, 0)
    }

    /** Keeps what is shown away from the screen's edges, and from this much at each where the screen has a camera in it. */
    fun keepClear(left: Int, top: Int, right: Int, bottom: Int) {
        val (l, t, r, b) = listOf(left, top, right, bottom).map { maxOf(margin, it) }
        if (l != paddingLeft || t != paddingTop || r != paddingRight || b != paddingBottom) setPadding(l, t, r, b)
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), MeasureSpec.getSize(heightSpec))
        val wide = maxOf(measuredWidth - paddingLeft - paddingRight, 0)
        val high = maxOf(measuredHeight - paddingTop - paddingBottom, 0)
        if (beside) {
            measureBeside(wide, high, PICTURE_WIDE)
            val part = words.part
            val leftOut = words.leftOut
            if (gives > 0 && (!words.hadRoom || leftOut > 0)) {
                measureBeside(wide, high, PICTURE_WIDE - gives * PICTURE_GIVES)
                if (words.part <= part && words.leftOut >= leftOut) measureBeside(wide, high, PICTURE_WIDE)
            }
        } else {
            measure(words, wide, (high * (WORDS_HIGH + gives * PICTURE_GIVES)).toInt())
            square = maxOf(minOf(wide, high - words.measuredHeight - gap), 0)
        }
        val most = MeasureSpec.makeMeasureSpec(square, MeasureSpec.AT_MOST)
        picture.measure(most, most)
    }

    /** Gives the picture this share of the width at most, and the words what that leaves. */
    private fun measureBeside(wide: Int, high: Int, share: Float) {
        square = minOf(high, (wide * share).toInt())
        measure(words, wide - square - gap, high)
    }

    private fun measure(words: View, wide: Int, high: Int) =
        words.measure(MeasureSpec.makeMeasureSpec(maxOf(wide, 0), MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(high, MeasureSpec.AT_MOST))

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val wide = width - paddingLeft - paddingRight
        val high = height - paddingTop - paddingBottom
        val over = if (beside) 0 else square + gap
        val hangs = words.getChildAt(words.childCount - 1).measuredHeight
        val from = paddingTop + minOf((high - over - (words.measuredHeight - hangs)) / 2, high - over - words.measuredHeight)
        val x = paddingLeft + (if (beside) 0 else (wide - square) / 2) + (square - picture.measuredWidth) / 2
        val y = (if (beside) paddingTop + (high - square) / 2 else from) + (square - picture.measuredHeight) / 2
        picture.layout(x, y, x + picture.measuredWidth, y + picture.measuredHeight)
        val start = if (beside) paddingLeft + square + gap else paddingLeft
        words.layout(start, from + over, start + words.measuredWidth, from + over + words.measuredHeight)
    }

    private companion object {
        /** The most of the width that the picture has with the words beside it, and the most of the height that the words have under it. */
        const val PICTURE_WIDE = 0.58f
        const val WORDS_HIGH = 0.5f

        /** How much of the width, or of the height, the picture leaves to the words with large letters. */
        const val PICTURE_GIVES = 0.2f
    }
}
