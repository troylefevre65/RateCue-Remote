// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.SystemClock
import android.view.MotionEvent
import android.view.ViewConfiguration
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
 */
class Touches(context: Context, private val second: SecondTap, private val window: (MotionEvent) -> Boolean) {
    /** How far a finger goes before Android takes it for one that moves. */
    private val slop = ViewConfiguration.get(context).scaledTouchSlop

    /** How the touch began that is held back. Null while none is. */
    private var held: MotionEvent? = null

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
                // Before the window has it: what the tap does comes after this.
                if (event.actionMasked == MotionEvent.ACTION_UP) second.tapped(event.rawX, event.rawY, event.eventTime)
            }
            else -> if (began != null) {
                if (event.pointerCount == 1 && hypot(event.rawX - began.rawX, event.rawY - began.rawY) <= slop) return true
                window(began)
                forget()
            }
        }
        return window(event)
    }

    private fun forget() {
        held?.recycle()
        held = null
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
