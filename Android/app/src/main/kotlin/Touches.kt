// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.Window
import org.ratecue.remote.core.SecondTap
import kotlin.math.hypot

/**
 * Gives one of the app's windows its touches, all but the second of two taps where the first has
 * put something else under the finger. Which that is, is for [SecondTap] to say. All the windows
 * share it, since the first of the two is often in one of them and the second in another.
 *
 * A finger that moves is at something else: a list that has just come can be moved at once. So such
 * a touch is held back only until it is known whether it moves, and is given to the window whole then.
 * One that merely slides a little as it taps is not. A button takes that for a tap, and the bar with
 * the track's position for a new one.
 */
class Touches(context: Context, private val second: SecondTap, private val window: (MotionEvent) -> Boolean) {
    /**
     * How far a finger goes before it is taken for one that moves: as far as the second of two taps can
     * be from the first. Android has a sixth of that, and a tap that slides a little goes further.
     */
    private val far = SecondTap.NEAR * context.resources.displayMetrics.density

    /** How the touch began that is held back. Null while none is. */
    private var held: MotionEvent? = null

    /** True once another finger has come to the one that is held back. The window is given neither. */
    private var isJoined = false

    /** Gives this to the window, or holds it back. True where it was taken. */
    fun pass(event: MotionEvent): Boolean {
        val began = held
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                forget()
                if (second.isSecond(event.rawX, event.rawY, event.eventTime)) {
                    held = MotionEvent.obtain(event)
                    return true
                }
                // Up to Android 8.1 a finger beside a question closes it as it comes down, and nothing is told of its going up.
                second.tapped(event.rawX, event.rawY, event.eventTime)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                if (began != null) {
                    forget()
                    second.kept(event.eventTime)
                    return true
                }
                if (event.actionMasked == MotionEvent.ACTION_UP) {
                    // What the finger came down on has turned into something else meanwhile, by the tap before.
                    if (second.isSecond(event.rawX, event.rawY, event.eventTime)) return drop(event)
                    // Before the window has it: what the tap does comes after this.
                    second.tapped(event.rawX, event.rawY, event.eventTime)
                }
            }
            else -> if (began != null) {
                if (event.pointerCount > 1) isJoined = true
                if (isJoined || hypot(event.rawX - began.rawX, event.rawY - began.rawY) <= far) return true
                window(began)
                forget()
            }
        }
        return window(event)
    }

    /** Has the window let go of the touch that it has, and nothing come of it. */
    private fun drop(event: MotionEvent): Boolean {
        second.kept(event.eventTime)
        val end = MotionEvent.obtain(event).apply { action = MotionEvent.ACTION_CANCEL }
        return window(end).also { end.recycle() }
    }

    private fun forget() {
        held?.recycle()
        held = null
        isJoined = false
    }

    /**
     * Has a window that is not an [Activity]'s, such as a question's, get its touches through here
     * too. All else goes to whom it went before.
     */
    class Between(context: Context, second: SecondTap, private val own: Window.Callback) : Window.Callback by own {
        private val touches = Touches(context, second, own::dispatchTouchEvent)

        override fun dispatchTouchEvent(event: MotionEvent): Boolean = touches.pass(event)
    }
}

/** What was tapped has done what it is for, just now. Another tap at its place is its second half for a moment. */
fun SecondTap.did() = did(SystemClock.uptimeMillis())

/** The app comes in front, just now. */
fun SecondTap.arrives() = arrives(SystemClock.uptimeMillis())

/** This screen of the app's has the keys now, or has them no longer. */
fun SecondTap.focused(page: Activity, has: Boolean) {
    val at = SystemClock.uptimeMillis()
    val which = System.identityHashCode(page)
    if (has) came(at, which) else covered(at, which)
}

/** True where what was tapped has become something else since the finger was lifted. Android tells a button of its tap a moment after that. */
val SecondTap.isOvertaken: Boolean get() = isOvertaken(SystemClock.uptimeMillis())

/** True where this mark, which was tapped, is to do what it says. Android tells a button of its tap a moment after the finger was lifted, and the mark can have turned by then. */
fun SecondTap.turns(mark: SecondTap.Mark): Boolean = turns(mark, SystemClock.uptimeMillis())

/** This mark has turned into its opposite, just now. */
fun SecondTap.turned(mark: SecondTap.Mark, toPause: Boolean = false) = turned(mark, SystemClock.uptimeMillis(), toPause)

/**
 * The keyboard over this page goes, just now, since a key was tapped that says so. Android does not
 * say how much of the page it had. On an upright screen that is no more than half, and on one on its
 * side no more than two thirds.
 */
fun SecondTap.uncovered(page: View) {
    val place = IntArray(2).also(page::getLocationOnScreen)
    val above = if (page.height > page.width) page.height / 2 else page.height / 3
    uncovered(from = (place[1] + above).toFloat(), at = SystemClock.uptimeMillis())
}

/** What this view shows goes by itself, just now, or is another track's from now on. A finger that is on its way to it was not meant for what comes. */
fun SecondTap.changed(view: View) {
    if (!view.isShown) return
    val (left, top) = IntArray(2).also(view::getLocationOnScreen).map(Int::toFloat)
    changed(left, top, left + view.width, top + view.height, SystemClock.uptimeMillis())
}

/**
 * Has an eye on how far down the screen these are, for as long as their screen is there. One that
 * comes to another height by itself takes no tap for a moment where it was not before. What a finger
 * has scrolled was moved by somebody, and can be tapped at once.
 */
fun SecondTap.follows(vararg views: View) {
    fun heights() = views.map { view -> IntArray(2).also(view::getLocationOnScreen)[1].toFloat().let { it..it + view.height } }
    var before: List<ClosedFloatingPointRange<Float>>? = null
    val screen = views.first().viewTreeObserver
    screen.addOnGlobalLayoutListener {
        val now = heights()
        before?.forEachIndexed { which, from ->
            val view = views[which]
            if (from == now[which] || !view.isShown) return@forEachIndexed
            val left = IntArray(2).also(view::getLocationOnScreen)[0].toFloat()
            moved(left, left + view.width, from, now[which], SystemClock.uptimeMillis())
        }
        before = now
    }
    screen.addOnScrollChangedListener { before = heights() }
}

/** Opens another of the app's screens, as what was tapped asks for. A second tap on that does nothing on the screen that comes. */
fun Activity.goTo(screen: Intent) {
    controller.secondTap.opens()
    startActivity(screen)
}

/** Puts this screen away for the one beneath it, as what was tapped asks for. A second tap on that does nothing beneath. */
fun Activity.uncover() {
    controller.secondTap.opens()
    finish()
}
