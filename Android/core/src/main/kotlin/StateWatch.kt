// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Whether a state the helper sent is shown at once.
 *
 * One look at Music that comes to nothing makes a state with no track in it, and the look after it
 * has the track again, often a quarter of a second later. Shown as they come, all that is on the
 * screen would go and come back, and what the listener had opened for that track would be closed.
 * So the state before stays on show for a while, and the one without the track is shown when Music
 * has not answered by then.
 *
 * Every other state is shown as it comes: that Music was closed, that nothing plays, and that there
 * is no connection.
 */
class StateWatch(private val timer: Timer, private val show: (RemoteState?) -> Unit) {
    private var shown: RemoteState? = null

    /** The state that waits to be shown, and what it waits on. */
    private var held: RemoteState? = null
    private var pending: Timer.Pending? = null

    /** The helper sent a state. With null there is no connection, and so none. */
    fun came(state: RemoteState?) {
        if (!stays(shown, state, 0)) return put(state)
        held = state
        // Another such look has it wait no longer, and the newest is the one that is shown.
        if (pending == null) pending = timer.after(WAITS) { put(held) }
    }

    private fun put(state: RemoteState?) {
        pending?.cancel()
        pending = null
        held = null
        shown = state
        show(state)
    }

    companion object {
        /**
         * How long the state before stays on show, in milliseconds. The helper looks again within a
         * second at a Music that left it without an answer. One up to 0.3.11 looks again only at
         * the fifth second at a Music that answered with an error, where no command brings a look
         * before that.
         */
        const val WAITS = 6_000L

        /** True while `shown` stays on show though `came` was sent after it. `since` is how long ago the first such state was sent, in milliseconds. */
        fun stays(shown: RemoteState?, came: RemoteState?, since: Long): Boolean =
            came != null && came.says(Notices.MUSIC_NOT_ANSWERING) && shown?.track != null && since < WAITS
    }
}
