// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.transition.TransitionManager
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Timer
import org.ratecue.remote.core.TransportAction

/**
 * Now Playing: what Music plays, the transport controls, and the format as RateCue reports it.
 *
 * Whatever is on this screen came from the helper while it was connected. When the connection is
 * lost the track, the controls and the format go, and the line at the top says what is happening.
 * The app works no format out and remembers none.
 *
 * It is the screen the app starts on, with the library to its left. It also comes over an album
 * or one of the library's lists when the bar at their foot is tapped, and its way back then leads
 * to that screen, which is as the listener left it.
 */
class NowPlayingActivity : Activity(), Controller.Watcher {
    private lateinit var link: TextView
    private lateinit var library: View
    private lateinit var said: TextView
    private lateinit var choice: TextView
    private lateinit var playing: View
    private lateinit var unpaired: View
    private lateinit var unpairedTitle: TextView
    private lateinit var unpairedText: TextView
    private lateinit var pair: Button
    private lateinit var artwork: ImageView
    private lateinit var nothing: TextView
    private lateinit var title: TextView
    private lateinit var byline: TextView
    private lateinit var position: SeekBar
    private lateinit var elapsed: TextView
    private lateinit var length: TextView
    private lateinit var back: ImageButton
    private lateinit var play: ImageButton
    private lateinit var next: ImageButton
    private lateinit var format: TextView
    private lateinit var formatDetails: View
    private lateinit var formatCertainty: TextView
    private lateinit var formatNext: TextView
    private lateinit var formatDevice: TextView
    private lateinit var notices: LinearLayout

    private var light = false

    /** True when this screen came over an album or a list, which is under it still. */
    private var over = false
    private var dragging = false
    private var ticking: Timer.Pending? = null
    private var shownNotices: List<String>? = null
    private var artworkDrawnBack = false

    /** What the picture's view was last given: a picture, the mark for there being none, or nothing. */
    private var pictureGiven: Any? = Unit

    /** The person tapped the format for the rest of what RateCue says of it, and has not put it away. */
    private var detailsAsked = false

    override fun onCreate(savedInstanceState: Bundle?) {
        dress()
        light = controller.options.light
        super.onCreate(savedInstanceState)
        setContentView(R.layout.now_playing)
        over = intent.getBooleanExtra(OVER, false)

        link = findViewById(R.id.link)
        library = findViewById(R.id.library)
        said = findViewById(R.id.said)
        choice = findViewById(R.id.choice)
        playing = findViewById(R.id.playing)
        unpaired = findViewById(R.id.unpaired)
        unpairedTitle = findViewById(R.id.unpaired_title)
        unpairedText = findViewById(R.id.unpaired_text)
        pair = findViewById(R.id.pair)
        artwork = findViewById(R.id.artwork)
        nothing = findViewById(R.id.nothing)
        title = findViewById(R.id.title)
        byline = findViewById(R.id.byline)
        position = findViewById(R.id.position)
        elapsed = findViewById(R.id.elapsed)
        length = findViewById(R.id.length)
        back = findViewById(R.id.back)
        play = findViewById(R.id.play)
        next = findViewById(R.id.next)
        format = findViewById(R.id.format)
        formatDetails = findViewById(R.id.format_details)
        formatCertainty = findViewById(R.id.format_certainty)
        formatNext = findViewById(R.id.format_next)
        formatDevice = findViewById(R.id.format_device)
        notices = findViewById(R.id.notices)

        findViewById<View>(R.id.settings).setOnClickListener { startActivity(Intent(this, SettingsActivity::class.java)) }
        // The library is to the left of Now Playing: the way to it is a way back.
        library.setOnClickListener {
            if (over) {
                finish()
            } else {
                startActivity(Intent(this, LibraryActivity::class.java))
                slide(toTheRight = false)
            }
        }
        // What is said of a choice that has ended is put away with a tap.
        choice.setOnClickListener { controller.putAway() }
        pair.setOnClickListener { startActivity(Intent(this, PairActivity::class.java)) }
        detailsAsked = savedInstanceState?.getBoolean(DETAILS) == true
        // A tap on the format shows the rest of what RateCue says of it, and another puts it away.
        val showOrHide = View.OnClickListener {
            detailsAsked = !detailsAsked
            (playing as? ViewGroup)?.let(TransitionManager::beginDelayedTransition)
            format(controller.state)
        }
        format.setOnClickListener(showOrHide)
        formatDetails.setOnClickListener(showOrHide)
        back.setOnClickListener { controller.transport(TransportAction.Back) }
        next.setOnClickListener { controller.transport(TransportAction.Next) }
        play.setOnClickListener {
            // Play or pause is said outright, by what the screen shows. A toggle sent twice, or
            // sent on an old state, would undo itself.
            val isPlaying = controller.state?.music?.player == Player.Playing
            controller.transport(if (isPlaying) TransportAction.Pause else TransportAction.Play)
        }
        position.max = POSITION_STEPS
        position.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, progress: Int, fromUser: Boolean) {
                if (!fromUser) return
                val duration = controller.state?.track?.duration ?: return
                times(duration * progress / POSITION_STEPS, duration)
            }

            override fun onStartTrackingTouch(bar: SeekBar) {
                dragging = true
            }

            override fun onStopTrackingTouch(bar: SeekBar) {
                dragging = false
                val duration = controller.state?.track?.duration ?: return
                controller.seek(duration * bar.progress / POSITION_STEPS)
            }
        })
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(DETAILS, detailsAsked)
    }

    override fun onStart() {
        super.onStart()
        dress()
        controller.watch(this)
        controller.shown()
        if (light != controller.options.light) {
            // The look was changed in Settings: the screen is made again in the new one.
            recreate()
            return
        }
        changed()
    }

    override fun onStop() {
        super.onStop()
        ticking?.cancel()
        ticking = null
        controller.unwatch(this)
        controller.hidden()
    }

    /** What Now Playing came over is to its left. The screen the app starts on leaves as any app does. */
    override fun finish() {
        super.finish()
        if (over) slide(toTheRight = false)
    }

    override fun changed() {
        val controller = controller
        val paired = controller.pairing
        val link = controller.link
        val state = controller.state

        said.text = controller.said
        said.visibility = if (controller.said == null) View.GONE else View.VISIBLE

        // What was chosen in the library, and what the helper says is becoming of it.
        val progress = controller.progress
        val chosen = progress?.let { getString(R.string.choice_line, it.title, it.words) }
        if (chosen != choice.text?.toString()) choice.text = chosen
        choice.setTextColor(
            color(
                when {
                    progress == null || !progress.failed && !progress.underWay -> R.attr.remoteTextDim
                    progress.failed -> R.attr.remoteWarning
                    else -> R.attr.remoteText
                },
            ),
        )
        choice.visibility = if (progress == null) View.GONE else View.VISIBLE
        // With no helper there is nothing to choose from.
        library.visibility = if (paired == null || link == Link.Removed) View.INVISIBLE else View.VISIBLE

        // Not paired, or no longer: say which, and offer the one thing to do.
        if (paired == null || link == Link.Removed) {
            playing.visibility = View.GONE
            unpaired.visibility = View.VISIBLE
            when {
                link == Link.Removed -> {
                    this.link.text = ""
                    unpairedTitle.setText(R.string.removed_title)
                    unpairedText.text = Says.link(link, paired?.helper)
                    pair.setText(R.string.pair_again)
                }
                controller.pairingUnreadable -> {
                    this.link.text = ""
                    unpairedTitle.setText(R.string.unreadable_title)
                    unpairedText.setText(R.string.unreadable_text)
                    pair.setText(R.string.pair_again)
                }
                else -> {
                    this.link.text = ""
                    unpairedTitle.setText(R.string.not_paired_title)
                    unpairedText.setText(R.string.not_paired_text)
                    pair.setText(R.string.pair)
                }
            }
            tick()
            return
        }
        unpaired.visibility = View.GONE
        playing.visibility = View.VISIBLE
        this.link.text = Says.link(link, paired.helper)
        this.link.setTextColor(color(if (link is Link.Connected) R.attr.remoteTextDim else R.attr.remoteWarning))

        track(state)
        format(state)
        notices(state)
        tick()
    }

    private fun track(state: RemoteState?) {
        val track = state?.track
        val canAct = state != null && state.music.running && state.music.allowed
        for (button in listOf(back, play, next)) {
            button.isEnabled = canAct
            button.alpha = if (canAct) 1f else 0.35f
        }
        val isPlaying = state?.music?.player == Player.Playing
        play.setImageResource(if (isPlaying) R.drawable.ic_pause else R.drawable.ic_play)
        play.contentDescription = getString(if (isPlaying) R.string.pause else R.string.play)

        title.text = track?.title.orEmpty()
        byline.text = track?.let { listOf(it.artist, it.album).filter(String::isNotBlank).joinToString(" — ") }.orEmpty()
        // With no track their lines are given to what says why there is none, and to the notices.
        title.visibility = if (track == null) View.GONE else View.VISIBLE
        byline.visibility = if (byline.text.isNullOrEmpty()) View.GONE else View.VISIBLE

        // With no track, the place of its picture says why there is none.
        val why = when {
            state == null -> ""
            else -> Says.noTrack(state)
        }
        nothing.text = why
        nothing.visibility = if (why == null) View.GONE else View.VISIBLE
        artwork.visibility = if (why == null) View.VISIBLE else View.INVISIBLE
        // A track the helper has no picture for has a mark that says so, and not an empty place.
        val picture: Any? = if (track == null) null else controller.artwork ?: R.drawable.ic_no_picture
        if (picture != pictureGiven) {
            pictureGiven = picture
            when (picture) {
                is Bitmap -> artwork.setImageBitmap(picture)
                is Int -> artwork.setImageResource(picture)
                else -> artwork.setImageBitmap(null)
            }
        }
        artwork.contentDescription = when (picture) {
            null -> null
            is Bitmap -> getString(R.string.artwork)
            else -> getString(R.string.artwork_none)
        }
        // The picture draws back a little while its track does not play.
        val drawnBack = track != null && !isPlaying
        if (drawnBack != artworkDrawnBack) {
            artworkDrawnBack = drawnBack
            val scale = if (drawnBack) DRAWN_BACK else 1f
            artwork.animate().scaleX(scale).scaleY(scale).setDuration(DRAW_BACK_TAKES).start()
        }

        val duration = track?.duration
        val movable = canAct && duration != null && duration > 0
        position.isEnabled = movable
        position.visibility = if (track == null) View.INVISIBLE else View.VISIBLE
        if (track == null) times(null, null)
    }

    /**
     * The format is RateCue's. Its text and its certainty are shown as they came: the format in
     * its small place, and the rest when it is tapped. When RateCue gave none, none is shown, and
     * why is said without a tap.
     */
    private fun format(state: RemoteState?) {
        if (state == null) {
            format.visibility = View.GONE
            formatDetails.visibility = View.GONE
            return
        }
        format.visibility = View.VISIBLE
        val given = state.format
        val why = Says.noFormat(state)
        if (why != null) {
            format.setText(R.string.format_none)
            format.setTextColor(color(R.attr.remoteTextDim))
            formatCertainty.text = why
            formatCertainty.visibility = View.VISIBLE
            formatNext.visibility = View.GONE
            formatDevice.visibility = View.GONE
            formatDetails.visibility = View.VISIBLE
            format.contentDescription = spoken(getString(R.string.format_spoken, getString(R.string.format_none)), why)
            return
        }
        val text = given.text
        format.text = text ?: getString(R.string.format_dash)
        format.setTextColor(
            color(
                when {
                    text == null -> R.attr.remoteTextDim
                    given.confirmed -> R.attr.remoteConfirmed
                    else -> R.attr.remoteEstimate
                },
            ),
        )
        // While Music does not play RateCue has no format, and the line says so in place of
        // RateCue's word for a format it could not find.
        val certainty = Says.idleFormat(state) ?: given.certainty
        formatCertainty.text = certainty.orEmpty()
        formatCertainty.visibility = if (certainty.isNullOrBlank()) View.GONE else View.VISIBLE

        // What Music has prepared, marked as that and not as what is playing.
        val next = state.next?.let(FormatWords::upNext)
        formatNext.text = next?.let { getString(R.string.format_next, it) }
        formatNext.visibility = if (next == null) View.GONE else View.VISIBLE
        val device = state.device?.let(FormatWords::device)
        formatDevice.text = device?.let { getString(R.string.format_device, it) }
        formatDevice.visibility = if (device == null) View.GONE else View.VISIBLE
        val more = !certainty.isNullOrBlank() || next != null || device != null
        formatDetails.visibility = if (detailsAsked && more) View.VISIBLE else View.GONE

        // Spoken as RateCue speaks it: the format, then its certainty.
        val said = if (text == null) getString(R.string.format_none) else getString(R.string.format_spoken, text)
        format.contentDescription = spoken(said, certainty, formatNext.text?.toString(), formatDevice.text?.toString())
    }

    /** The parts as sentences, one after another, for a screen reader. */
    private fun spoken(vararg parts: String?): String =
        parts.filterNotNull().map { it.trim().trimEnd('.') }.filter { it.isNotEmpty() }.joinToString(". ") + "."

    private fun notices(state: RemoteState?) {
        val wanted = state?.notices.orEmpty().mapNotNull { notice -> state?.let { Says.notice(notice, it) }?.let { notice to it } }
        val words = wanted.map { it.second }
        if (words == shownNotices) return
        shownNotices = words
        notices.removeAllViews()
        for ((notice, text) in wanted) {
            val row = LayoutInflater.from(this).inflate(R.layout.notice, notices, false)
            row.findViewById<TextView>(R.id.notice_text).text = text
            if (Says.isAboutVolume(notice)) {
                // The one volume the app sets is 100%, and it asks first: the system may then play louder.
                val action = row.findViewById<Button>(R.id.notice_action)
                action.visibility = View.VISIBLE
                action.setOnClickListener {
                    AlertDialog.Builder(this)
                        .setTitle(R.string.full_volume_title)
                        .setMessage(Says.BEFORE_FULL_VOLUME)
                        .setNegativeButton(R.string.cancel, null)
                        .setPositiveButton(R.string.set_to_full) { _, _ -> controller.fullVolume() }
                        .show()
                }
            }
            notices.addView(row)
        }
    }

    /**
     * The time gone, and the time left with a minus before it. Both are of whole seconds, so that
     * they add up to the track's length. With no position the length itself is shown.
     */
    private fun times(at: Double?, duration: Double?) {
        elapsed.text = at?.let(FormatWords::time).orEmpty()
        length.text = when {
            duration == null || duration <= 0 -> ""
            at == null -> FormatWords.time(duration)
            else -> "−" + FormatWords.time((Math.floor(duration) - Math.floor(at)).coerceAtLeast(0.0))
        }
    }

    /** Moves the position on while Music plays. The helper does not stream it: it is worked out from when it was read. */
    private fun tick() {
        ticking?.cancel()
        ticking = null
        val state = controller.state
        val track = state?.track ?: return
        val now = controller.position()
        val duration = track.duration
        if (!dragging) {
            times(now, duration)
            position.progress = if (now != null && duration != null && duration > 0) (now / duration * POSITION_STEPS).toInt().coerceIn(0, POSITION_STEPS) else 0
        }
        if (state.music.player == Player.Playing) ticking = controller.timer.after(TICK_EVERY) { tick() }
    }

    companion object {
        /** The extra that says this Now Playing came over an album or a list, and leads back to it. */
        const val OVER = "over"

        private const val DETAILS = "details"
        private const val POSITION_STEPS = 1_000
        private const val TICK_EVERY = 500L

        /** The size of the picture while its track does not play, against its size while it does. */
        private const val DRAWN_BACK = 0.86f
        private const val DRAW_BACK_TAKES = 220L
    }
}
