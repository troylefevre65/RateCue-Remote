// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Whether the device has the playing track's format, and when it is said in plain view that it
 * does not.
 *
 * Both the answer and the words are RateCue's, and they stand behind the tap on the format. Where
 * the device differs and RateCue does not mean it to, they are said without a tap as well, once
 * that has been so for [WAITS] without a break. At a change of track the device may be at the
 * other track's format for a moment, before the change or after it.
 *
 * It is not said without a tap while Music does not play, nor where RateCue is not set to switch
 * the device: whoever has that off has chosen the device's format.
 *
 * The helper sends a state when something is another than it was, so none comes because the time
 * is up. `changed` is called then.
 */
class DeviceWatch(private val timer: Timer, private val changed: () -> Unit) {
    private var shown: RemoteState? = null
    private var waiting: Timer.Pending? = null

    /** True once the device has differed for [WAITS], and until it does not. */
    private var isDue = false

    /** What is said in plain view, in RateCue's words. Null while there is nothing to say. */
    val notice: String? get() = if (isDue) notice(shown, WAITS) else null

    /** A state is on show. With null there is no connection, and so none. */
    fun state(state: RemoteState?) {
        shown = state
        if (!isAmiss(state)) {
            waiting?.cancel()
            waiting = null
            isDue = false
        } else if (!isDue && waiting == null) {
            waiting = timer.after(WAITS) {
                waiting = null
                isDue = true
                changed()
            }
        }
    }

    /** What stands of the device behind the tap: its format on a line of its own, RateCue's words, or both. */
    data class Said(val format: String?, val match: String?)

    companion object {
        /** How long the device has to differ before it is said without a tap, in milliseconds. */
        const val WAITS = 5_000L

        private fun isAmiss(state: RemoteState?): Boolean {
            val device = state?.device ?: return false
            return device.match == DeviceMatch.Differs && device.matchText != null && device.switching && state.music.player == Player.Playing
        }

        /** What is said in plain view of a device that has differed for `since` milliseconds. Null where nothing is. */
        fun notice(state: RemoteState?, since: Long): String? = if (isAmiss(state) && since >= WAITS) state?.device?.matchText else null

        /**
         * What is said of the device behind the tap on the format. RateCue's words for a
         * difference have the device's format in them, and stand alone then. While they are
         * `noticed`, which is said in plain view, they are not said here a second time.
         */
        fun behindTheTap(state: RemoteState, noticed: Boolean): Said? {
            val device = state.device ?: return null
            val format = FormatWords.device(device)
            val match = device.matchText?.takeUnless { noticed } ?: return Said(format, null)
            return Said(format.takeUnless { it in match }, match)
        }
    }
}
