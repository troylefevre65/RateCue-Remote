// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.ColorStateList
import android.util.AttributeSet
import android.util.TypedValue
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.animation.AccelerateDecelerateInterpolator
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.ratecue.remote.core.LyricsSheet
import kotlin.math.roundToInt

/**
 * The words of a track, one row under the other, large enough to be read along with the music.
 *
 * With times the row that is sung is bright, a little over the middle, and the others are fainter.
 * They go by with the music, and a tap on a row goes to it in the track. A finger moves them like
 * any page, and then they stay where they were put for as long as [org.ratecue.remote.core.LyricsPlace]
 * says. Words without times are a page to be read, and nothing on them is tapped.
 *
 * What is sung at a time is for whoever shows the words to say. The view tells of what the listener
 * does with them, and has no opinion on it.
 */
class LyricsView(context: Context, attributes: AttributeSet?) : ScrollView(context, attributes) {
    /** The listener chose a row. It is told where in the track that is begun, in seconds. */
    var onChosen: (Double) -> Unit = {}

    /** A finger has come down on the words, or has gone from them. A tap on a row is told after that. */
    var onHeld: (Boolean) -> Unit = {}

    /** The words have moved by some way, and not by themselves. */
    var onMoved: () -> Unit = {}

    /** One row, and how bright it is: 1 is as bright as words are anywhere else, and 0 is a row that is not sung. */
    private class Line(val view: TextView) {
        var bright = 1f
        var from = 1f
        var to = 1f
    }

    private val column = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private val lines = ArrayList<Line>()
    private val bright = context.color(R.attr.remoteText)

    /** How much of that color is left on a row that is not sung. It goes by the look. */
    private val faint = context.color(R.attr.remoteTextFaint) ushr 24

    private var sheet: LyricsSheet? = null
    private var sung: Int? = null
    private var moved = false

    /** The row that is to be in its place. Null while the words stay where they are. */
    private var row: Int? = null

    /** False from when the rows are others, or have another room, until they are laid out and at their place. */
    private var placed = false

    /** True from when the rows are others until then. */
    private var fresh = false

    /** Where words without times were left, by the sheet and the row at the top, until that sheet is here. */
    private var leftAt: Pair<Int, Int>? = null

    private var byItself = false
    private var measuring = false
    private var way: ValueAnimator? = null
    private var dimming: ValueAnimator? = null

    init {
        addView(column, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        isVerticalFadingEdgeEnabled = true
        isScrollbarFadingEnabled = false
        overScrollMode = OVER_SCROLL_NEVER
        // Where they stand goes by the rows, and not by so many points. Those are others on a turned device.
        isSaveEnabled = false
    }

    private val isTimed: Boolean get() = sheet?.isTimed == true

    /** True while a screen reader is at one of the rows. */
    val isRead: Boolean get() = lines.any { it.view.isAccessibilityFocused }

    /**
     * Shows these words. `sung` is the place of the row that is sung now, and `goes` says whether
     * the words follow it. With `moved` the listener looks for something in them, and all of them
     * are brighter.
     */
    fun show(sheet: LyricsSheet, sung: Int?, goes: Boolean, moved: Boolean) {
        val anew = sheet != this.sheet
        if (anew) put(sheet)
        if (anew || sung != this.sung || moved != this.moved) {
            this.sung = sung
            this.moved = moved
            brighten(atOnce = anew)
        }
        // Before the first row is sung, it is the one that is waited for.
        val row = if (goes && sheet.isTimed) sung ?: 0 else null
        if (row == this.row) return
        this.row = row
        if (row != null && placed) go(row)
    }

    /** Which row of which words is at the top, for words that stay where the listener left them. Null for others. */
    val spot: IntArray?
        get() {
            val sheet = sheet?.takeIf { !it.isTimed && placed } ?: return null
            val at = lines.indexOfFirst { it.view.bottom > scrollY + column.paddingTop }
            return if (at < 0) null else intArrayOf(sheet.hashCode(), at)
        }

    /** Has words that were left at this [spot] stand there again when they come. */
    fun goOnAt(spot: IntArray?) {
        leftAt = spot?.takeIf { it.size == 2 }?.let { it[0] to it[1] }
    }

    private fun put(sheet: LyricsSheet) {
        way?.cancel()
        dimming?.cancel()
        this.sheet = sheet
        column.removeAllViews()
        lines.clear()
        val inflater = LayoutInflater.from(context)
        val size = resources.getDimension(if (sheet.isTimed) R.dimen.lyrics_timed else R.dimen.lyrics_plain)
        for (row in sheet.rows) {
            val view = inflater.inflate(if (sheet.isTimed) R.layout.row_lyric else R.layout.row_lyric_plain, column, false) as TextView
            view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size)
            view.text = row.text
            val at = row.at
            if (at != null) {
                if (row.text.isEmpty()) rest(view, size)
                view.setOnClickListener { onChosen(at) }
                view.accessibilityDelegate = Taps(R.string.lyrics_from_here)
            } else if (row.text.isEmpty()) {
                // Between two verses there is room, and nothing for a screen reader to stop at.
                view.setTextSize(TypedValue.COMPLEX_UNIT_PX, size * VERSES_APART)
                view.readOut(false)
            }
            column.addView(view)
            lines.add(Line(view))
        }
        // Whose they are, under the last of them. It is none of the rows: nothing lights it, and a tap on it does nothing.
        if (sheet.saysWhoseTheyAre) column.addView(inflater.inflate(R.layout.row_lyric_rights, column, false))
        isVerticalScrollBarEnabled = !sheet.isTimed
        placed = false
        fresh = true
    }

    /** A stretch with no singing has a note where the others have their words. */
    private fun rest(view: TextView, size: Float) {
        val high = (size * NOTE_HIGH).roundToInt()
        view.setCompoundDrawablesRelative(context.getDrawable(R.drawable.ic_note)?.mutate()?.apply { setBounds(0, 0, high, high) }, null, null, null)
        view.contentDescription = context.getString(R.string.lyrics_rest)
    }

    // MARK: How bright they are

    private fun brighten(atOnce: Boolean) {
        val sheet = sheet ?: return
        dimming?.cancel()
        lines.forEachIndexed { at, line ->
            line.from = line.bright
            line.to = if (!sheet.isTimed || sheet.isSung(at, sung)) 1f else if (moved) LOOKED_THROUGH else 0f
        }
        val changing = lines.filter { it.to != it.bright }
        if (changing.isEmpty()) return
        if (atOnce) return changing.forEach { paint(it, it.to) }
        dimming = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = DIMS_IN
            addUpdateListener { now -> for (line in changing) paint(line, line.from + (line.to - line.from) * now.animatedFraction) }
            start()
        }
    }

    /** It is the letters that are fainter, and not the view: what a tap lights up is as bright on every row. */
    private fun paint(line: Line, part: Float) {
        line.bright = part
        val color = bright and 0xFFFFFF or (faint + (255 - faint) * part).roundToInt().shl(24)
        line.view.setTextColor(color)
        if (line.view.text.isEmpty()) line.view.compoundDrawableTintList = ColorStateList.valueOf(color)
    }

    // MARK: Where they are

    /** The part of the way down at which a row has its place, in the view and in the row itself. */
    private val part: Float get() = if (isTimed) SUNG_AT else 0f

    private fun placeOf(row: Int): Int {
        val view = lines.getOrNull(row)?.view ?: return scrollY
        val to = view.top + part * view.height - part * height
        return to.roundToInt().coerceIn(0, maxOf(column.height - height, 0))
    }

    private fun go(row: Int) {
        way?.cancel()
        val to = placeOf(row)
        if (to == scrollY) return
        way = ValueAnimator.ofInt(scrollY, to).apply {
            duration = GOES_IN
            interpolator = AccelerateDecelerateInterpolator()
            addUpdateListener { move(it.animatedValue as Int) }
            start()
        }
    }

    private fun move(to: Int) {
        byItself = true
        scrollTo(0, to)
        byItself = false
    }

    /** With times there is room over the first row and under the last, so that each of them can come to the place of the one that is sung. */
    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val high = MeasureSpec.getSize(heightSpec)
        val over = if (isTimed) (high * SUNG_AT).roundToInt() else (PLAIN_OVER * resources.displayMetrics.density).roundToInt()
        val under = if (isTimed) high - over else (high * PLAIN_UNDER).roundToInt()
        measuring = true
        if (column.paddingTop != over || column.paddingBottom != under) column.setPadding(0, over, 0, under)
        setFadingEdgeLength((high * FADES).roundToInt())
        measuring = false
        super.onMeasure(widthSpec, heightSpec)
    }

    /** The room that is set while they are measured is measured right then, and asks for no further round. */
    override fun requestLayout() {
        if (!measuring) super.requestLayout()
    }

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        // With another height or width the row is in another place, and the words are there at once.
        if (changed) placed = false
        byItself = true
        super.onLayout(changed, left, top, right, bottom)
        if (!placed && height > 0 && sheet != null) {
            way?.cancel()
            val kept = leftAt?.takeIf { !isTimed && it.first == sheet.hashCode() }?.second
            val row = row ?: if (isTimed && fresh) sung ?: 0 else null
            when {
                row != null -> scrollTo(0, placeOf(row))
                kept != null -> scrollTo(0, placeOf(kept) - column.paddingTop)
                fresh -> scrollTo(0, 0)
            }
            leftAt = null
            placed = true
            fresh = false
        }
        byItself = false
    }

    // With times they fade at both ends by as much at any time, for there is always more to come. Without, Android's own way tells where they end.
    override fun getTopFadingEdgeStrength(): Float = if (isTimed) FADES_OVER else super.getTopFadingEdgeStrength() * FADES_OVER

    override fun getBottomFadingEdgeStrength(): Float = if (isTimed) 1f else super.getBottomFadingEdgeStrength() * FADES_OVER

    // MARK: What the listener does

    override fun onScrollChanged(left: Int, top: Int, oldLeft: Int, oldTop: Int) {
        super.onScrollChanged(left, top, oldLeft, oldTop)
        if (!byItself && top != oldTop) onMoved()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        val down = event.actionMasked == MotionEvent.ACTION_DOWN
        val up = event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL
        // They stand still under the finger, so that the row it came down on is the one it lets go.
        if (down) {
            way?.cancel()
            onHeld(true)
        }
        val taken = super.dispatchTouchEvent(event)
        if (up) onHeld(false)
        return taken
    }

    private companion object {
        /** How far down the row that is sung has its place, as a part of the height. What comes next has the most of the room. */
        const val SUNG_AT = 0.38f

        /** How bright the rows that are not sung are while the listener looks through them. */
        const val LOOKED_THROUGH = 0.5f

        /**
         * How long the words take to go to the next row, and the rows to become brighter or fainter, in
         * milliseconds. A row begins [LyricsSheet.AHEAD] before its time. It took 300 ms to become
         * bright, and was so a tenth of a second after its time.
         */
        const val GOES_IN = 450L
        const val DIMS_IN = 200L

        /** Over how much of the height the words fade out at the foot, and over which part of that at the top. */
        const val FADES = 0.2f
        const val FADES_OVER = 0.6f

        /** The room over words without times, in dp, and the room under them as a part of the height. */
        const val PLAIN_OVER = 12
        const val PLAIN_UNDER = 0.3f

        /** How high the room between two verses is, and how high a note, against the size of the letters. */
        const val VERSES_APART = 0.6f
        const val NOTE_HIGH = 1.15f
    }
}
