// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.content.Context
import android.content.res.Resources
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.TextView
import kotlin.math.roundToInt

/**
 * The moves from one screen to another. On a phone each screen has the window to itself, and a move
 * opens or closes one. On a tablet the library and Now Playing share the window, and most moves are
 * made on the library's side of it.
 */
interface Moves {
    /** To Now Playing, from the bar at the foot of the library, of a list or of an album. */
    fun toNowPlaying()

    /** To the library, which is to the left of Now Playing. */
    fun toLibrary()

    /** To the album that was just opened. */
    fun toAlbum()

    /** To the one of the library's lists that was just opened, which is at this depth. */
    fun toPart(depth: Int)

    /** To the library itself, which was just given something to search for. What is open over it is put away. */
    fun toSearch()

    /** To the words of the track that plays, which have the window to themselves on every device. */
    fun toLyrics()

    /** Back to what the screen was opened from. */
    fun back()
}

/**
 * One of the app's screens, apart from the window it is in: what it draws and what it does. On a
 * phone a [PaneActivity] has one of them, and the whole window for it. On a tablet a [TabletPane]
 * has two in one window.
 *
 * A pane holds nothing that is not of the screen itself. What it shows is the [Controller]'s.
 */
abstract class Pane(protected val activity: Activity, val root: View) {
    /** The context the pane's views were made in. On a tablet it has the room the pane was given, and not the window's. */
    protected val context: Context = root.context
    protected val controller: Controller = activity.controller
    protected val resources: Resources get() = context.resources

    /** What the pane asks in a window over the screen. */
    protected val question = Question(activity)

    /** The ways to play a song that is in one of the pane's lines. */
    protected val ways = SongChoices(activity, question)

    /** What the kind of pane is called. */
    open val name: Int = R.string.app_name

    /** What the pane is called where the screen is read out. It is said as the pane comes. */
    open val called: String get() = context.getString(name)

    /**
     * False until the pane has shown what there was as it came on show. What changes after that is
     * news, and is read out in the lines that are made for it. What was there as it came is not:
     * it would be read in place of the pane's name.
     */
    protected var settled = false
        private set

    /** True where somebody may be reading, and so leaves the device alone for longer. What plays is then shown alone later. */
    open val reads: Boolean get() = true

    /** False once what the pane shows is no longer there to show. It is then put away. */
    open val stands: Boolean get() = true

    /** True while the pane has a step of its own to go back by, before the app is left. */
    open val steps: Boolean get() = false

    /** Goes back by one step of its own. False when there is none. */
    open fun stepBack(): Boolean = false

    /** The pane has come on show. */
    open fun shown() {
        settled = false
    }

    /** The pane is in front, and can be tapped. */
    open fun front() = Unit

    /** The pane has gone from sight. */
    open fun hidden() = Unit

    /** What the pane had open over the screen as the device was turned, or as it went from sight, and is to be asked again. */
    open val turned: Question.Of? get() = question.turned

    /** Asks again what was open as the device was turned, or as the screen went from sight. The pane is on show, and has what there is to show. */
    open fun ask(again: Question.Of) {
        when (again) {
            is Question.Of.Song -> ways.offer(again.song)
            is Question.Of.Louder -> ways.askAgain(again)
            else -> Unit
        }
    }

    /** The pane was put away for good, and is not to be made again for a turned screen. */
    open fun closed() = Unit

    /** Something the pane shows has changed. */
    abstract fun changed()

    /** Has the pane show what there is now, for whoever has it on show. */
    fun update() {
        changed()
        settled = true
    }

    /** Keeps what is the pane's own, for when it is made again. What its views keep of themselves is not among it. */
    open fun save(state: Bundle) = Unit

    /**
     * Has Android put back into the pane's views what was in them when the screen was last left,
     * which `views` does. For a view it is as if the listener had typed or chosen it just now.
     */
    open fun putBack(views: () -> Unit) = views()

    protected fun <T : View> findViewById(id: Int): T = root.findViewById(id)

    protected fun color(attribute: Int): Int = context.color(attribute)

    /**
     * Has a line of words be one to tap, which asks again for what did not come, or words alone. As
     * one to tap it is as high as a finger needs, with its words in the middle, and has the mark
     * for asking again at its end. It is no higher than its words otherwise.
     */
    protected fun TextView.asksAgain(can: Boolean) {
        val density = resources.displayMetrics.density
        val least = if (can) (TAPPED * density).roundToInt() else 0
        // The state comes once a second, and the line is made anew only where something is another.
        if (isClickable == can && minHeight == least) return
        // The list has come by itself, and its first line will be where these words are still.
        if (isClickable && !can) controller.secondTap.changed(this)
        isClickable = can
        gravity = Gravity.CENTER_VERTICAL or Gravity.START
        minHeight = least
        compoundDrawablePadding = (GAP * density).roundToInt()
        setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, if (can) R.drawable.ic_refresh else 0, 0)
        accessibilityDelegate = if (can) Taps(R.string.ask_again) else null
    }

    private companion object {
        /** The least height of what is tapped, in dp, as Android asks for it. */
        const val TAPPED = 48

        /** The room between such a line's words and its mark, in dp. */
        const val GAP = 12
    }
}
