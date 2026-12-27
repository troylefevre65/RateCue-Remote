// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * When a search is sent, and which answer still counts.
 *
 * The protocol asks that a search is not sent for every key pressed: one is sent when the listener
 * submits, or when typing has paused for 400 ms. The helper passes a search of the catalog on to
 * Apple's search service, which allows about twenty a minute, so a search already asked is not
 * asked again, and when the helper says to wait, the search is sent once the wait is over. The
 * library is searched meanwhile: the limit is Apple's, and holds for the catalog alone.
 *
 * An answer counts while its search is the last one sent. What comes for an earlier one is dropped.
 *
 * An answer may say that the same search has more in some seconds: the explicit songs, which Apple's
 * search leaves out and the helper did not come to look for. The search is sent once more then, by
 * itself, while its words are in the field, its list is in front, and there is a connection.
 *
 * It holds no results. It says when to ask, and whether what came is to be shown.
 */
class SearchWatch(private val timer: Timer, private val send: (Asking) -> Unit) {
    /** What is searched for, and where. */
    data class Query(val text: String, val scope: SearchScope, val kind: SearchKind)

    /** One search sent to the helper. */
    class Asking internal constructor(val query: Query, internal val turn: Int, internal val repeats: Int = 0) {
        /** True for one that the app sends once more by itself, for what the answer before it lacks. What that one brought stands meanwhile. */
        val byItself: Boolean get() = repeats > 0
    }

    /** A search whose answer lacks something: how often it was sent for that, and from when it may have it, by the timer's clock. */
    private class Lack(val query: Query, val repeats: Int, val from: Long)

    private var turn = 0

    /** The search last sent, while its answer is the one on show or on its way. */
    private var sent: Query? = null

    /** The search that waits to be sent, and what it waits on. */
    private var next: Query? = null
    private var pending: Timer.Pending? = null

    /** What the last answer lacks, and the wait until it is asked for. There is no such wait while other words are in the field, another list is in front, or there is no connection. */
    private var lack: Lack? = null
    private var asksAgain: Timer.Pending? = null

    /** True while another list is in front: from [rest] until something is wanted here again. */
    private var resting = false

    /** False while there is no connection to the helper. */
    private var reached = true

    /** When the helper's limit has passed, by the timer's clock, for the place where a search was told to wait. */
    private val notBefore = HashMap<SearchScope, Long>()

    /** True while a search waits to be sent: for the pause in typing, or for the helper's limit to pass. One that is sent once more by itself is not among them. */
    val waiting: Boolean get() = pending != null

    /**
     * The words in the field changed. False when there is too little to search for: nothing is
     * sent, and what was found before is no longer wanted.
     */
    fun typed(query: Query): Boolean = want(query, PAUSE, SHORTEST_TYPED)

    /** The listener submitted, or chose another place or kind to search. False when the field is empty. */
    fun submitted(query: Query): Boolean = want(query, 0, 1)

    private fun want(query: Query, wait: Long, shortest: Int): Boolean {
        hold()
        resting = false
        val text = words(query.text)
        if (text.length < shortest) {
            forget()
            return false
        }
        val wanted = query.copy(text = text)
        if (wanted == sent) {
            // The words that were searched for are in the field again, or the listener is back at them. What their answer lacks may be to be asked for yet.
            askAgain()
            return true
        }
        val delay = maxOf(wait, (notBefore[wanted.scope] ?: 0L) - timer.tick())
        if (delay <= 0) go(wanted) else later(wanted, delay)
        return true
    }

    private fun later(query: Query, wait: Long) {
        pending?.cancel()
        next = query
        pending = timer.after(wait) {
            pending = null
            go(query)
        }
    }

    private fun go(query: Query, repeats: Int = 0) {
        lack = null
        turn += 1
        sent = query
        send(Asking(query, turn, repeats))
    }

    /**
     * The answer lacks something that the same search may have in so many seconds. It is sent once
     * more then, unless another was asked for by then, and [REPEATS] times at most: an answer may
     * say so again and again.
     */
    fun lacks(asking: Asking, seconds: Int) {
        if (!counts(asking) || asking.repeats >= REPEATS) return
        lack = Lack(asking.query, asking.repeats + 1, timer.tick() + seconds.coerceIn(1, LONGEST_WAIT) * 1_000L)
        askAgain()
    }

    /**
     * The connection to the helper has come, or has gone. What an answer lacks is asked for while
     * there is one: without it a try, of the few there are, would reach nobody. A search that the
     * listener asks for is sent all the same, and that it came to nothing is said.
     */
    fun connected(there: Boolean) {
        reached = there
        asksAgain?.cancel()
        asksAgain = null
        askAgain()
    }

    private fun askAgain() {
        val what = lack ?: return
        // Where a search waits for its pause, other words are in the field.
        if (waiting || resting || !reached) return
        asksAgain?.cancel()
        asksAgain = timer.after(maxOf(0L, what.from - timer.tick())) {
            asksAgain = null
            go(what.query, what.repeats)
        }
    }

    /** Nothing is sent of what waits to be. What the last answer lacks is kept in mind. */
    private fun hold() {
        pending?.cancel()
        pending = null
        asksAgain?.cancel()
        asksAgain = null
    }

    /** True when the answer is to the search last sent. */
    fun counts(asking: Asking): Boolean = asking.turn == turn

    /**
     * The helper said to wait so many seconds. The same search is sent again when they have
     * passed, unless the listener has asked for another by then. That one waits as long, also when
     * it was only waiting for a pause in the typing, and does not wait when it is for another place.
     */
    fun limited(asking: Asking, seconds: Int?) {
        if (!counts(asking)) return
        val wait = (seconds ?: USUAL_WAIT).coerceIn(1, LONGEST_WAIT) * 1_000L
        notBefore[asking.query.scope] = timer.tick() + wait
        sent = null
        // While its list is not in front it waits for the listener too, who has it sent by coming back.
        if (resting) return
        val typed = next.takeIf { pending != null }
        if (typed == null || typed.scope == asking.query.scope) later(typed ?: asking.query, wait)
    }

    /** The search came to nothing for a reason that may pass. Asked for again, it is sent again. */
    fun failed(asking: Asking) {
        if (counts(asking)) sent = null
    }

    /** The listener has gone to another list. A search that waits to be sent is not, and one that was sent still counts. What an answer lacks is asked for when they are back. */
    fun rest() {
        hold()
        resting = true
    }

    /** Nothing is searched for any more. An answer still on its way is dropped. */
    fun forget() {
        hold()
        lack = null
        turn += 1
        sent = null
    }

    companion object {
        /** How long typing has to pause before a search is sent, in milliseconds. The protocol's figure. */
        const val PAUSE = 400L

        /** The fewest characters that are searched for as they are typed. One alone is searched for when submitted. */
        const val SHORTEST_TYPED = 2

        /** The longest text the helper takes. */
        const val LONGEST = 200

        /** How often the same search is sent once more by itself, at most. */
        const val REPEATS = 3

        /** Seconds to wait when the helper says to wait and not how long, and the longest wait it is believed about. */
        const val USUAL_WAIT = 5
        const val LONGEST_WAIT = 60

        /** What the helper is sent of the words in the field: without the space around them, and no longer than it takes. */
        fun words(text: String): String = text.trim().cutTo(LONGEST)
    }
}
