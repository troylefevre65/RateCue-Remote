// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The helper's clock, as the handset knows it.
 *
 * The helper stamps a state with its own clock, and a phone kept as a remote may have no internet
 * to set its clock by. So the handset never compares a stamp with its own time of day. It notes
 * how far each state's stamp was from its own running clock when the state arrived, and keeps the
 * smallest difference: that one came from the state that spent the least time on the way.
 *
 * `tick` is the handset's running clock in milliseconds, one that never jumps.
 */
class HelperClock {
    private var offset: Long? = null

    /** Notes a state made at `helperMillis` that arrived at `tick`. */
    fun saw(helperMillis: Long, tick: Long) {
        val seen = tick - helperMillis
        offset = offset?.let { minOf(it, seen) } ?: seen
    }

    /** What the helper's clock reads at `tick`. Null until a state has arrived. */
    fun millis(tick: Long): Long? = offset?.let { tick - it }

    fun forget() {
        offset = null
    }
}

/**
 * Where the current track is at `tick`, in seconds. The helper does not stream the position: the
 * handset works it out from the position the helper read, when it read it, and whether Music plays.
 */
fun RemoteState.positionAt(tick: Long, clock: HelperClock): Double? {
    val track = track ?: return null
    var position = track.position ?: return null
    if (music.player == Player.Playing) {
        val now = clock.millis(tick)
        val readAt = track.positionAtMillis
        if (now != null && readAt != null && now > readAt) position += (now - readAt) / 1_000.0
    }
    track.duration?.let { if (position > it) position = it }
    return position
}
