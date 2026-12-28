// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.app.Activity
import android.os.Build
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.PresentationWatch
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Timer
import kotlin.math.roundToInt

/**
 * What plays, alone on the screen: the picture, the names, the format with all that RateCue says of
 * it, the position, and what is to be noted. It is what Presentation Mode shows once nobody has
 * touched the device for a while, and a [PresentingActivity] has it over everything else.
 *
 * It says what Now Playing says, in larger letters, and nothing of its own. Nothing on it is to be
 * tapped, so what stands behind a tap there stands open here. All of it moves about by a little, as
 * [PresentationWatch.drift] says.
 */
class AlonePane(activity: Activity, over: ViewGroup) : Pane(activity, activity.layoutInflater.inflate(R.layout.alone, over, false)) {
    private val place: AlonePlace = findViewById(R.id.alone_place)
    private val artwork: ArtworkView = findViewById(R.id.artwork)
    private val title: TextView = findViewById(R.id.title)
    private val byline: TextView = findViewById(R.id.byline)
    private val match: FormatLine = findViewById(R.id.format_match)
    private val position: ProgressBar = findViewById(R.id.position)
    private val elapsed: TextView = findViewById(R.id.elapsed)
    private val length: TextView = findViewById(R.id.length)
    private val notices: LinearLayout = findViewById(R.id.notices)
    private val formatPlace = FormatPlace(root, standsOpen = true)
    private val ground = Ground(root, controller.options.light)

    /** What the picture's view was last given: a picture, or the mark for there being none. */
    private var pictureGiven: Any? = null

    /** The notices on show, each with whether it is a warning. */
    private var noticesGiven: List<Pair<String, Boolean>> = emptyList()
    private var ticking: Timer.Pending? = null

    init {
        // A touch is taken before it comes here. This is for whoever goes by another way.
        root.setOnClickListener { controller.presentation.touched() }
        root.accessibilityDelegate = Taps(R.string.presentation_back)
        root.isFocusable = false
        position.max = STEPS
        artwork.addOnLayoutChangeListener { _, left, top, right, bottom, _, _, _, _ -> controller.pictureStandsAlone(maxOf(right - left, bottom - top)) }
    }

    override fun shown() {
        super.shown()
        // RateCue's words on the device are in sight here, and a notice that would go by itself is not wanted after them.
        controller.formatSeen(this, true)
        tick()
    }

    override fun hidden() {
        ticking?.cancel()
        ticking = null
        controller.formatSeen(this, null)
    }

    override fun changed() {
        // With no track it is on its way out, and keeps what it has until it has gone.
        val state = controller.state ?: return
        val track = state.track ?: return
        title.say(track.title)
        byline.say(Says.under(track))
        byline.visibility = if (byline.text.isNullOrEmpty()) View.GONE else View.VISIBLE
        val picture: Any = controller.artwork ?: R.drawable.ic_no_picture
        if (picture != pictureGiven) {
            pictureGiven = picture
            artwork.show(picture)
            ground.picture(picture, atOnce = !settled)
        }
        artwork.drawnBack = state.music.player != Player.Playing
        format(state)
        notices(state)
        time()
    }

    /** There is no card for a notice of the device here. RateCue's words on it stand under the format, in the color that card would have. */
    private fun format(state: RemoteState) {
        val seen = controller.deviceShown
        formatPlace.show(state, seen?.copy(notice = null), open = true)
        match.setTextColor(color(if (seen?.mark == DeviceMatch.Differs) R.attr.remoteWarning else R.attr.remoteText))
    }

    /** What the helper notes, and for a while that Music went on after a track it did not play, which is no warning. */
    private fun notices(state: RemoteState) {
        val went = state.standstill?.takeIf { it.over }?.text
        val wanted = listOfNotNull(went).map { it to false } + state.notices.mapNotNull { Says.notice(it, state) }.map { it to true }
        if (wanted == noticesGiven) return
        noticesGiven = wanted
        notices.removeAllViews()
        for ((words, warns) in wanted) {
            val line = LayoutInflater.from(context).inflate(R.layout.alone_notice, notices, false) as FormatLine
            val mark = if (warns) context.getDrawable(R.drawable.ic_warning) else null
            line.put(FormatWords.ways(words).map { marked(mark, it, gap = "\u00A0\u00A0") })
            line.contentDescription = words
            line.setTextColor(color(if (warns) R.attr.remoteWarning else R.attr.remoteText))
            notices.addView(line)
        }
    }

    /** Moves the time on, and all of what is shown about. */
    private fun tick() {
        // A screen reader was turned on meanwhile, and whoever goes by one needs the controls.
        if (context.isReadOut) return controller.presentation.touched()
        time()
        keepClear()
        val (across, down) = PresentationWatch.drift(controller.timer.tick(), root.width, root.height)
        place.translationX = across.toFloat()
        place.translationY = down.toFloat()
        ticking = controller.timer.after(TICK_EVERY) { tick() }
    }

    private fun time() {
        val track = controller.state?.track ?: return
        val at = controller.position()
        val duration = track.duration
        elapsed.say(at?.let(FormatWords::time).orEmpty())
        length.say(FormatWords.timeLeft(at, duration))
        position.progress = if (at != null && duration != null && duration > 0) (at / duration * STEPS).roundToInt().coerceIn(0, STEPS) else 0
    }

    /** Where the screen has a camera in it, Android leaves the room beside that to the app while its own bars are away. */
    private fun keepClear() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return
        val camera = root.rootWindowInsets?.displayCutout
        fun past(inset: Int?, room: Int) = if (inset == null || inset == 0) 0 else inset + (room * PresentationWatch.DRIFTS).roundToInt()
        place.keepClear(
            past(camera?.safeInsetLeft, root.width),
            past(camera?.safeInsetTop, root.height),
            past(camera?.safeInsetRight, root.width),
            past(camera?.safeInsetBottom, root.height),
        )
    }

    private companion object {
        const val STEPS = 1_000
        const val TICK_EVERY = 500L
    }
}
