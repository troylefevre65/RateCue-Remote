// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Bundle
import android.util.AttributeSet
import android.util.TypedValue
import android.view.MotionEvent
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.SeekBar
import kotlin.math.ceil

/**
 * The letters down the edge of a list of the library: the ones the helper said lines begin with,
 * from top to bottom. A finger on a letter, or drawn along the edge, chooses the letter under it.
 *
 * Every letter has an equal share of the edge's height. Where that is too little for all to be
 * written, as with the phone on its side, every second or third letter is written and the ones
 * between are dots. Each still has its share, so each can still be touched.
 *
 * `onLetter` is called with a letter's place among those shown, when the finger comes onto it,
 * and again with `lifted` when the finger leaves the screen.
 *
 * To a screen reader the edge is a slider. It says the letter the list stands at, and steps from
 * there to the letter after it or before it.
 */
class LetterStrip @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : View(context, attrs) {
    var onLetter: ((at: Int, lifted: Boolean) -> Unit)? = null

    /** Gives the letter the list stands at, by its place among those shown. It is asked with the one last gone to, which is -1 before any was. */
    var stands: (gone: Int) -> Int = { it }

    /**
     * The list the letters are of. A screen reader comes to them before its lines, and not after
     * the last. The attribute a layout has for that goes by an id, and more than one list in a
     * tablet's window has this one's.
     */
    var list: View? = null

    private var letters: List<String> = emptyList()

    /** The letter under the finger. -1 while none is touched. */
    private var touched = -1

    /** The letter last gone to. -1 before any was. */
    private var gone = -1

    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        typeface = Typeface.DEFAULT_BOLD
    }
    private val plain = context.color(R.attr.remoteTextDim)
    private val chosen = context.color(R.attr.remoteAccent)
    private val largest = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, LARGEST, resources.displayMetrics)
    private val smallest = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, SMALLEST, resources.displayMetrics)
    private val dot = resources.displayMetrics.density * DOT

    /** Shows these letters, from top to bottom. The same letters again draw nothing again. */
    fun show(letters: List<String>) {
        if (letters == this.letters) return
        this.letters = letters
        touched = -1
        gone = -1
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val count = letters.size
        val room = (height - paddingTop - paddingBottom).toFloat()
        if (count == 0 || room <= 0) return
        val each = room / count
        paint.textSize = each.coerceIn(smallest, largest)
        // How many letters share the height one written letter takes.
        val step = ceil(paint.textSize * LINE / each).toInt().coerceAtLeast(1)
        val middle = paddingLeft + (width - paddingLeft - paddingRight) / 2f
        for ((at, letter) in letters.withIndex()) {
            val y = paddingTop + each * (at + 0.5f)
            paint.color = if (at == touched) chosen else plain
            if (at % step == 0 || at == touched) {
                canvas.drawText(letter, middle, y - (paint.ascent() + paint.descent()) / 2, paint)
            } else {
                canvas.drawCircle(middle, y, dot, paint)
            }
        }
    }

    private fun at(y: Float): Int {
        val room = (height - paddingTop - paddingBottom).toFloat().coerceAtLeast(1f)
        return ((y - paddingTop) / room * letters.size).toInt().coerceIn(0, letters.size - 1)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (letters.isEmpty()) return false
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                // The list beside the edge is not to take the finger for its own.
                parent?.requestDisallowInterceptTouchEvent(true)
                val at = at(event.y)
                if (at != touched) {
                    touched = at
                    invalidate()
                    onLetter?.invoke(at, false)
                }
            }
            MotionEvent.ACTION_UP -> {
                val at = at(event.y)
                touched = -1
                gone = at
                invalidate()
                onLetter?.invoke(at, true)
                performClick()
            }
            MotionEvent.ACTION_CANCEL -> {
                touched = -1
                invalidate()
            }
            else -> return super.onTouchEvent(event)
        }
        return true
    }

    // The letter is chosen by where the finger is, which a click does not say. This is here for whatever listens for a click.
    override fun performClick(): Boolean {
        super.performClick()
        return true
    }

    /** The letter the list stands at. There is one wherever letters are shown. */
    private fun now(): Int = stands(gone).coerceIn(letters.indices)

    /** A letter as it is said. The helper's mark for every line that begins with none from A to Z has a name. */
    private fun said(at: Int): String = letters[at].let { if (it == OTHERS) context.getString(R.string.letters_others) else it }

    override fun getAccessibilityClassName(): CharSequence = SeekBar::class.java.name

    override fun onInitializeAccessibilityNodeInfo(info: AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        if (letters.isEmpty()) return
        val now = now()
        info.state(this, said(now))
        list?.let(info::setTraversalBefore)
        if (now < letters.size - 1) info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_FORWARD)
        if (now > 0) info.addAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_SCROLL_BACKWARD)
    }

    override fun performAccessibilityAction(action: Int, arguments: Bundle?): Boolean {
        val by = when (action) {
            AccessibilityNodeInfo.ACTION_SCROLL_FORWARD -> 1
            AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD -> -1
            else -> return super.performAccessibilityAction(action, arguments)
        }
        if (letters.isEmpty()) return false
        val to = now() + by
        if (to !in letters.indices) return false
        gone = to
        onLetter?.invoke(to, true)
        tell(said(to))
        return true
    }

    private companion object {
        /** The largest and the smallest a letter is written, in sp. */
        const val LARGEST = 12f
        const val SMALLEST = 9f

        /** The height a written letter takes, in letter heights. */
        const val LINE = 1.1f

        /** Half the width of the dot that stands for a letter not written, in dp. */
        const val DOT = 1.25f

        /** What the helper writes for the lines that begin with no letter from A to Z. */
        const val OTHERS = "#"
    }
}
