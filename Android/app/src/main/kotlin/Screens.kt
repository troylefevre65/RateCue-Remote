// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.annotation.SuppressLint
import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentName
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import org.ratecue.remote.core.Arrangement

/**
 * A screen with the window to itself, as each has on a phone. What it draws and does is its
 * [Pane]'s, and the moves from it to another screen are made here.
 *
 * On a tablet the first screen has the whole of the app's window, and the others are not opened. A
 * phone that folds becomes a tablet when it is opened out, with such a screen in front. That screen
 * then gives way to the first, which finds what was open and shows it on the library's side. A
 * screen that is a `wholeWindow` on a tablet too, as the one with the words is, stays in front.
 */
abstract class PaneActivity : PresentingActivity(), Moves {
    private var light = false

    /** What the screen shows. Null for one that gives way to the first. */
    protected var pane: Pane? = null
        private set

    /** What the screen had open over it as the device was turned, or as it went from sight, until it is asked again. */
    private var toAsk: Question.Of? = null

    /** Makes what the screen shows. */
    protected abstract fun pane(saved: Bundle?): Pane

    /** True for the screen the app starts on, and for no other. */
    protected open val first: Boolean get() = false

    /** True for a screen that has the whole window on a tablet too, and opens over the first there. */
    protected open val wholeWindow: Boolean get() = false

    /** True for a screen that the app has already, under what is open. It goes again at once, and what is open is in front as it was. */
    protected open val isOneTooMany: Boolean get() = false

    /** True when what the screen showed is to be put away with it. It is not where a tablet's window has taken it over. */
    protected open val closes: Boolean get() = !controller.sided

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        light = controller.options.light
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null && isOneTooMany) {
            finish()
            still()
            return
        }
        if (!first && !wholeWindow && onTablet) {
            giveWay()
            return
        }
        val made = pane(savedInstanceState)
        pane = made
        toAsk = lastNonConfigurationInstance as? Question.Of
        // Android has this read out as the screen comes.
        title = made.called
        setContentView(made.root)
    }

    override fun onRetainNonConfigurationInstance(): Any? = pane?.turned ?: toAsk

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        pane?.save(outState)
    }

    override fun onRestoreInstanceState(savedInstanceState: Bundle) {
        val views = { super.onRestoreInstanceState(savedInstanceState) }
        pane?.putBack(views) ?: views()
    }

    override fun onStart() {
        super.onStart()
        val pane = pane ?: return
        dress()
        controller.watch(this)
        controller.shown()
        pane.shown()
        if (light != controller.options.light) {
            // The look was changed in Settings: the screen is made again in the new one.
            recreate()
            return
        }
        changed()
    }

    override fun onResume() {
        super.onResume()
        val pane = pane ?: return
        pane.front()
        val again = toAsk ?: return
        toAsk = null
        pane.ask(again)
    }

    override fun onStop() {
        super.onStop()
        val pane = pane ?: return
        controller.unwatch(this)
        pane.hidden()
        pane.turned?.let { toAsk = it }
        controller.hidden()
    }

    override fun onDestroy() {
        super.onDestroy()
        // Put away for good, and not to be made again for a turned phone: what it showed is no longer wanted.
        if (isFinishing && closes) pane?.closed()
    }

    override val reads: Boolean get() = pane?.reads != false

    override fun update() {
        pane?.update()
    }

    /** The views of a screen that has the window to itself. */
    protected fun views(layout: Int): View = layoutInflater.inflate(layout, findViewById<ViewGroup>(android.R.id.content), false)

    /** The app has a tablet's window now, in which the first screen shows what this one did. */
    protected open fun giveWay() {
        controller.sided = true
        startActivity(Intent(this, NowPlayingActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
        still()
    }

    override fun toNowPlaying() {
        // Now Playing comes over the list or the album, which is still here when the listener comes back from it.
        goTo(Intent(this, NowPlayingActivity::class.java).putExtra(NowPlayingActivity.OVER, true))
        slide(toTheRight = true)
    }

    override fun toLibrary() {
        goTo(Intent(this, LibraryActivity::class.java))
        slide(toTheRight = false)
    }

    override fun toAlbum() {
        goTo(Intent(this, AlbumActivity::class.java))
        slide(toTheRight = true)
    }

    override fun toPart(depth: Int) {
        goTo(Intent(this, BrowseActivity::class.java).putExtra(BrowseActivity.DEPTH, depth))
        slide(toTheRight = true)
    }

    override fun toSearch() {
        if (controller.part(0) != null) {
            // The album was opened from an artist's albums. The library screen is under that screen, and comes in front with the search.
            goTo(Intent(this, LibraryActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP))
            slide(toTheRight = false)
        } else {
            uncover()
        }
    }

    override fun toLyrics() = openLyrics()

    // Two taps on the arrow go back by two: another arrow is under the finger then.
    override fun back() = finish()
}

/** Opens the words of the track that plays, over what is there. */
internal fun Activity.openLyrics() {
    goTo(Intent(this, LyricsActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP))
    slide(toTheRight = true)
}

/**
 * Now Playing, and on a tablet the library beside it. It is the screen the app starts on, with the
 * library to its left.
 *
 * On a phone it also comes over an album or one of the library's lists when the bar at their foot
 * is tapped, and its way back then leads to that screen, which is as the listener left it.
 */
class NowPlayingActivity : PaneActivity() {
    /** True when this screen came over an album or a list, which is under it still. */
    private val over: Boolean by lazy { intent.getBooleanExtra(OVER, false) }
    private val steps = BackSteps(this) { pane?.stepBack() }

    override val first: Boolean get() = !over

    /**
     * True where this screen is at the foot of the app's screens already, and others are over it.
     *
     * "Open" in Android's installer opens an app in another way than its icon does, and Android takes
     * the icon for something new from then on. It has this screen come once more, over all that is
     * open, and does so with every tap on it.
     */
    override val isOneTooMany: Boolean get() = first && !isTaskRoot && atTheFoot == componentName

    /** The screen at the foot of those that this one came over. Null where Android does not say. */
    private val atTheFoot: ComponentName?
        @Suppress("DEPRECATION") // The number has another name since Android 10, and is still told by this one.
        get() = getSystemService(ActivityManager::class.java).appTasks
            // Asked of one that has ended since the list was made, Android throws.
            .mapNotNull { runCatching { it.taskInfo }.getOrNull() }
            .firstOrNull { it.id == taskId }?.baseActivity

    // What is open in a tablet's window is this screen's own, and goes with it.
    override val closes: Boolean get() = true

    override fun pane(saved: Bundle?): Pane {
        if (over) return NowPlayingPane(this, views(R.layout.now_playing), this, saved = saved, stepsChanged = ::stepsChanged)
        // A window that was a tablet's stays one when it is made as small as a phone's, so that what is open in it stays open.
        val shared = onTablet || saved?.getBoolean(SHARED) == true
        controller.sided = shared
        if (!shared) return NowPlayingPane(this, views(R.layout.now_playing), this, saved = saved, stepsChanged = ::stepsChanged)
        return TabletPane(this, windowRoom.let { Arrangement.of(it.wide, it.high) }, ::stepsChanged, saved)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        stepsChanged()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(SHARED, pane is TabletPane)
    }

    /** What this came over is under it, and gives way to the first screen in its turn. */
    override fun giveWay() {
        finish()
        still()
    }

    /** What Now Playing came over is to its left. The screen the app starts on leaves as any app does. */
    override fun finish() {
        super.finish()
        if (over) slide(toTheRight = false)
    }

    override fun toLibrary() = if (over) uncover() else super.toLibrary()

    private fun stepsChanged() = steps.take(pane?.steps == true)

    // Android up to 15 calls this for every app. From Android 16 on it is called for none made for that Android, and [BackSteps] has Back.
    @SuppressLint("GestureBackNavigation")
    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onBackPressed() {
        if (pane?.stepBack() != true) super.onBackPressed()
    }

    companion object {
        /** The extra that says this Now Playing came over an album or a list, and leads back to it. */
        const val OVER = "over"

        /** Kept with a screen that has the library beside it. */
        private const val SHARED = "shared"
    }
}

/** The library on a phone. */
class LibraryActivity : PaneActivity() {
    override fun pane(saved: Bundle?): Pane = LibraryPane(this, views(R.layout.library), this, saved = saved)

    /** Now Playing is to the right of the library, whichever way the listener goes there. */
    override fun finish() {
        super.finish()
        slide(toTheRight = true)
    }

    // The library was opened from Now Playing, which is under it.
    override fun toNowPlaying() = uncover()
}

/** One of the library's lists on a phone. */
class BrowseActivity : PaneActivity() {
    override fun pane(saved: Bundle?): Pane = BrowsePane(this, views(R.layout.browse), this, intent.getIntExtra(DEPTH, 0))

    /** What a list was opened from is to its left. */
    override fun finish() {
        super.finish()
        slide(toTheRight = false)
    }

    companion object {
        /** The extra that says which of the lists' screens this is: 0 for the one opened from the library screen. */
        const val DEPTH = "depth"
    }
}

/** An album on a phone. */
class AlbumActivity : PaneActivity() {
    override fun pane(saved: Bundle?): Pane = AlbumPane(this, views(R.layout.album), this)

    /** The results an album was opened from are to its left. */
    override fun finish() {
        super.finish()
        slide(toTheRight = false)
    }
}

/** The words of the track that plays, over the whole window. */
class LyricsActivity : PaneActivity() {
    override fun pane(saved: Bundle?): Pane = LyricsPane(this, views(R.layout.lyrics), this, saved)

    override val wholeWindow: Boolean get() = true

    // Whoever reads along touches nothing. What plays, shown alone, would take the words from them.
    override val mayBeCovered: Boolean get() = false

    // Now Playing has the way to the library where the arrow is here, and Play or the position under what the question is answered with.
    override fun back() = uncover()

    /** Now Playing is to its left. */
    override fun finish() {
        super.finish()
        slide(toTheRight = false)
    }
}

/**
 * Back, where a window has steps of its own to go back by. Android 16 is told beforehand that an
 * app wants Back, and leaves the app at it otherwise. It no longer calls an app's `onBackPressed`,
 * which has Back on every Android before. With `first` these steps come before any others.
 */
class BackSteps(private val activity: Activity, private val first: Boolean = false, private val step: () -> Unit) {
    /** What was given to Android to call, while it is with it. It is of a kind that Android has since its version 13. */
    private var given: Any? = null

    /** Has Back come here, or leave the app as it does by itself. */
    fun take(wanted: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.BAKLAVA || wanted == (given != null)) return
        val dispatcher = activity.onBackInvokedDispatcher
        if (wanted) {
            val call = OnBackInvokedCallback { step() }
            dispatcher.registerOnBackInvokedCallback(if (first) OnBackInvokedDispatcher.PRIORITY_OVERLAY else OnBackInvokedDispatcher.PRIORITY_DEFAULT, call)
            given = call
        } else {
            (given as? OnBackInvokedCallback)?.let(dispatcher::unregisterOnBackInvokedCallback)
            given = null
        }
    }
}
