// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Parcelable
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ListView
import android.widget.TextView
import org.ratecue.remote.core.Arrangement
import org.ratecue.remote.core.Arrangement.Kind
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Says

/**
 * A tablet's window, which the library and Now Playing share: side by side, or the library over Now
 * Playing with the tablet held upright. [Arrangement] says which, by the window's size. A window
 * with too little room for both has one at a time, as a phone has.
 *
 * Where a phone opens a screen for one of the library's lists or for an album, here it takes the
 * place of what was on the library's side, and the way back is the same. What is open there is the
 * [Controller]'s, so it is found again when the tablet has been turned.
 *
 * Each side is laid out by the room it has, as a phone's screen of that size is.
 */
class TabletPane(
    activity: Activity,
    private val arrangement: Arrangement,
    private val stepsChanged: () -> Unit,
    saved: Bundle?,
) : Pane(activity, window(activity, arrangement)), Moves {
    /** True where the two are on show together. */
    private val beside = arrangement.kind != Kind.OneAtATime

    private val librarySide: Side = findViewById(R.id.tablet_library)
    private val playingSide: Side = findViewById(R.id.tablet_playing)

    /** The line over the two: the state of the connection. With one at a time each side has its own, as on a phone. */
    private val link: TextView? = root.findViewById(R.id.tablet_link)
    private val playing: NowPlayingPane

    /** The library, and after it what was opened from it, each from the one before. The last is the one on show. */
    private val trail = ArrayList<Pane>()

    /** How far a pane's list was moved before the window was made again. It is given back once the pane has its lines. All else the panes show is the controller's. */
    private val kept = HashMap<Pane, Parcelable>()

    /**
     * With one at a time: true while the library's side is the one on show. With both on show it is
     * true when that side was touched last, so that a tablet turned to where there is room for one
     * shows the one that was in use.
     */
    private var ahead = false

    /** With one at a time: true while Now Playing came over a list or an album, to which its way back leads. */
    private var over = false

    /** True while the window is on show, and true for each side while it is. */
    private var started = false
    private var libraryUp = false
    private var playingUp = false

    init {
        val density = resources.displayMetrics.density
        when (arrangement.kind) {
            Kind.SideBySide -> librarySide.layoutParams.apply {
                width = (arrangement.library.wide * density).toInt() - ((this as? ViewGroup.MarginLayoutParams)?.marginStart ?: 0)
            }
            Kind.OneOverTheOther -> playingSide.layoutParams.height = (arrangement.playing.high * density).toInt()
            Kind.OneAtATime -> Unit
        }
        if (beside) {
            // The library is on a panel with round corners, and what is moved under them is cut off by them.
            librarySide.clipToOutline = true
            librarySide.onTouched = { ahead = true }
            playingSide.onTouched = { ahead = false }
        }
        val now = views(R.layout.now_playing, playingSide, arrangement.playing)
        // Side by side, the ground takes the picture's color behind the library too.
        playing = NowPlayingPane(
            activity,
            now,
            this,
            beside,
            behind = if (beside) root else now,
            offersLyrics = true,
            saved = saved?.getBundle(PLAYING),
            stepsChanged = stepsChanged,
        )
        place(playing, playingSide)
        root.findViewById<View>(R.id.tablet_settings)?.setOnClickListener { activity.goTo(Intent(activity, SettingsActivity::class.java)) }

        ahead = saved?.getBoolean(AHEAD) == true
        // What was open before the window was made again is open still.
        put(library(saved?.getBundle(TRAIL + 0)))
        var depth = 0
        while (controller.part(depth) != null) {
            put(list(depth))
            depth += 1
        }
        if (controller.album != null) put(album())
        // After Android has ended the app's process nothing is, and Now Playing is over nothing.
        over = saved?.getBoolean(OVER) == true && trail.size > 1
        giveBack(playing, saved?.getBundle(PLAYING))
        trail.forEachIndexed { at, pane -> giveBack(pane, saved?.getBundle(TRAIL + at)) }
        sides()
    }

    // The side that was touched last says whether somebody reads.
    override val reads: Boolean get() = ahead || playing.reads

    // MARK: What is made

    private fun views(layout: Int, into: ViewGroup, room: Arrangement.Room): View =
        LayoutInflater.from(activity.roomed(room)).inflate(layout, into, false)

    private fun library(saved: Bundle?) = LibraryPane(activity, views(R.layout.library, librarySide, arrangement.library), this, beside, saved)

    private fun list(depth: Int) = BrowsePane(activity, views(R.layout.browse, librarySide, arrangement.library), this, depth, beside)

    private fun album() = AlbumPane(activity, views(R.layout.album, librarySide, arrangement.library), this, beside)

    /** Puts a pane's views into its side. */
    private fun place(pane: Pane, side: ViewGroup) {
        // The panes have views of the same names, so what those keep is kept for each pane by itself.
        pane.root.isSaveFromParentEnabled = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) pane.root.accessibilityPaneTitle = pane.called
        side.addView(pane.root)
        // With one at a time a pane reaches under the system's bars, and is told how far they come as it is put in.
        pane.root.requestApplyInsets()
    }

    /** Puts a pane at the trail's end, over the one that was there. */
    private fun put(pane: Pane) {
        trail.lastOrNull()?.root?.visibility = View.GONE
        trail.add(pane)
        place(pane, librarySide)
    }

    // MARK: On show, and gone

    override fun shown() {
        super.shown()
        started = true
        sides()
    }

    override fun front() {
        if (libraryUp) trail.last().front()
        if (playingUp) playing.front()
    }

    override fun hidden() {
        started = false
        sides()
    }

    // One question is open at a time, over the whole window. What is asked of a song is the library side's, and the others are Now Playing's.
    override val turned: Question.Of? get() = playing.turned ?: trail.last().turned

    override fun ask(again: Question.Of) = when (again) {
        is Question.Of.Song, is Question.Of.Louder -> trail.last().ask(again)
        else -> playing.ask(again)
    }

    override fun closed() {
        for (pane in trail.asReversed()) pane.closed()
    }

    /**
     * Shows the sides there are to show, and tells each that has come on show or gone. With no
     * helper there is nothing to choose from: Now Playing then has the window, and says what to do.
     */
    private fun sides() {
        val library = paired && (beside || ahead)
        val now = beside || !library
        librarySide.visibility = if (library) View.VISIBLE else View.GONE
        playingSide.visibility = if (now) View.VISIBLE else View.GONE
        if (arrangement.kind == Kind.OneOverTheOther) {
            val high = if (library) (arrangement.playing.high * resources.displayMetrics.density).toInt() else ViewGroup.LayoutParams.MATCH_PARENT
            if (playingSide.layoutParams.height != high) playingSide.layoutParams = playingSide.layoutParams.apply { height = high }
        }
        // The flag goes first: a pane that comes on show may ask for something, and asking tells the window.
        if (libraryUp != (started && library)) {
            libraryUp = !libraryUp
            if (libraryUp) trail.last().shown() else trail.last().hidden()
        }
        if (playingUp != (started && now)) {
            playingUp = !playingUp
            if (playingUp) playing.shown() else playing.hidden()
        }
        if (!beside && libraryUp) plainBar()
    }

    private val paired: Boolean get() = controller.pairing != null && controller.link != Link.Removed

    /** Before Android 15 the bar over the window has a color of its own, which Now Playing gives it. The library's is plain. */
    @Suppress("DEPRECATION")
    private fun plainBar() {
        activity.window.statusBarColor = color(R.attr.remoteBackground)
    }

    override fun changed() {
        if (!paired) {
            ahead = false
            over = false
        }
        sides()
        // A list or an album goes when what it shows has gone, and all of them go with the helper.
        var left = trail.size
        while (left > 1 && (!paired || !trail[left - 1].stands)) left -= 1
        cut(left, slides = false)
        stepsChanged()
        link?.apply {
            say(if (paired) Says.link(controller.link, controller.pairing?.helper) else "", news = settled)
            setTextColor(color(if (controller.link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))
        }
        if (playingUp) update(playing)
        if (libraryUp) update(trail.last())
    }

    /** Has a pane show what there is now. The first time its list is put where it was before the window was made again. */
    private fun update(pane: Pane) {
        pane.update()
        kept.remove(pane)?.let { pane.list?.onRestoreInstanceState(it) }
    }

    private val Pane.list: ListView? get() = root.findViewById(R.id.list)

    // MARK: The moves

    override fun toNowPlaying() {
        if (beside || !ahead) return
        ahead = false
        // The library itself is to the left of Now Playing, and the way back from there leaves the app. A list or an album is under it.
        over = trail.size > 1
        turn(playingSide, fromTheRight = true)
    }

    override fun toLibrary() {
        if (beside || ahead) return
        ahead = true
        over = false
        turn(librarySide, fromTheRight = false)
    }

    /** With one at a time, the other side has just been asked for. */
    private fun turn(to: Side, fromTheRight: Boolean) {
        controller.secondTap.did()
        to.settle()
        sides()
        if (playingUp) update(playing)
        if (libraryUp) update(trail.last())
        front()
        come(to, fromTheRight)
        stepsChanged()
    }

    override fun toAlbum() = push(album())

    override fun toPart(depth: Int) = push(list(depth))

    override fun toSearch() {
        controller.secondTap.did()
        // The library has another list now than the one it kept its place in.
        kept.remove(trail.first())
        cut(1)
    }

    override fun toLyrics() = activity.openLyrics()

    override fun back() {
        if (trail.size > 1) cut(trail.size - 1) else toNowPlaying()
    }

    /** True while the library's side has a step to go back by. */
    private val librarySteps: Boolean get() = if (beside) trail.size > 1 else ahead || over

    override val steps: Boolean get() = librarySteps || playing.steps

    override fun stepBack(): Boolean {
        // Each side has its own way back, and the one in use goes first: the one on show, or of two the one last touched.
        if (!(ahead && librarySteps) && playing.stepBack()) return true
        if (!librarySteps) return false
        if (over) toLibrary() else back()
        return true
    }

    /** Has a pane take the place of the one on show, which it was opened from. */
    private fun push(pane: Pane) {
        controller.secondTap.did()
        val before = trail.last()
        put(pane)
        librarySide.settle()
        if (libraryUp) {
            pane.shown()
            before.hidden()
            update(pane)
            pane.front()
        }
        come(pane.root, fromTheRight = true)
        stepsChanged()
    }

    /** Puts away what is open on the library's side until this many are left, and shows the last of those. */
    private fun cut(left: Int, slides: Boolean = true) {
        if (trail.size <= left) return
        val before = trail.last()
        val gone = trail.subList(left, trail.size).toList().asReversed()
        trail.subList(left, trail.size).clear()
        val now = trail.last()
        now.root.visibility = View.VISIBLE
        librarySide.settle()
        if (libraryUp) {
            now.shown()
            before.hidden()
        }
        for (pane in gone) {
            kept.remove(pane)
            librarySide.removeView(pane.root)
            pane.closed()
        }
        if (libraryUp) {
            update(now)
            now.front()
        }
        if (slides) come(now.root, fromTheRight = false)
        stepsChanged()
    }

    /** Brings a view in from the side it lies to, over the little way that says which. */
    private fun come(view: View, fromTheRight: Boolean) {
        val by = COMES_BY * resources.displayMetrics.density
        view.animate().cancel()
        view.translationX = if (fromTheRight) by else -by
        view.alpha = 0f
        view.animate().translationX(0f).alpha(1f).setDuration(COMES_IN).start()
    }

    // MARK: What is kept while the window is made again

    override fun save(state: Bundle) {
        state.putBoolean(AHEAD, ahead)
        state.putBoolean(OVER, over)
        state.putBundle(PLAYING, keep(playing))
        trail.forEachIndexed { at, pane -> state.putBundle(TRAIL + at, keep(pane)) }
    }

    private fun keep(pane: Pane): Bundle {
        val own = Bundle()
        pane.save(own)
        // A pane that was not on show since the window was last made has not been given its place back.
        own.putParcelable(LIST, kept[pane] ?: pane.list?.onSaveInstanceState())
        return own
    }

    @Suppress("DEPRECATION") // Its successor came with Android 13, and this app runs from Android 6.
    private fun giveBack(pane: Pane, own: Bundle?) {
        own?.getParcelable<Parcelable>(LIST)?.let { kept[pane] = it }
    }

    private companion object {
        const val AHEAD = "ahead"
        const val OVER = "over"
        const val PLAYING = "playing"
        const val TRAIL = "trail"
        const val LIST = "list"

        /** How far a screen comes in from the side, in dp, and how long it takes. */
        const val COMES_BY = 48
        const val COMES_IN = 200L

        /** The window's own views: the places of the two sides. */
        fun window(activity: Activity, arrangement: Arrangement): View = activity.layoutInflater.inflate(
            when (arrangement.kind) {
                Kind.SideBySide -> R.layout.tablet_beside
                Kind.OneOverTheOther -> R.layout.tablet_over
                Kind.OneAtATime -> R.layout.tablet_one
            },
            activity.findViewById<ViewGroup>(android.R.id.content),
            false,
        )
    }
}
