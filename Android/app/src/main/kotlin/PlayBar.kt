// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Outline
import android.graphics.Rect
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.Button
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.TransportAction
import kotlin.math.roundToInt

/**
 * The bar at the foot of the library and of an album. While the helper is playing what was chosen
 * it names the choice and says each stage as it happens, as the specification asks, and its words
 * have the whole bar. Otherwise it names what Music plays, with the track's picture before the
 * words and, after them, play or pause and the next track. With the phone on its side the bar is
 * narrow and has play or pause alone. What the helper would not do for a tap on one of those is
 * said in the bar, in the helper's words. A tap anywhere else leads to Now Playing.
 *
 * Where the bar says that Music is not open on the Mac, as it does to a listener who has just
 * tapped a song, it has the button that opens it: [MusicOpener].
 *
 * On a tablet, with Now Playing beside the library, `toNowPlaying` is null. The bar is then there
 * only while there is something to say of a choice, and a tap puts away what has ended.
 */
class PlayBar(private val activity: Activity, private val bar: View, private val toNowPlaying: (() -> Unit)?) {
    private val context = bar.context
    private val picture: ImageView = bar.findViewById(R.id.bar_picture)
    private val title: TextView = bar.findViewById(R.id.bar_title)
    private val words: TextView = bar.findViewById(R.id.bar_words)
    private val play: ImageButton = bar.findViewById(R.id.bar_play)
    private val next: ImageButton = bar.findViewById(R.id.bar_next)
    private val open: Button = bar.findViewById(R.id.bar_open)
    private val opener = MusicOpener(open, then = bar, activity.controller, asked = R.string.open_music_asked_short)

    /** False where the bar is too narrow for the mark for the next track beside the track's name. */
    private val roomForNext = context.resources.getBoolean(R.bool.bar_next)

    /** True where "Open Music" is under the words: beside it they would have room for one or two of theirs to a line. */
    private val opensUnder = !roomForNext || context.largeLetters

    /** What the bar last said of a choice. It is brought into sight when that changes, and at no other time. */
    private var saidOfChoice: String? = null

    /** True while a tap puts away what the bar says of a choice. */
    private var isPutAway = false

    /** True from when play and the next track come into the bar by themselves until they are in their places. */
    private var marksCome = false

    /** What the picture's place was last given: a picture, the mark for there being none, or nothing. */
    private var pictureGiven: Any? = Unit

    init {
        bar.setOnClickListener {
            // What was said of a choice that has ended has been read by now. Beside Now Playing the bar goes with it, and a line of the list has its place.
            activity.controller.secondTap.did()
            isPutAway = true
            activity.controller.putAway()
            isPutAway = false
            toNowPlaying?.invoke()
        }
        picture.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, CORNER * view.resources.displayMetrics.density)
            }
        }
        picture.clipToOutline = true
        // Where a tap leads is said after what the bar names, and not before it.
        if (toNowPlaying != null) bar.accessibilityDelegate = Taps(R.string.bar_tap)
        play.setOnClickListener {
            // Play or pause is said outright, by what the bar shows, as on Now Playing.
            val isPlaying = activity.controller.state?.music?.player == Player.Playing
            activity.controller.transport(if (isPlaying) TransportAction.Pause else TransportAction.Play)
        }
        next.setOnClickListener { activity.controller.transport(TransportAction.Next) }
        // A finger that is there as soon as they are was on its way to the words before them.
        bar.addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ ->
            if (marksCome) listOf(play, next).forEach(activity.controller.secondTap::changed)
            marksCome = false
        }
        if (opensUnder) {
            (open.parent as ViewGroup).removeView(open)
            val under = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            under.topMargin = (UNDER_THE_WORDS * context.resources.displayMetrics.density).roundToInt()
            bar.findViewById<LinearLayout>(R.id.bar_column).addView(open, under)
        }
    }

    /** Shows what there is now. It is read out where it is `news`, and what is becoming of a choice always is. */
    fun show(controller: Controller, news: Boolean) {
        val progress = controller.progress
        val beside = toNowPlaying == null
        val state = controller.state
        val track = state?.track
        // Play or pause, and the next track, while the bar names what plays and Music can be told.
        val canAct = state != null && state.music.running && state.music.allowed
        val hasMarks = progress == null && track != null && canAct
        // What was said of a choice goes by itself after a while. A line of the list has the bar's place then, or play and the next track are in it.
        if (news && !isPutAway) {
            if (beside && progress == null) controller.secondTap.changed(bar)
            marksCome = !beside && hasMarks && play.visibility != View.VISIBLE
        }
        bar.visibility = if (beside && progress == null) View.GONE else View.VISIBLE
        var said: String
        var color = R.attr.remoteTextDim
        // What the bar names, where it names a choice or a track.
        var named = ""
        when {
            progress != null -> {
                title.text = progress.title
                named = progress.title
                said = progress.words
                color = when {
                    progress.failed -> R.attr.remoteWarning
                    progress.underWay -> R.attr.remoteAccent
                    else -> R.attr.remoteTextDim
                }
            }
            track != null -> {
                title.text = track.title
                named = track.title
                said = Says.under(track)
            }
            else -> {
                // With no connection the line at the top says so, and there is nothing to add here.
                title.setText(R.string.now_playing)
                said = controller.noTrack.orEmpty()
            }
        }
        // What the helper would not do for a tap on the bar's own marks, for the moment it is said.
        val refused = controller.said.takeIf { progress == null }
        if (refused != null) {
            said = refused
            if (!controller.saidDone) color = R.attr.remoteWarning
        }
        // What plays is named on one line. What is becoming of a choice, what was refused, and why there is no track, has every line it needs.
        // The helper's longest words say last what is to be done at the Mac, and with four lines at most a phone cut that off.
        words.atMost(if (progress != null || refused != null || track == null) Int.MAX_VALUE else 1)
        words.text = said
        words.setTextColor(context.color(color))
        words.visibility = if (said.isEmpty()) View.GONE else View.VISIBLE

        // The playing track's picture, small. With no track there is none, and the words begin where it would be. Beside Now Playing it is there, and large.
        // While the bar names a choice there is none either: it would be another song's than the one that is named.
        val shown: Any? = if (track == null || beside || progress != null) null else controller.artwork ?: R.drawable.ic_no_picture
        if (shown != pictureGiven) {
            pictureGiven = shown
            when (shown) {
                is Bitmap -> picture.setImageBitmap(shown)
                is Int -> picture.setImageResource(shown)
                else -> picture.setImageDrawable(null)
            }
        }
        picture.visibility = if (shown == null) View.GONE else View.VISIBLE

        val marks = if (hasMarks) View.VISIBLE else View.GONE
        val isPlaying = state?.music?.player == Player.Playing
        play.setImageResource(if (isPlaying) R.drawable.ic_pause else R.drawable.ic_play)
        play.contentDescription = context.getString(if (isPlaying) R.string.pause else R.string.play)
        play.visibility = marks
        next.visibility = if (roomForNext) marks else View.GONE
        // Music can be opened from here also while the bar says that a song was refused for want of it. Beside Now Playing the button is there.
        val offered = !beside && controller.canOpenMusic && progress?.underWay != true
        val passed = opener.show(offered)
        // The button is as high as two lines, and a phone on its side has no room under the bar. The words say enough without "Now Playing" over them.
        title.visibility = if (offered && opensUnder && progress == null) View.GONE else View.VISIBLE

        // Android tells of the bar as one when two things in it change at once, so what the button reads from the tap is said by the bar.
        val spoken = if (offered && controller.musicOpening) {
            context.getString(R.string.open_music_asked)
        } else {
            listOf(named, said).map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ")
        }
        // Set only when it differs: it is read out each time it is set.
        if (spoken != bar.contentDescription?.toString()) {
            val isRead = (news || progress != null) && !passed
            bar.accessibilityLiveRegion = if (isRead) View.ACCESSIBILITY_LIVE_REGION_POLITE else View.ACCESSIBILITY_LIVE_REGION_NONE
            bar.contentDescription = spoken
        }

        // With the phone on its side the bar is at the foot of a side that scrolls, and its last
        // lines can be below the edge. What becomes of a tap is to be read without looking for it,
        // so the side is asked to show the whole bar and the space under it, once the bar has the
        // height of its new words.
        val ofChoice = progress?.words
        if (ofChoice != null && ofChoice != saidOfChoice) {
            bar.post {
                val under = (bar.layoutParams as? ViewGroup.MarginLayoutParams)?.bottomMargin ?: 0
                bar.requestRectangleOnScreen(Rect(0, 0, bar.width, bar.height + under))
            }
        }
        saidOfChoice = ofChoice
    }

    private companion object {
        /** In dp. */
        const val CORNER = 6

        /** How far under the words "Open Music" is, where it is under them, in dp. */
        const val UNDER_THE_WORDS = 8
    }
}
