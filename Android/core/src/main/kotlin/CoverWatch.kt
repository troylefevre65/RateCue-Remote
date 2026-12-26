// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Says when the helper is asked for the covers of a list's lines.
 *
 * A line of Apple Music's catalog names its cover, and `artwork` gives the cover by that name, from
 * a helper built since Dec 24, 2026. A list has many lines, and the helper closes a connection
 * that sends more than forty requests in two seconds, so the covers are asked for at a pace:
 *
 * - only for the lines on show, which is the screen's to say with [want] and [leave];
 * - the line that came on show last is asked about first, since that is where the listener is;
 * - a few at a time, and no more than a few in a second;
 * - no name twice on one connection once the helper has said that it has no picture for it.
 *
 * What comes is the screen's to keep. This holds no picture, and asks for one again only when it
 * is wanted again.
 */
class CoverWatch(private val timer: Timer, private val ask: (Asking) -> Unit) {
    /** A cover by the helper's name for it, in the size it is wanted at. */
    data class Of(val name: String, val size: Int)

    /** One asking of the helper. */
    class Asking internal constructor(val of: Of, internal val turn: Int)

    /** What became of an asking. */
    enum class Came {
        /** A picture came. */
        PICTURE,

        /** The helper has none to give for that name. It is not asked again on this connection. */
        NONE,

        /** No answer, or no connection. It is asked again when it is wanted again. */
        LOST,
    }

    private val waiting = ArrayDeque<Of>()
    private val flying = HashSet<Of>()
    private val none = HashSet<Of>()
    private val sent = ArrayDeque<Long>()
    private var later: Timer.Pending? = null
    private var turn = 0

    /**
     * A line with this cover is on show and has no picture yet. False when the helper has said on
     * this connection that there is none, and nothing is asked.
     */
    fun want(of: Of): Boolean {
        if (of in none) return false
        if (of in flying) return true
        waiting.remove(of)
        waiting.addFirst(of)
        // What was wanted longest ago and never asked for is let go: its line has long gone by.
        while (waiting.size > HELD) waiting.removeLast()
        next()
        return true
    }

    /** No line with this cover is on show any more. One not yet asked for is not asked for. */
    fun leave(of: Of) {
        waiting.remove(of)
    }

    /** The helper's answer to an asking, or none. An answer to an asking of a connection before is passed over. */
    fun answered(asking: Asking, came: Came) {
        if (asking.turn != turn) return
        flying.remove(asking.of)
        if (came == Came.NONE) none.add(asking.of)
        next()
    }

    /**
     * A new connection. What was being asked on the one before has no answer to come, and what the
     * helper refused may be had from this one: a helper that could not reach Apple's image host
     * may reach it now. What waits is asked for on this connection.
     */
    fun anew() {
        turn += 1
        flying.clear()
        none.clear()
        next()
    }

    /** True while this cover waits to be asked for, or is being asked for. */
    fun asks(of: Of): Boolean = of in flying || of in waiting

    private fun next() {
        while (waiting.isNotEmpty() && flying.size < AT_ONCE) {
            val now = timer.tick()
            while (sent.isNotEmpty() && now - sent.first() >= SECOND) sent.removeFirst()
            if (sent.size >= IN_A_SECOND) {
                // The second's share is used. The rest goes when the oldest asking is a second old.
                if (later == null) {
                    later = timer.after(SECOND - (now - sent.first())) {
                        later = null
                        next()
                    }
                }
                return
            }
            val of = waiting.removeFirst()
            flying.add(of)
            sent.addLast(now)
            ask(Asking(of, turn))
        }
    }

    companion object {
        /** How many covers are asked for at one time. The helper fetches four at a time at most. */
        const val AT_ONCE = 3

        /**
         * How many are asked for in one second, at most. Twice that in two seconds is well under
         * the forty requests at which the helper closes a connection, and leaves room for a search
         * typed meanwhile, the pages of a list, and the state.
         */
        const val IN_A_SECOND = 8

        /**
         * How many wait to be asked for, at most. It is more than any screen shows at once, a large
         * tablet's list with Up Next beside it among them: a cover let go while its line is on show
         * would not be asked for again until the line is shown anew. Until the evening of Dec 25,
         * 2026 it was 24, which is a phone's.
         */
        const val HELD = 100

        /** The size a list's line asks its cover in. The protocol has 200 pixels as enough for a line on any phone. */
        const val LINE = 200

        private const val SECOND = 1_000L
    }
}
