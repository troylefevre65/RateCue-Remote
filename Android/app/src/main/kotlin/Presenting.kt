// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.view.inputmethod.InputMethodManager

/**
 * A screen that does its part in Presentation Mode: it stays on while Music plays, and has what
 * plays shown over it, alone, once nobody has touched it for a while. When either is so is for
 * [org.ratecue.remote.core.PresentationWatch] to say. This tells it of touches, and shows what it says.
 *
 * Any touch brings the rest back. It does nothing else: nobody has seen yet what lies under the
 * finger, and what plays may not be paused by it. The same goes for a key, and for Back.
 */
abstract class PresentingActivity : Activity(), Controller.Watcher, Controller.Stage {
    /** What plays, while it is shown alone over this screen. */
    private var alone: AlonePane? = null

    /** Back, from Android 16 on. It is for this before it is for any step the screen has of its own. */
    private val back = BackSteps(this, first = true) { controller.presentation.touched() }

    /** True while a finger is on the screen. */
    private var touching = false

    /** True while the present touch is one that brought the rest back, or came right after it. Nothing under it is to have it. */
    private var swallowing = false

    /** Until when a touch counts as the second half of such a one, by the time that touches are given. */
    private var quietUntil = 0L

    /** The key that brought the rest back, until it is let go. */
    private var keyTaken = KeyEvent.KEYCODE_UNKNOWN

    /** Where a mouse's pointer was last. */
    private var pointer: Pair<Float, Float>? = null

    /** What gives the screen its touches. */
    private val touches by lazy { Touches(this, controller.secondTap) { super.dispatchTouchEvent(it) } }

    private val reading = Runnable { if (controller.stage === this) controller.presentation.reads = reads }

    /** True where somebody may be reading: see [Pane.reads]. */
    protected abstract val reads: Boolean

    /** False for a screen that is itself for nobody to touch, and that what plays may not be shown over. */
    protected open val mayBeCovered: Boolean get() = true

    /** Shows what there is now. */
    protected abstract fun update()

    // Whoever has the screen read out, or goes through it with a switch, needs the controls, and touches nothing that the app is told of.
    final override val isFree: Boolean get() = mayBeCovered && hasWindowFocus() && !touching && !isReadOut && !isSwitched

    final override fun changed() {
        val watch = controller.presentation
        staysOn(controller.options.keepScreenOn || watch.keepsOn)
        if (!watch.isAlone) away() else if (alone == null && controller.stage === this) come()
        update()
        alone?.update()
        reading.run()
    }

    override fun onResume() {
        super.onResume()
        controller.stage = this
        reading.run()
    }

    override fun onPause() {
        super.onPause()
        touching = false
        if (controller.stage === this) controller.stage = null
    }

    /** The screen went out, or gave way to another. It is come back to with everything on it. */
    override fun onStop() {
        super.onStop()
        if (alone == null) return
        away(atOnce = true)
        controller.presentation.touched()
    }

    /** What lay over the screen has gone, such as a question or the device's own panel. Somebody is there. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        controller.secondTap.focused(this, hasFocus)
        if (hasFocus) controller.presentation.touched()
    }

    // MARK: What says that somebody is there

    private fun touched() {
        controller.presentation.touched()
        // What the touch opened or closed has done so after a moment.
        window.decorView.apply {
            removeCallbacks(reading)
            postDelayed(reading, DONE_BY)
        }
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        val begins = event.actionMasked == MotionEvent.ACTION_DOWN
        val ends = event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL
        if (begins) swallowing = alone != null || event.eventTime < quietUntil
        touching = !ends
        if (begins || ends) touched()
        if (!swallowing) return touches.pass(event)
        if (!ends) return true
        val second = controller.secondTap
        if (event.downTime < quietUntil && second.isSecond(event.rawX, event.rawY, event.eventTime)) {
            // One more tap there begins nothing anew: whoever hits the place of Pause again and again, since the music is too loud, is to get through.
            second.kept(event.eventTime)
        } else {
            quietUntil = event.eventTime + ViewConfiguration.getDoubleTapTimeout()
            // Whoever taps twice can take longer than that. The second is not for what lies there now either, at the place of the first.
            second.tapped(event.rawX, event.rawY, event.eventTime)
            second.did()
        }
        return true
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // The volume's keys, a headset's and the like are Android's. Whoever presses one does not ask for the controls.
        if (event.isSystem && event.keyCode != KeyEvent.KEYCODE_BACK) return super.dispatchKeyEvent(event)
        // From Android 16 on the key comes here too, before the step that was given to Android for it. Taken here, it would leave the app.
        if (alone != null && event.keyCode == KeyEvent.KEYCODE_BACK && Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) return super.dispatchKeyEvent(event)
        val pressed = event.action == KeyEvent.ACTION_DOWN
        if (pressed && event.repeatCount == 0) keyTaken = if (alone == null) KeyEvent.KEYCODE_UNKNOWN else event.keyCode
        touched()
        if (event.keyCode != keyTaken) return super.dispatchKeyEvent(event)
        if (!pressed) keyTaken = KeyEvent.KEYCODE_UNKNOWN
        return true
    }

    /** A mouse's wheel, or its pointer going over the screen. One that lies still is told of as well, whenever something else comes under it. */
    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        val before = pointer
        val now = event.x to event.y
        pointer = now
        val moves = event.actionMasked == MotionEvent.ACTION_HOVER_MOVE && before != null && before != now
        if (!moves && event.actionMasked != MotionEvent.ACTION_SCROLL) return super.dispatchGenericMotionEvent(event)
        val taken = alone != null
        touched()
        return taken || super.dispatchGenericMotionEvent(event)
    }

    // MARK: What plays, alone

    private fun come() {
        val window = window.decorView as ViewGroup
        (getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager)?.hideSoftInputFromWindow(window.windowToken, 0)
        val made = AlonePane(this, window)
        alone = made
        window.addView(made.root)
        made.shown()
        back.take(true)
        beneath(isRead = false)
        camera(isUnder = true)
        made.root.alpha = 0f
        // The bars go once nothing of the screen is seen any more. It is laid out anew without them.
        made.root.animate().alpha(1f).setDuration(COMES_IN).withLayer().withEndAction { if (alone === made) bars(shown = false) }.start()
    }

    private fun away(atOnce: Boolean = false) {
        val gone = alone ?: return
        alone = null
        // It goes by itself as well, as with a Music that is closed. A finger on its way to it was to bring the rest back, and nothing else.
        if (!touching) controller.secondTap.changed(gone.root)
        gone.hidden()
        back.take(false)
        beneath(isRead = true)
        bars(shown = true)
        fun leaves() {
            (window.decorView as ViewGroup).removeView(gone.root)
            if (alone == null) camera(isUnder = false)
        }
        val going = gone.root.animate()
        if (atOnce) {
            going.cancel()
            leaves()
        } else {
            going.alpha(0f).setDuration(GOES_IN).withLayer().withEndAction(::leaves).start()
        }
    }

    /** What lies under it is not there for a service that goes through the screen. */
    private fun beneath(isRead: Boolean) {
        findViewById<View>(android.R.id.content).importantForAccessibility =
            if (isRead) View.IMPORTANT_FOR_ACCESSIBILITY_AUTO else View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
    }

    /** Android's own bars go with the rest: they would stand in one place all evening. A swipe from an edge brings them for a moment. */
    private fun bars(shown: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return barsBefore11(shown)
        val bars = window.insetsController ?: return
        bars.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        if (shown) bars.show(WindowInsets.Type.systemBars()) else bars.hide(WindowInsets.Type.systemBars())
    }

    @Suppress("DEPRECATION")
    private fun barsBefore11(shown: Boolean) {
        // The window has all of the screen in any case. Stable, for what lies beneath is to keep the room it had: told to
        // take more, it would keep some of it when the bars are back.
        val away = View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_FULLSCREEN or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE
        val view = window.decorView
        view.systemUiVisibility = if (shown) view.systemUiVisibility and away.inv() else view.systemUiVisibility or away
    }

    /**
     * Up to Android 14 a window whose bar at the top has gone begins under the camera there, with a
     * black strip over it, unless it says that it takes the strip too. Since then every window of an
     * app like this one has all of the screen. On its side a screen has the strip in any case.
     */
    private fun camera(isUnder: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P || Build.VERSION.SDK_INT > Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return
        if (resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) return
        window.attributes = window.attributes.apply {
            layoutInDisplayCutoutMode = if (isUnder) {
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            } else {
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT
            }
        }
    }

    private companion object {
        /** How long what plays takes to come over the rest, and to go from it, in milliseconds. */
        const val COMES_IN = 500L
        const val GOES_IN = 180L

        /** By when a touch has opened or closed what it was meant for. */
        const val DONE_BY = 500L
    }
}
