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
 * - no name twice on one connection once the helper has said that it has no picture for it;
 * - one the helper cannot look for just now again after the wait it gives, and the rest meanwhile.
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

        /**
         * The helper would have to look for it, and has made too many searches a moment ago. It is
         * asked again by itself after the wait, if a line with this cover is on show then.
         */
        LATER,

        /** No answer, or no connection. It is asked again when it is wanted again. */
        LOST,
    }

    private val waiting = ArrayDeque<Of>()
    private val flying = HashSet<Of>()
    private val none = HashSet<Of>()

    /** The covers being asked for whose lines have gone out of sight meanwhile. */
    private val left = HashSet<Of>()

    /** The covers the helper put off, each with the time from which it is asked for again. */
    private val putOff = HashMap<Of, Long>()
    private val sent = ArrayDeque<Long>()
    private var later: Timer.Pending? = null
    private var laterAt = 0L
    private var turn = 0

    /**
     * A line with this cover is on show and has no picture yet. False when the helper has said on
     * this connection that there is none, and nothing is asked.
     */
    fun want(of: Of): Boolean {
        if (of in none) return false
        if (of in flying) {
            left.remove(of)
            return true
        }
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
        if (of in flying) left.add(of)
    }

    /**
     * The helper's answer to an asking, or none. An answer to an asking of a connection before is
     * passed over. `wait` is how many seconds the helper says to wait, with [Came.LATER].
     */
    fun answered(asking: Asking, came: Came, wait: Int? = null) {
        if (asking.turn != turn) return
        val of = asking.of
        flying.remove(of)
        val gone = left.remove(of)
        if (came == Came.NONE) none.add(of)
        if (came == Came.LATER) {
            putOff[of] = timer.tick() + (wait ?: SearchWatch.USUAL_WAIT).coerceIn(1, SearchWatch.LONGEST_WAIT) * SECOND
            // It goes behind those that wait for their first asking.
            if (!gone) waiting.addLast(of)
        }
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
        left.clear()
        putOff.clear()
        next()
    }

    /** True while this cover waits to be asked for, or is being asked for. */
    fun asks(of: Of): Boolean = of in flying || of in waiting

    private fun next() {
        while (waiting.isNotEmpty() && flying.size < AT_ONCE) {
            val now = timer.tick()
            putOff.values.removeAll { it <= now }
            // What was put off does not keep the others waiting: the helper may have those already.
            val of = waiting.firstOrNull { it !in putOff } ?: return again(waiting.minOf { putOff.getValue(it) }, now)
            while (sent.isNotEmpty() && now - sent.first() >= SECOND) sent.removeFirst()
            // When the second's share is used, the rest goes when the oldest asking is a second old.
            if (sent.size >= IN_A_SECOND) return again(sent.first() + SECOND, now)
            waiting.remove(of)
            flying.add(of)
            sent.addLast(now)
            ask(Asking(of, turn))
        }
    }

    /** Has [next] run at that time, or sooner where it is to run sooner already. */
    private fun again(at: Long, now: Long) {
        if (later != null && laterAt <= at) return
        later?.cancel()
        laterAt = at
        later = timer.after(at - now) {
            later = null
            next()
        }
    }

    companion object {
        /** What the outcome of an asking comes to. `picture` is whether there was one in the answer. */
        fun came(outcome: Outcome, picture: Boolean): Came = when {
            picture -> Came.PICTURE
            outcome is Outcome.Lost -> Came.LOST
            outcome is Outcome.Refused && outcome.error.code == Errors.SEARCH_LIMITED -> Came.LATER
            else -> Came.NONE
        }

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
