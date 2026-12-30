// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlin.math.roundToLong

/**
 * The made-up Mac's clock. It is this computer's until a command says otherwise. From then on it is
 * one of its own, which can be set back and can lose time, as a real Mac's can. A remote works out
 * from this clock where the track is, and what it shows after such a change can be looked at.
 */
class MadeUpClock(
    private val timeOfDay: () -> Long = System::currentTimeMillis,
    /** Milliseconds by a clock that nobody sets, so that a correction of this computer's own is not in what is looked at. */
    private val running: () -> Double = { System.nanoTime() / 1_000_000.0 },
) : () -> Long {
    private class Own(val began: Double, val at: Double, val loses: Int)

    /** Null while it is this computer's. */
    private var own: Own? = null

    override fun invoke(): Long = reads().roundToLong()

    @Synchronized
    private fun reads(): Double = own?.let { it.began + (running() - it.at) * (1 - it.loses / 1_000_000.0) } ?: timeOfDay().toDouble()

    @Synchronized
    fun setBack(seconds: Double) {
        own = Own(reads() - seconds * 1_000, running(), own?.loses ?: 0)
    }

    /** From now on so many millionths of the time go by without it. It gains them where they are fewer than none. */
    @Synchronized
    fun lose(millionths: Int) {
        own = Own(reads(), running(), millionths)
    }

    @Synchronized
    fun beThisComputers() {
        own = null
    }
}
