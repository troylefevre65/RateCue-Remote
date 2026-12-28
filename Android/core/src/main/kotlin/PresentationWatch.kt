// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Presentation Mode, for a tablet or a phone that stands somewhere and shows what plays.
 *
 * Android puts the screen out once nobody has touched it for a while, and whoever listens touches
 * nothing. So the app keeps it on while Music plays, and for [LINGERS] after it did: choosing the
 * next record is no reason to put it out. Then the device's own setting counts again.
 *
 * Once the device has been left alone for a while, what plays is shown alone, without the library
 * and the controls. Any touch brings them back. It begins only while Music plays, never over
 * something that waits for an answer, and it stays through a pause.
 *
 * The listener turns it on. Nothing of it is so before. The app for the Apple TV has the same rule,
 * and the tests of both read the examples of it in `Protocol/rules/presentation-watch.json`.
 *
 * `mayBegin` is asked at the moment what plays would be shown alone. It is false while something
 * lies over the app's screen, which Android may have put there. `changed` is called whenever the
 * screen is to be another than before.
 */
class PresentationWatch(private val timer: Timer, private val mayBegin: () -> Boolean, private val changed: () -> Unit) {
    /** True while the screen is kept on. */
    var keepsOn = false
        private set

    /** True while what plays is shown alone. */
    var isAlone = false
        private set

    private var plays = false
    private var hasTrack = false

    /** When Music last played. Null until it has. */
    private var playedAt: Long? = null

    /** Since when the device has been left alone with something to show. */
    private var since = 0L
    private var wasReady = false
    private var pending: Timer.Pending? = null

    /** What the listener chose. */
    var isOn = false
        set(value) {
            if (value == field) return
            field = value
            touched()
        }

    /**
     * True while a page is open that is read along with the music, as the words of a track are.
     * Nobody touches anything there either, so the screen is kept on as in Presentation Mode,
     * whether that is turned on or not. Nothing else of it is so.
     */
    var follows = false
        set(value) {
            if (value == field) return
            field = value
            look()
        }

    /** True where somebody may be reading: in a list, in Settings, or where Now Playing has something open. It takes longer there. */
    var reads = false
        set(value) {
            if (value == field) return
            field = value
            look()
        }

    /** True while something on the screen waits for the listener, such as digits that are to be typed at the Mac, or a Music that stands still. */
    var isHeld = false
        set(value) {
            if (value == field) return
            field = value
            look()
        }

    /** How it stands with Music, as it is on show. With no connection there is no track. */
    fun music(plays: Boolean, hasTrack: Boolean) {
        if (plays == this.plays && hasTrack == this.hasTrack) return
        if (this.plays) playedAt = timer.tick()
        this.plays = plays
        this.hasTrack = hasTrack
        look()
    }

    /** The device was touched, or something else says that somebody is at it. */
    fun touched() {
        val before = keepsOn to isAlone
        since = timer.tick()
        isAlone = false
        look(before)
    }

    /** Works out what is so now, and when to look again with nothing that says so. */
    private fun look(before: Pair<Boolean, Boolean> = keepsOn to isAlone) {
        pending?.cancel()
        pending = null
        val now = timer.tick()
        val until = playedAt?.plus(LINGERS)
        keepsOn = (isOn || follows) && (plays || until != null && now < until)
        val stays = isOn && hasTrack && !isHeld
        if (!stays) isAlone = false
        // The wait begins once everything is there for it, and not with a touch from before.
        val ready = stays && plays
        if (ready && !wasReady) since = now
        wasReady = ready
        val wait = if (reads) WAITS_READING else WAITS
        if (ready && !isAlone && now >= since + wait) {
            if (mayBegin()) isAlone = true else since = now
        }
        val due = listOfNotNull(until?.takeIf { keepsOn && !plays }, (since + wait).takeIf { ready && !isAlone }).minOrNull()
        if (due != null) pending = timer.after(due - now) { look() }
        // Last, for whoever is told may tell something in its turn.
        if ((keepsOn to isAlone) != before) changed()
    }

    companion object {
        /** How long after Music last played the screen is kept on, in milliseconds. */
        const val LINGERS = 300_000L

        /** How long the device is left alone on Now Playing before what plays is shown alone, in milliseconds. */
        const val WAITS = 15_000L

        /** The same where somebody may be reading. */
        const val WAITS_READING = 60_000L

        /** How far what plays goes from its middle, as a part of the room it has. */
        const val DRIFTS = 0.02

        /**
         * How far from its middle what plays is shown at this time of a clock, across and down, for
         * a room this many pixels wide and high. A screen that shows the same for hours can keep a
         * faint image of it, so all of it moves about, and so slowly that nobody sees it move: it
         * is there and back across in ten minutes, and down in six and a half. It goes by whole
         * pixels, for letters between two of them would be blurred.
         */
        fun drift(at: Long, wide: Int, high: Int): Pair<Int, Int> =
            (wide * DRIFTS * sin(at / 97_000.0)).roundToInt() to (high * DRIFTS * sin(at / 61_000.0)).roundToInt()
    }
}
