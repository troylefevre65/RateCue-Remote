// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import android.graphics.Bitmap
import android.os.Bundle
import android.transition.TransitionManager
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.TextView
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.LyricsPlace
import org.ratecue.remote.core.LyricsSheet
import org.ratecue.remote.core.LyricsWatch
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.PresentationWatch
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Timer
import kotlin.math.ceil

/**
 * The words of the track that plays, over the whole of a tablet's window, and beside them what Now
 * Playing has: the picture, the names, the format, the position and the transport. The owner asked
 * for a first trial of it on Dec 28, 2026.
 *
 * The words come from the helper, which has them from LRCLIB, a service on the web. The app asks
 * nobody but the helper. That service is told what plays, so the listener is asked once on each
 * device, here, where it first matters. A no leads back to Now Playing, and nothing was sent.
 * Settings has a switch that takes the answer back, or gives it. [LyricsWatch] has when the words
 * are asked for, and what is said where there are none. The app for the Apple TV has such a page
 * too, with the same rules and the same sentences.
 *
 * Words with times go by with the music, and a tap on a row goes to it in the track. The listener
 * can move them, and [LyricsPlace] has when they go back to the music. They stand still while a
 * screen reader is at one of the rows: with that row gone from sight it would go to another and
 * read it out over the song.
 *
 * The screen stays on while this page is open and Music plays, whether Presentation Mode is on or
 * not, and what plays is not shown alone over it: whoever reads along touches nothing. So all of
 * the page moves about by a little, as what plays does when it is shown alone.
 */
class LyricsPane(activity: Activity, root: View, private val moves: Moves, saved: Bundle?) : Pane(activity, root) {
    private val link: TextView = findViewById(R.id.link)
    private val artwork: ArtworkView = findViewById(R.id.artwork)
    private val title: TextView = findViewById(R.id.title)
    private val byline: TextView = findViewById(R.id.byline)
    private val format: FormatLine = findViewById(R.id.format)
    private val formatDetails: View = findViewById(R.id.format_details)
    private val formatPlace = FormatPlace(root)
    private val sight = Sight(formatDetails)
    private val notices: LinearLayout = findViewById(R.id.notices)
    private val scrubber = Scrubber(root, controller)
    private val controls = Transport(root, controller)
    private val words: LyricsView = findViewById(R.id.lyrics_words)
    private val instead: TextView = findViewById(R.id.lyrics_instead)
    private val credit: TextView = findViewById(R.id.lyrics_credit)
    private val said: TextView = findViewById(R.id.said)

    /** The words that are shown. Null while there are none. */
    private var sheet: LyricsSheet? = null

    /** The track they are of, by the name of its picture. Two tracks can have the same words. */
    private var sheetOf: String? = null

    /** Whether they go by with the music, or are where the listener has moved them. */
    private val place = LyricsPlace(controller.timer) { follow() }

    /** The track they were moved in, by the name of its picture. */
    private var movedIn: String? = null

    /** Until the next row is sung, or a look at the position is due. */
    private var following: Timer.Pending? = null
    private var drifting: Timer.Pending? = null

    /** From when an answer is waited for until that is said, and whether it has been. */
    private var asking: Timer.Pending? = null
    private var saysAsking = false

    /** What the picture's view was last given: a picture, the mark for there being none, or nothing. */
    private var pictureGiven: Any? = Unit

    /** The notices on show, each with whether it is a warning. */
    private var noticesGiven: List<Pair<String, Boolean>> = emptyList()

    /** The person tapped the format for the rest of what RateCue says of it, and has not put it away. */
    private var detailsAsked = saved?.getBoolean(DETAILS) == true

    /** True when the helper's state was on show before this one. Another track's names are news then. */
    private var knew = false

    @Suppress("DEPRECATION") // From Android 15 on the page is drawn under that bar, and the ground is seen there.
    private val ground = Ground(root, controller.options.light) { activity.window.statusBarColor = it }

    override val name: Int get() = R.string.lyrics

    init {
        findViewById<View>(R.id.leave).setOnClickListener { moves.back() }
        val showOrHide = View.OnClickListener {
            detailsAsked = !detailsAsked
            controller.formatSeen(this, detailsAsked)
            // The page goes back before what it went to is closed. With that gone from it, it would jump.
            if (!detailsAsked && sight.back(formatDetails, slowly = true)) root.postDelayed(::details, Sight.BACK_IN) else details()
        }
        format.setOnClickListener(showOrHide)
        formatPlace.callOut.setOnClickListener(showOrHide)
        formatDetails.setOnClickListener(showOrHide)
        (artwork.parent as View).addOnLayoutChangeListener { _, left, top, right, bottom, _, _, _, _ ->
            if (title.visibility == View.VISIBLE) controller.pictureHasRoom(minOf(right - left, bottom - top))
        }
        words.goOnAt(saved?.getIntArray(SPOT))
        words.onHeld = { place.held(it, sheet?.isTimed == true) }
        words.onMoved = { place.moved(sheet?.isTimed == true) }
        words.onChosen = { at ->
            // The track can have ended while the finger was down, and its words with it. The row was one of theirs.
            if (sheet != null && !controller.secondTap.isOvertaken) {
                // The words go to that row, and have another under the finger.
                controller.secondTap.did()
                controller.seek(at)
                place.back()
                follow()
            }
        }
    }

    override fun save(state: Bundle) {
        state.putBoolean(DETAILS, detailsAsked)
        words.spot?.let { state.putIntArray(SPOT, it) }
    }

    override fun shown() {
        super.shown()
        ground.again()
        controller.formatSeen(this, detailsAsked)
        drift()
        // Last, since what there is to show may be another for it, and is then shown at once.
        controller.lyricsShown(true)
    }

    override fun hidden() {
        controller.lyricsShown(false)
        controller.formatSeen(this, null)
        scrubber.hidden()
        following?.cancel()
        following = null
        drifting?.cancel()
        drifting = null
        asksNoMore()
        ground.settle()
        question.hidden()
    }

    override fun changed() {
        if (activity.isFinishing) return
        val controller = controller
        val paired = controller.pairing
        val link = controller.link
        // With no helper there is nothing here. Now Playing says which it is, and what to do.
        if (paired == null || link == Link.Removed) return moves.back()

        val state = controller.state
        val track = state?.track
        this.link.say(Says.link(link, paired.helper), news = settled)
        this.link.setTextColor(color(if (link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))
        said.say(controller.said.orEmpty())
        said.setTextColor(color(if (controller.saidDone) R.attr.remoteText else R.attr.remoteWarning))
        said.visibility = if (controller.said == null) View.GONE else View.VISIBLE

        // Another track is read out by its names. The names there are as the page comes, or once the connection is back, are not.
        val news = settled && knew
        knew = state != null
        title.say(track?.title.orEmpty(), news)
        byline.say(track?.let(Says::under).orEmpty(), news)
        title.visibility = if (track == null) View.GONE else View.VISIBLE
        byline.visibility = if (byline.text.isNullOrEmpty()) View.GONE else View.VISIBLE
        picture(track != null)
        artwork.drawnBack = track != null && state.music.player != Player.Playing

        val canAct = state != null && state.music.running && state.music.allowed
        controls.changed(canAct)
        scrubber.changed(canAct)
        formatPlace.show(state, controller.deviceShown, open = detailsAsked)
        notices(state)
        if (track?.artwork != movedIn) {
            movedIn = track?.artwork
            place.back()
        }
        words()
    }

    private fun picture(hasTrack: Boolean) {
        // A track the helper has no picture for has a mark that says so, and not an empty place.
        val picture: Any? = if (hasTrack) controller.artwork ?: R.drawable.ic_no_picture else null
        if (picture == pictureGiven) return
        pictureGiven = picture
        artwork.show(picture)
        artwork.visibility = if (picture == null) View.INVISIBLE else View.VISIBLE
        artwork.contentDescription = context.getString(if (picture is Bitmap) R.string.artwork else R.string.artwork_none)
        ground.picture(picture, atOnce = !settled)
    }

    /** Opens the rest of what RateCue says of the format, or closes it, as was asked for. */
    private fun details() {
        (formatDetails.parent as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
        formatPlace.show(controller.state, controller.deviceShown, open = detailsAsked)
        // A screen reader has all of it from the format itself.
        if (detailsAsked && !context.isReadOut) sight.bring(formatDetails)
    }

    /**
     * What is to be noted, as lines of words: that Music did not play a track, that the device does
     * not have the track's format, and what the helper notes. What there is to do about them is on
     * Now Playing.
     */
    private fun notices(state: RemoteState?) {
        val stands = state?.standstill?.let { it.text to !it.over }
        val device = controller.deviceShown?.let { seen -> seen.notice?.let { it to (seen.mark != DeviceMatch.OnPurpose) } }
        val noted = state?.notices.orEmpty().mapNotNull { notice -> state?.let { Says.notice(notice, it) } }.map { it to true }
        val wanted = listOfNotNull(stands, device) + noted
        if (wanted == noticesGiven) return
        val before = noticesGiven
        noticesGiven = wanted
        notices.removeAllViews()
        for (notice in wanted) {
            val (text, warns) = notice
            val line = LayoutInflater.from(context).inflate(R.layout.lyrics_notice, notices, false) as FormatLine
            val mark = if (warns) context.getDrawable(R.drawable.ic_warning) else null
            line.put(FormatWords.ways(text).map { marked(mark, it, gap = "\u00A0\u00A0") })
            line.contentDescription = text
            line.setTextColor(color(if (warns) R.attr.remoteWarning else R.attr.remoteText))
            notices.addView(line)
            // It comes by itself, while the listener reads something else.
            if (settled && notice !in before) notices.tell(text)
        }
    }

    // MARK: The words

    /** Shows the words, or in their place what there is to say. Where the listener is to be asked first, that is the question. */
    private fun words() {
        val shown = controller.lyrics
        val before = sheet to sheetOf
        sheet = (shown as? LyricsWatch.Shown.Words)?.sheet
        sheetOf = controller.state?.track?.artwork
        words.visibility = if (sheet == null) View.INVISIBLE else View.VISIBLE
        // A tap on a row goes to it in the track. Whoever was about to tap one of the track that has ended means none of this one.
        if (sheet to sheetOf != before) controller.secondTap.changed(words)
        credit.say(sheet?.credit.orEmpty())
        credit.visibility = if (sheet?.credit == null) View.INVISIBLE else View.VISIBLE

        if (shown == LyricsWatch.Shown.Asking) asks() else asksNoMore()
        val why = if (sheet == null) inPlace(shown) else null
        instead.say(why.orEmpty(), news = settled)
        val failed = (shown as? LyricsWatch.Shown.Said)?.failed == true
        instead.setTextColor(color(if (failed) R.attr.remoteWarning else R.attr.remoteTextDim))
        instead.visibility = if (why == null) View.GONE else View.VISIBLE

        if (shown == LyricsWatch.Shown.Leave) {
            if (question.open == null) askForLeave()
        } else if (question.open == Question.Of.Lyrics) {
            question.closeByItself()
        }
        follow()
    }

    private fun inPlace(shown: LyricsWatch.Shown): String? = when {
        // The question has it, and an answer that comes in a moment needs no words.
        shown == LyricsWatch.Shown.Leave || shown == LyricsWatch.Shown.Asking && !saysAsking -> null
        shown != LyricsWatch.Shown.Nothing -> shown.inPlace
        // The helper is told which track by the name of its picture, and for one with no such name it cannot be asked.
        controller.state?.track != null -> LyricsWatch.Shown.None.inPlace
        // Without a connection that is null, and the line at the top has what there is to say.
        else -> controller.noTrack
    }

    /** An answer is waited for. After a while that is said. */
    private fun asks() {
        if (saysAsking || asking != null) return
        asking = controller.timer.after(SAYS_ASKING_AFTER) {
            asking = null
            saysAsking = true
            words()
        }
    }

    private fun asksNoMore() {
        asking?.cancel()
        asking = null
        saysAsking = false
    }

    /** Asks the listener whether the Mac may tell the service on the web what plays. The answer that is ready is no, and leads back. */
    private fun askForLeave() {
        val dialog = AlertDialog.Builder(activity)
            .setTitle(LyricsWatch.LEAVE_TITLE)
            .setMessage(LyricsWatch.OF_LRCLIB)
            .setNegativeButton(LyricsWatch.LEAVE_NO) { _, _ -> moves.back() }
            .setPositiveButton(LyricsWatch.LEAVE_YES) { _, _ -> controller.lyricsFromLRCLIB = true }
            .setOnCancelListener { moves.back() }
            .create()
        question.ask(Question.Of.Lyrics, dialog, carefully = true)
    }

    /** Has the words go by with the music, and looks again when the next row is sung. */
    private fun follow() {
        following?.cancel()
        following = null
        val sheet = sheet ?: return
        val at = controller.positionForWords()
        words.show(sheet, at?.let(sheet::rowAt), goes = !place.isMoved && !place.isHeld && !words.isRead, moved = place.isMoved)
        if (at == null || !sheet.isTimed || controller.state?.music?.player != Player.Playing) return
        val next = sheet.nextAfter(at)?.let { ceil(it * 1_000).toLong() } ?: LOOKS_EVERY
        following = controller.timer.after(next.coerceIn(1, LOOKS_EVERY)) { follow() }
    }

    /** Moves the page about on its ground, half as far as what plays alone goes: here there is something to tap. */
    private fun drift() {
        val (across, down) = PresentationWatch.drift(controller.timer.tick(), root.width / 2, root.height / 2)
        val page = root as ViewGroup
        for (at in 0 until page.childCount) {
            page.getChildAt(at).translationX = across.toFloat()
            page.getChildAt(at).translationY = down.toFloat()
        }
        drifting = controller.timer.after(DRIFTS_EVERY) { drift() }
    }

    private companion object {
        const val DETAILS = "details"
        const val SPOT = "spot"

        /** How long an answer is waited for before that is said, in milliseconds. Most are there in less. */
        const val SAYS_ASKING_AFTER = 2_000L

        /** How often the position is looked at, in milliseconds, where no row is sung before that. */
        const val LOOKS_EVERY = 500L

        /** How often the page goes on by what it has moved, in milliseconds. */
        const val DRIFTS_EVERY = 1_000L
    }
}
