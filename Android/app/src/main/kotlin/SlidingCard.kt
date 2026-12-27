// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.annotation.SuppressLint
import android.content.Context
import android.util.AttributeSet
import android.view.MotionEvent
import android.view.VelocityTracker
import android.view.ViewConfiguration
import android.widget.LinearLayout
import kotlin.math.abs

/**
 * A card with a notice on it that the listener can put away: with a tap, or by sliding it out
 * sideways with a finger, as Android's own notices go. By itself it goes the same way.
 *
 * It lies in the page with the track's names, and never over the picture or the position. A sweep
 * across the picture skips a track, so a slide that missed a card there would change what plays.
 *
 * A slide is one that has gone a third of the card's width, or a quick one. After any other the
 * card comes back.
 */
class SlidingCard(context: Context, attributes: AttributeSet?) : LinearLayout(context, attributes) {
    /** The listener has put the card away. Whoever is told has it [go]. */
    var onAway: (() -> Unit)? = null

    /** The card has slid out. Whoever is told says for how long its room is to stay open yet, in milliseconds. */
    var onOut: (() -> Long)? = null

    /** The room the card had is about to be closed. */
    var onClosing: (() -> Unit)? = null

    /** From the moment the card is to go until it comes again. */
    private var going = false

    /** Where on the screen the finger came down, and from where the card is moved by it. */
    private var downAt = 0f
    private var downHeight = 0f
    private var sliding = false
    private var speed: VelocityTracker? = null

    private val close = Runnable {
        onClosing?.invoke()
        visibility = GONE
    }

    init {
        setOnClickListener { onAway?.invoke() }
        accessibilityDelegate = Taps(R.string.device_put_away)
    }

    /** Puts the card in its place, wherever it was left. */
    fun come() {
        rest()
        going = false
        translationX = 0f
        alpha = 1f
        visibility = VISIBLE
    }

    /** Has the card slide out, on from where a finger left it, and closes the room it had. */
    fun go() {
        if (visibility != VISIBLE || going) return
        rest()
        going = true
        val aside = if (translationX < 0) -width else width
        animate().translationX(aside.toFloat()).alpha(0f).setDuration(GOES_IN).withEndAction {
            val stays = onOut?.invoke() ?: 0L
            if (stays > 0) postDelayed(close, stays) else close.run()
        }.start()
    }

    /** Takes the card away with nothing moving. */
    fun leave() {
        rest()
        going = true
        visibility = GONE
    }

    /** Ends whatever is on its way. */
    private fun rest() {
        animate().cancel()
        removeCallbacks(close)
    }

    // A touch that is no slide goes on to Android's own, which makes a click of a tap.
    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (going) return true
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                animate().cancel()
                downAt = event.rawX - translationX
                downHeight = event.rawY
                sliding = false
                speed = VelocityTracker.obtain()
            }
            MotionEvent.ACTION_MOVE -> slide(event)
        }
        // The card moves under the finger, so what is told of the finger is where it is on the card. Its speed is over the page.
        speed?.let { tracker ->
            val over = MotionEvent.obtain(event)
            over.offsetLocation(translationX, 0f)
            tracker.addMovement(over)
            over.recycle()
        }
        val slid = sliding
        when (event.actionMasked) {
            MotionEvent.ACTION_UP -> letGo(told = true)
            MotionEvent.ACTION_CANCEL -> letGo(told = false)
        }
        return slid || super.onTouchEvent(event)
    }

    private fun slide(event: MotionEvent) {
        val across = event.rawX - downAt
        if (!sliding) {
            if (abs(across) < ViewConfiguration.get(context).scaledTouchSlop || abs(across) < abs(event.rawY - downHeight)) return
            sliding = true
            // From here on it is no tap, and the page under the card does not scroll.
            val ended = MotionEvent.obtain(event)
            ended.action = MotionEvent.ACTION_CANCEL
            super.onTouchEvent(ended)
            ended.recycle()
            parent?.requestDisallowInterceptTouchEvent(true)
        }
        translationX = across
        alpha = (1 - abs(across) / width.coerceAtLeast(1)).coerceIn(0f, 1f)
    }

    /** The finger is off the card. `told` is false where Android took the touch away for something else. */
    private fun letGo(told: Boolean) {
        val tracker = speed
        speed = null
        if (sliding) {
            sliding = false
            tracker?.computeCurrentVelocity(1_000)
            val quick = (tracker?.xVelocity ?: 0f) / resources.displayMetrics.density
            val far = abs(translationX) > width / 3f
            // A quick move back is a change of mind, however far the card had gone.
            val out = if (abs(quick) > QUICK) quick > 0 == translationX > 0 else far
            if (told && out) onAway?.invoke()
            if (!going) animate().translationX(0f).alpha(1f).setDuration(GOES_IN).start()
        }
        tracker?.recycle()
    }

    private companion object {
        /** How fast a finger goes that means it, in dp a second. */
        const val QUICK = 500

        /** How long the card takes to slide out, or to come back, in milliseconds. */
        const val GOES_IN = 220L
    }
}
