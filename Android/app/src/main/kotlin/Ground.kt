// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.animation.ValueAnimator
import android.graphics.Bitmap
import android.graphics.drawable.GradientDrawable
import android.view.View
import org.ratecue.remote.core.Backdrop

/**
 * The ground behind what plays: the picture's color at its top, going down into the look's own by
 * the middle of the view that has it. `painted` is told the color at the top whenever it is
 * another, for the bar over the screen.
 */
class Ground(view: View, private val light: Boolean, private val painted: (Int) -> Unit = {}) {
    private val plain = view.context.color(R.attr.remoteBackground)
    private val drawn = GradientDrawable().apply { orientation = GradientDrawable.Orientation.TOP_BOTTOM }

    /** The color the top has now, the one it is on its way to, and the way there. */
    private var shown = plain
    private var wanted: Int? = null
    private var way: ValueAnimator? = null

    init {
        view.background = drawn
        paint(plain)
    }

    /**
     * Gives the ground the color of this picture, or the look's own for no picture and for the mark
     * that says there is none. The color comes over a moment, unless it is to be there at once.
     */
    fun picture(picture: Any?, atOnce: Boolean = false) {
        val color = (picture as? Bitmap)?.let(::tint) ?: plain
        if (color == wanted) return
        wanted = color
        way?.cancel()
        way = null
        if (atOnce) return paint(color)
        way = ValueAnimator.ofArgb(shown, color).apply {
            duration = TAKES
            addUpdateListener { paint(it.animatedValue as Int) }
            start()
        }
    }

    /** Tells the color at the top anew. The bar over the screen may have had another screen's since. */
    fun again() = painted(shown)

    /** Gives the ground the color it is on its way to, and does not leave it part of the way there. */
    fun settle() {
        way?.end()
    }

    /** The picture's color for this look, from a few points of it. Null when it cannot be had, and the ground is then plain. */
    private fun tint(picture: Bitmap): Int? = try {
        val small = Bitmap.createScaledBitmap(picture, SAMPLES, SAMPLES, true)
        val points = IntArray(SAMPLES * SAMPLES)
        small.getPixels(points, 0, SAMPLES, 0, 0, SAMPLES, SAMPLES)
        if (small !== picture) small.recycle()
        Backdrop.tint(points, light)
    } catch (_: RuntimeException) {
        null
    }

    private fun paint(top: Int) {
        shown = top
        drawn.colors = intArrayOf(top, Backdrop.between(top, plain, 0.5), plain, plain)
        painted(top)
    }

    private companion object {
        /** How long the ground takes to come to a new picture's color, and how many points across and down the color is taken from. */
        const val TAKES = 450L
        const val SAMPLES = 12
    }
}
