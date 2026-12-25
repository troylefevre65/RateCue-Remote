// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The star between the helper's answer and its state.
 *
 * The helper answers `favorite` when Music has taken the mark, and says how the mark stands in the
 * state that follows. For a track of Apple Music's catalog that is not in the library, Music
 * first adds the track. On Dec 24, 2026 the answer to such a tap came in half a second and the
 * state said the mark five seconds after the tap. A star that was open again at the answer stood
 * empty for those seconds, was tapped twice more, and Music made an edit for each tap it had not
 * finished.
 *
 * So the star stays closed from the answer until the state says the mark is as it was asked for,
 * until the track is another, or until [waits] has gone by, which is for a mark Music did not
 * make after all. Times are the ticks of the app's timer, in milliseconds.
 */
class StarWatch(private val waits: Long = WAITS) {
    private var ref: String? = null
    private var on = false
    private var since = 0L

    /** The helper answered that Music took the mark, `on` or off, for the track of this name. */
    fun taken(ref: String, on: Boolean, now: Long) {
        this.ref = ref
        this.on = on
        since = now
    }

    /**
     * A state has come, or is the one already held: the playing track's name in it, and how its
     * mark stands. True when that ends the wait: the mark is as it was asked for, the track is
     * another or none, or the helper no longer says.
     */
    fun state(ref: String?, favorite: Boolean?): Boolean {
        val awaited = this.ref ?: return false
        if (ref == awaited && favorite == !on) return false
        this.ref = null
        return true
    }

    /** True while the star is to stay closed. */
    fun waiting(now: Long): Boolean {
        if (ref == null) return false
        if (now - since < waits) return true
        ref = null
        return false
    }

    /** The helper is lost, or is another: nothing is waited for. */
    fun forget() {
        ref = null
    }

    companion object {
        /** How long the state is waited for after the answer, in milliseconds. Twice what the one seen took. */
        const val WAITS = 10_000L
    }
}
