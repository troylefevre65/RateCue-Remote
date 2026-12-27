// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Music from a tap on "Open Music" until it is there, and a Music that was closed a moment ago.
 *
 * The helper answers `openMusic` once macOS has been asked, and the state says that Music is open.
 * So the button is closed from the tap until a state has Music open, until the helper refuses or
 * gives no answer, or until the connection goes. Where no state has it by [WAITS] after the
 * answer, that is said and the button is open again. A second request does no harm: the helper
 * does nothing about a Music that is open.
 *
 * A Music that has just been opened runs before it answers. On the Hi-Fi Mac one that was opened
 * again after a week's running answered nothing for 66 seconds. That is no fault, so for a while
 * after a state had Music closed it is said to be starting, whoever opened it. The time goes on
 * without a connection: a phone that is put away after the tap has none.
 *
 * `late` is called when Music has not come in time, and `changed` when a Music that was starting
 * is so no longer without a state that says it.
 */
class OpenWatch(private val timer: Timer, private val late: () -> Unit, private val changed: () -> Unit) {
    /** True from the tap until the wait for Music has ended. */
    var opening = false
        private set
    private var waiting: Timer.Pending? = null

    /** True while the state on show has Music closed. */
    private var isClosed = false

    /** When the last state that had Music closed went from show, by the timer's clock. Null once Music has answered after it. */
    private var closedAt: Long? = null
    private var starting: Timer.Pending? = null

    /** How long ago a state last had Music closed, in milliseconds. Null when Music has answered since, and when none had. */
    val sinceClosed: Long? get() = if (isClosed) 0 else closedAt?.let { timer.tick() - it }

    /** The button was tapped, and the helper is asked. */
    fun asked() {
        stop()
        opening = true
    }

    /** The helper has answered: macOS was asked, or nothing came of it. A state that has Music open may have come before. */
    fun answered(taken: Boolean) {
        if (!opening) return
        if (!taken) return stop()
        waiting = timer.after(WAITS) {
            stop()
            late()
        }
    }

    /** A state has come. With null there is no connection, and what was asked over the last one is not heard of again. */
    fun state(state: RemoteState?) {
        starting?.cancel()
        starting = null
        // The helper sends a state when something is another than it was. So Music was closed for as
        // long as the one that had it so was on show, which may be an hour, and not only as that came.
        if (isClosed) closedAt = timer.tick()
        isClosed = state != null && !state.music.running
        if (isClosed) return
        stop()
        if (state == null) return
        val since = sinceClosed
        if (since == null || !state.says(Notices.MUSIC_NOT_ANSWERING) || !isStarting(since)) {
            closedAt = null
            return
        }
        // A Music that goes on not answering has the helper send no state by which the words would change.
        starting = timer.after(STARTS - since) {
            starting = null
            closedAt = null
            changed()
        }
    }

    /** The helper is another, or there is none. */
    fun forget() {
        stop()
        starting?.cancel()
        starting = null
        isClosed = false
        closedAt = null
    }

    private fun stop() {
        waiting?.cancel()
        waiting = null
        opening = false
    }

    companion object {
        /** How long after the helper's answer a state with Music open is waited for, in milliseconds. */
        const val WAITS = 20_000L

        /** How long a Music that was closed may go without answering and is said to be starting, in milliseconds: nearly three times the longest that was seen. */
        const val STARTS = 180_000L

        /** True for a Music that does not answer and was closed `sinceClosed` milliseconds ago. */
        fun isStarting(sinceClosed: Long?): Boolean = sinceClosed != null && sinceClosed < STARTS
    }
}
