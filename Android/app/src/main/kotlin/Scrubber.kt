// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.view.View
import android.widget.SeekBar
import android.widget.TextView
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.Timer
import kotlin.math.roundToInt

/**
 * The position in the track, as a bar that a finger, a key or a screen reader can move, with the
 * time gone and the time left. Now Playing has one, and so has the page with the track's words.
 *
 * It moves on by itself while Music plays. The helper does not stream the position: it is worked
 * out from when the helper read it.
 */
class Scrubber(root: View, private val controller: Controller) {
    private val position: SeekBar = root.findViewById(R.id.position)
    private val elapsed: TextView = root.findViewById(R.id.elapsed)
    private val length: TextView = root.findViewById(R.id.length)

    private var dragging = false

    /** While the position is being moved by steps: what asks for it when no further one comes. */
    private var stepping: Timer.Pending? = null

    /** What a screen reader is told of the position: the time, and only the moves the listener makes. */
    private val timed = TimeBar(words = ::positionInWords, moving = { dragging || stepping != null })

    /** The track the position was taken hold of in, by the name of its picture. */
    private var movedIn: String? = null
    private var ticking: Timer.Pending? = null

    /** The track whose position the bar shows, by the name of its picture. */
    private var shown: String? = null

    init {
        position.max = POSITION_STEPS
        position.accessibilityDelegate = timed
        // The names under the bar take a line more or less with another track, and the bar moves.
        controller.secondTap.follows(position)
        position.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, progress: Int, fromUser: Boolean) {
                if (!fromUser) return
                val duration = controller.state?.track?.duration ?: return
                times(duration * progress / POSITION_STEPS, duration)
                if (!dragging) stepped()
            }

            override fun onStartTrackingTouch(bar: SeekBar) {
                stepping?.cancel()
                stepping = null
                dragging = true
                movedIn = controller.state?.track?.artwork
            }

            override fun onStopTrackingTouch(bar: SeekBar) {
                dragging = false
                letGo()
            }
        })
    }

    /** Shows where the track is now, and goes on from there. `canAct` is false while Music cannot be told to go anywhere. */
    fun changed(canAct: Boolean) {
        val track = controller.state?.track
        val duration = track?.duration
        position.isEnabled = canAct && duration != null && duration > 0
        position.visibility = if (track == null) View.INVISIBLE else View.VISIBLE
        if (track == null) times(null, null)
        // Whoever was about to go to another place in the track that has ended means none in this one.
        if (track?.artwork != shown) controller.secondTap.changed(position)
        shown = track?.artwork
        tick()
    }

    /** The screen it is on has gone from sight. */
    fun hidden() {
        ticking?.cancel()
        ticking = null
    }

    /**
     * A key or a screen reader moved the position by a step, a twentieth of the track, with no
     * finger to let it go. It is asked for once no further step has come for a moment, so that a
     * key held down asks once.
     */
    private fun stepped() {
        if (stepping == null) movedIn = controller.state?.track?.artwork
        stepping?.cancel()
        stepping = controller.timer.after(STEPPED) {
            stepping = null
            letGo()
        }
    }

    /** Asks for the position where the bar was left, unless Music has gone on to another track since it was taken hold of. */
    private fun letGo() {
        val track = controller.state?.track
        val duration = track?.duration
        if (duration != null && track.artwork == movedIn) controller.seek(duration * position.progress / POSITION_STEPS)
        tick()
    }

    private fun times(at: Double?, duration: Double?) {
        elapsed.say(at?.let(FormatWords::time).orEmpty())
        length.say(FormatWords.timeLeft(at, duration))
    }

    /**
     * Where the track is, as a screen reader says it, at the moment it asks. While the listener
     * moves the position it is the time it was moved to, and no more: a step may follow at once,
     * and is said only after what was said of the one before.
     */
    private fun positionInWords(): String {
        val duration = controller.state?.track?.duration
        if (duration != null && (dragging || stepping != null)) return FormatWords.timeSaid(duration * position.progress / POSITION_STEPS)
        return Says.position(controller.position(), duration)
    }

    /** Moves the position on while Music plays. */
    private fun tick() {
        ticking?.cancel()
        ticking = null
        val state = controller.state
        val track = state?.track ?: return
        val now = controller.position()
        val duration = track.duration
        if (!dragging && stepping == null) {
            times(now, duration)
            timed.byItself = true
            position.progress = if (now != null && duration != null && duration > 0) (now / duration * POSITION_STEPS).roundToInt().coerceIn(0, POSITION_STEPS) else 0
            timed.byItself = false
        }
        if (state.music.player == Player.Playing) ticking = controller.timer.after(TICK_EVERY) { tick() }
    }

    private companion object {
        const val POSITION_STEPS = 1_000
        const val TICK_EVERY = 500L

        /** How long after the last step of a key or a screen reader the position is asked for, in milliseconds. */
        const val STEPPED = 500L
    }
}
