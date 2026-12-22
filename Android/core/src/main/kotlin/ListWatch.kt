// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * A list that comes a page at a time: a list of the library, or a playlist's tracks. It says when
 * to ask for a page, and which answer still counts.
 *
 * The first page is asked for when the list is opened, and the next when the listener nears the
 * end of what has come. A library of tens of thousands of tracks is so never asked for whole.
 *
 * The helper may read the library from Music again between two pages. A page then tells of another
 * list than the one on show, by its `revision` or by how many lines it counts, and the list is
 * begun again from its top. What is on show stays until the new top has come.
 *
 * A page that did not come is not asked for again by itself: the listener asks, or the app does
 * when the helper or Music is back.
 */
class ListWatch(private val send: (Asking) -> Unit) {
    /** One page asked of the helper: the lines after `offset`, and `fresh` when Music is to be asked anew. */
    class Asking internal constructor(val offset: Int, val limit: Int, val fresh: Boolean, internal val turn: Int)

    /** What became of an answer. */
    enum class Then {
        /** Its lines are on show. */
        SHOWN,

        /** It was for a list no longer wanted, and is dropped. */
        DROPPED,

        /** It told of another list than the one on show, which is being asked for again from its top. */
        BEGUN_AGAIN,
    }

    /** The lines that have come, in order. */
    var lines: List<Entry> = emptyList()
        private set

    /** How many lines the whole list has. Null until its first page has come. */
    var total: Int? = null
        private set

    /** True while a page is on its way. */
    var asking = false
        private set

    private var turn = 0

    /** How many of the helper's lines have come, with those this build could not read. The next page begins after them. */
    private var reached = 0

    /** What says that two pages are of one list: the library's revision, and how many lines the list has. */
    private var mark: String? = null

    /** True when no further page is asked for unasked: one did not come, or the helper's pages do not fit together. */
    private var held = false

    /** How many times in a row the list was begun again because a page did not fit. */
    private var misfits = 0

    /** True when the top of the list was last asked for and did not come, and whether it was asked for fresh. */
    private var topless = false
    private var topFresh = false

    /** True when every line of the list has come. */
    val complete: Boolean get() = total?.let { reached >= it } ?: false

    /**
     * Asks for the list from its top. What is on show stays until the answer has come. With
     * `fresh` the helper reads the library from Music again.
     */
    fun begin(fresh: Boolean = false) {
        misfits = 0
        top(fresh)
    }

    private fun top(fresh: Boolean) {
        turn += 1
        held = false
        topless = false
        topFresh = fresh
        asking = true
        send(Asking(0, Wire.PAGE, fresh, turn))
    }

    /** The listener has the line at `position` in sight. When that is near the end of what has come, the next page is asked for. */
    fun near(position: Int) {
        if (held || position < lines.size - AHEAD) return
        more()
    }

    /** Asks for what did not come: the top of the list, or the page after what is on show. */
    fun again() {
        if (asking) return
        held = false
        if (total == null || topless) begin(topFresh) else more()
    }

    private fun more() {
        if (asking || total == null || complete) return
        asking = true
        send(Asking(reached, Wire.PAGE, false, turn))
    }

    /** A page has come. */
    fun answered(asking: Asking, page: ListPage): Then {
        if (asking.turn != turn) return Then.DROPPED
        this.asking = false
        val told = "${page.revision.orEmpty()}|${page.total}"
        if (asking.offset == 0) {
            lines = page.lines
            reached = page.count
            total = page.total
            mark = told
            return Then.SHOWN
        }
        if (told != mark || page.offset != asking.offset) {
            // Not a page of the list on show. Twice running, and the helper's pages do not fit together at all.
            misfits += 1
            if (misfits > MOST_MISFITS) {
                held = true
                return Then.SHOWN
            }
            top(fresh = false)
            return Then.BEGUN_AGAIN
        }
        misfits = 0
        lines = lines + page.lines
        reached += page.count
        // A helper that counts more lines than it sends is not asked for them over and over.
        if (page.count == 0) held = true
        return Then.SHOWN
    }

    /** A page did not come. True when it was one that still counted. What is on show stays. */
    fun failed(asking: Asking): Boolean {
        if (asking.turn != turn) return false
        this.asking = false
        held = true
        if (asking.offset == 0) topless = true
        return true
    }

    /** The list is no longer wanted. An answer still on its way is dropped. */
    fun forget() {
        turn += 1
        asking = false
        held = false
        topless = false
        topFresh = false
        lines = emptyList()
        total = null
        reached = 0
        mark = null
        misfits = 0
    }

    companion object {
        /** How many lines before the end of what has come the next page is asked for. */
        const val AHEAD = 30

        /** How many times in a row a list is begun again because a page did not fit, before no more is asked for unasked. */
        const val MOST_MISFITS = 2
    }
}
