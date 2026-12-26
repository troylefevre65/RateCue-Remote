// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The helpers on the home network, by asking for them again and again: [Bonjour] has the question.
 *
 * A Mac hears a question or does not, and its answer comes or gets lost, since nothing on the way
 * sends either again. So a helper is there until it has left [MISSES] questions in a row without an
 * answer. One that goes says so to everybody and not to this app, and is known by its silence too.
 *
 * Nobody is asked while the app is connected: nothing is looked for then. What was seen stays as it
 * was, and is asked for again when the connection is gone.
 */
class Asking(
    private val timer: Timer,
    /** Sends the question. What is heard in answer comes to [heard]. */
    private val ask: () -> Unit,
    /** Called when [seen] is another than before. */
    private val changed: () -> Unit,
) {
    private class Kept(var sighting: Sighting) {
        /** True when it has answered since the last question. */
        var heard = true
        var misses = 0

        /** The same helper in another place, by an answer since the last question. */
        var elsewhere: Sighting? = null
    }

    private val kept = LinkedHashMap<String, Kept>()
    private var running = false
    private var resting = false

    /** The questions since the search began, or began anew. */
    private var asked = 0
    private var last: Long? = null
    private var next: Timer.Pending? = null

    /** The helpers there are, each under the name it advertises. */
    val seen: List<Sighting> get() = kept.values.map { it.sighting }

    fun start() {
        if (running) return
        running = true
        resting = false
        last = null
        again()
    }

    fun stop() {
        running = false
        next?.cancel()
        next = null
        if (kept.isEmpty()) return
        kept.clear()
        changed()
    }

    /** Asks now, and soon again, as at the start. A question that has only just gone out will do for this one. */
    fun again() {
        if (!running || resting) return
        val before = last
        if (before != null && timer.tick() - before < JUST_NOW) return
        next?.cancel()
        asked = 0
        turn()
    }

    /** The app is connected, and looks for nobody. */
    fun rest() {
        if (resting) return
        resting = true
        next?.cancel()
        next = null
        // Nobody was asked, so nobody is silent.
        for (one in kept.values) one.heard = true
    }

    /** The app is not connected any longer. */
    fun wake() {
        if (!resting) return
        resting = false
        last = null
        again()
    }

    /** What one answer says. */
    fun heard(helpers: List<Sighting>) {
        if (!running) return
        var news = false
        for (helper in helpers) {
            val known = kept[helper.name]
            if (known == null) {
                if (kept.size >= MOST) continue
                kept[helper.name] = Kept(helper)
                news = true
            } else if (known.sighting.host == helper.host && known.sighting.port == helper.port) {
                known.heard = true
                if (known.sighting != helper) {
                    known.sighting = helper
                    news = true
                }
            } else {
                // A Mac with two ways into the network answers on both. It stays in the one place while it answers there.
                known.elsewhere = helper
            }
        }
        if (news) changed()
    }

    private fun turn() {
        if (count()) changed()
        last = timer.tick()
        ask()
        next = timer.after(WAITS.getOrElse(asked) { STEADY }, ::turn)
        asked += 1
    }

    /** What the answers to the last question make of those that were seen. True when that changes any. */
    private fun count(): Boolean {
        var news = false
        val each = kept.values.iterator()
        while (each.hasNext()) {
            val one = each.next()
            val elsewhere = one.elsewhere
            one.elsewhere = null
            if (one.heard) {
                one.misses = 0
            } else if (elsewhere != null) {
                one.sighting = elsewhere
                one.misses = 0
                news = true
            } else {
                one.misses += 1
                if (one.misses >= MISSES) {
                    each.remove()
                    news = true
                }
            }
            one.heard = false
        }
        return news
    }

    companion object {
        /** The waits after the first questions, in milliseconds, and the one after each later question. */
        val WAITS = longArrayOf(1_000, 2_000)
        const val STEADY = 5_000L

        /** A question this young is not asked again, in milliseconds. */
        const val JUST_NOW = 500L

        /** Of forty questions a Mac left two unanswered, over Wi-Fi, and never two in a row. */
        const val MISSES = 3

        /** More helpers than anybody has. Whoever sends made-up answers fills no memory with them. */
        const val MOST = 32
    }
}
