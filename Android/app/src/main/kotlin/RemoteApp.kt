// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.TypedValue
import android.view.ContextThemeWrapper
import android.view.WindowManager
import org.ratecue.remote.core.Arrangement
import org.ratecue.remote.core.DeviceWays
import org.ratecue.remote.core.Timer

/** The app. It holds the one [Controller], which every screen shows and none owns. */
class RemoteApp : Application() {
    lateinit var controller: Controller
        private set

    override fun onCreate() {
        super.onCreate()
        controller = Controller(this)
    }
}

val Activity.controller: Controller get() = (application as RemoteApp).controller

/** The session's clock and its thread: the app's main thread. */
class MainTimer : Timer {
    private val handler = Handler(Looper.getMainLooper())

    override fun tick(): Long = SystemClock.elapsedRealtime()

    override fun after(millis: Long, action: () -> Unit): Timer.Pending {
        val work = Runnable(action)
        handler.postDelayed(work, millis)
        return Timer.Pending { handler.removeCallbacks(work) }
    }

    fun post(action: () -> Unit) {
        handler.post(action)
    }
}

/** What the listener chose in Settings. None of it is secret. */
class Options(context: Context) {
    private val kept = context.getSharedPreferences("options", Context.MODE_PRIVATE)

    /** Off unless chosen: a screen left on for hours can keep a faint image of what it showed. */
    var keepScreenOn: Boolean
        get() = kept.getBoolean("keepScreenOn", false)
        set(value) = kept.edit().putBoolean("keepScreenOn", value).apply()

    /**
     * Presentation Mode: the screen stays on while Music plays, and what plays is shown alone once
     * nobody has touched it for a while. The owner asked for it on Dec 27, 2026. Off unless chosen.
     */
    var presentation: Boolean
        get() = kept.getBoolean("presentation", false)
        set(value) = kept.edit().putBoolean("presentation", value).apply()

    /**
     * Whether the helper may ask LRCLIB, a service on the web, for the words of what plays. The
     * listener is asked on the page with the words, once on each device. No, until then.
     */
    var lyricsFromLRCLIB: Boolean
        get() = kept.getBoolean("lyricsFromLRCLIB", false)
        set(value) = kept.edit().putBoolean("lyricsFromLRCLIB", value).apply()

    /** Dark unless chosen: the remote is used in a dark room. */
    var light: Boolean
        get() = kept.getBoolean("light", false)
        set(value) = kept.edit().putBoolean("light", value).apply()

    /** What is seen on Now Playing of a device that does not have the track's format. */
    var deviceWays: DeviceWays
        get() = DeviceWays.read(kept.getString("deviceDiffers", null), kept.getString("deviceOnPurpose", null))
        set(value) = kept.edit().putString("deviceDiffers", value.differs.wire).putString("deviceOnPurpose", value.onPurpose.wire).apply()
}

/** The theme of the look that was chosen. */
val Activity.look: Int get() = if (controller.options.light) R.style.Theme_Remote_Light else R.style.Theme_Remote_Dark

/** Gives a screen the look that was chosen, and keeps it on when that was chosen. Called before the screen's views are made. */
fun Activity.dress() {
    setTheme(look)
    staysOn(controller.options.keepScreenOn)
}

/**
 * Keeps the screen on while this one is in front, or leaves it to the device's own setting. Android
 * lays the window out anew each time it is told, so it is told only where that is another than before.
 */
fun Activity.staysOn(on: Boolean) {
    val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
    if ((window.attributes.flags and flag != 0) == on) return
    if (on) window.addFlags(flag) else window.clearFlags(flag)
}

/** True where the app's window is a tablet's, which the library and Now Playing share. */
val Activity.onTablet: Boolean get() = Arrangement.isTablet(resources.configuration.smallestScreenWidthDp)

/** The room the app's window has. */
val Activity.windowRoom: Arrangement.Room get() = resources.configuration.let { Arrangement.Room(it.screenWidthDp, it.screenHeightDp) }

/**
 * A context for views that have this room and not the whole window. Their layouts and their sizes
 * are then those of a screen as large as the room, upright or on its side.
 */
fun Activity.roomed(room: Arrangement.Room): Context = ContextThemeWrapper(this, look).apply {
    applyOverrideConfiguration(
        Configuration().apply {
            // A new configuration has the usual size of text. With none the listener's own is kept.
            fontScale = 0f
            screenWidthDp = room.wide
            screenHeightDp = room.high
            orientation = if (room.sideways) Configuration.ORIENTATION_LANDSCAPE else Configuration.ORIENTATION_PORTRAIT
        },
    )
}

/**
 * Has the change of screen that was just asked for slide sideways. The screens lie side by side:
 * the library, an album, Now Playing. So the way from Now Playing to the library is a way back,
 * as in Apple's iTunes Remote, whose arrangement of screens this app follows.
 */
@Suppress("DEPRECATION") // Its successor came with Android 14, and this app runs from Android 6.
fun Activity.slide(toTheRight: Boolean) {
    if (toTheRight) {
        overridePendingTransition(R.anim.in_from_right, R.anim.out_to_left)
    } else {
        overridePendingTransition(R.anim.in_from_left, R.anim.out_to_right)
    }
}

/** Has the change of screen that was just asked for made at once, with nothing moving. */
@Suppress("DEPRECATION") // As above.
fun Activity.still() = overridePendingTransition(0, 0)

/**
 * How much is left of a title that is not to be tapped, or that Music goes past. It is plainly fainter
 * than the others, and is still read: 4.5 to 1 against the ground, in both looks.
 */
const val STANDS_BACK = 0.6f

/** One of the look's colors, such as `R.attr.remoteConfirmed`. */
fun Context.color(attribute: Int): Int {
    val value = TypedValue()
    theme.resolveAttribute(attribute, value, true)
    return value.data
}
