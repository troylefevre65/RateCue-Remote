// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * A list that comes a page at a time: a list of the library, or a playlist's tracks. It says when
 * to ask for a page, and which answer still counts.
 *
 * The first page is asked for when the list is opened, and the next when the listener nears the
 * end of what has come. A library of tens of thousands of tracks is so never asked for whole.
 *
 * A list of the library says with its first page where each letter begins. A letter that is not
 * among the lines that have come is gone to by asking for the page at its place: the lines on
 * show are then that page's, and no longer the list from its top. The pages before and after are
 * asked for as the listener nears either end of what has come, so the lines on show are always
 * one run of the list with nothing left out of its middle.
 *
 * The helper may read the library from Music again between two pages. A page then tells of another
 * list than the one on show, by its `revision` or by how many lines it counts, and the list is
 * begun again from its top. What is on show stays until the new top has come.
 *
 * A page that did not come is not asked for again by itself: the listener asks, or the app does
 * when the helper or Music is back.
 */
class ListWatch(private val send: (Asking) -> Unit) {
    /** Which page one asking is for: the list's top, the page after or before what has come, or the page at a letter. */
    internal enum class Way { Top, After, Before, To }

    /** One page asked of the helper: the lines after `offset`, and `fresh` when Music is to be asked anew. */
    class Asking internal constructor(val offset: Int, val limit: Int, val fresh: Boolean, internal val turn: Int, internal val way: Way)

    /** What became of an answer. */
    enum class Then {
        /** Its lines are on show. */
        SHOWN,

        /** It was for a list no longer wanted, and is dropped. */
        DROPPED,

        /** It told of another list than the one on show, which is being asked for again from its top. */
        BEGUN_AGAIN,

        /**
         * It told of another list once more, after the list was begun again as often as it is
         * unasked. It is not shown, and nothing more is asked for until the listener asks.
         */
        UNFIT,
    }

    /** One page among the lines on show: where it begins in the helper's list, and where among the lines. */
    private class Page(val offset: Int, var index: Int, val count: Int, val lines: Int)

    /** The lines that have come, in order: one run of the list. */
    var lines: List<Entry> = emptyList()
        private set

    /** How many lines the whole list has. Null until its first page has come. */
    var total: Int? = null
        private set

    /** True while a page is on its way. */
    var asking = false
        private set

    /** Where each letter begins in the whole list, as the list's first page said. Empty for a list that has none. */
    var letters: List<Letter> = emptyList()
        private set

    /**
     * Goes up by one each time the lines on show are put in the place of others: when the top of
     * the list has come, and when the page at a letter has. A screen that sees another number shows
     * the lines from their first.
     */
    var run = 0
        private set

    /**
     * How many lines were put before the first on show since the run began. A screen that sees
     * the number grow moves its place down by as many, so that the listener's line stays put.
     */
    var before = 0
        private set

    private var turn = 0

    /** How many of the helper's lines come before the first on show. More than 0 once a letter far down was gone to. */
    private var first = 0

    /** How many of the helper's lines come before the end of what is on show, with those this build could not read. The next page begins after them. */
    private var reached = 0

    private val pages = ArrayList<Page>()

    /** What says that two pages are of one list: the library's revision, and how many lines the list has. */
    private var mark: String? = null

    /** True when no further page is asked for unasked: one did not come, or the helper's pages do not fit together. */
    private var held = false

    /** How many times in a row the list was begun again because a page did not fit. */
    private var misfits = 0

    /**
     * True when what is asked for next is the top of the list, and whether it is asked for fresh:
     * it did not come, or no page fits what is on show any more.
     */
    private var topless = false
    private var topFresh = false

    /** True when the list's last line has come. */
    val complete: Boolean get() = total?.let { reached >= it } ?: false

    /** True when the list's first line is on show, as it is until a letter far down was gone to. */
    val topped: Boolean get() = first == 0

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
        send(Asking(0, Wire.PAGE, fresh, turn, Way.Top))
    }

    /** The listener has the line at `position` in sight. When that is near the end of what has come, the next page is asked for. */
    fun near(position: Int) {
        if (held || position < lines.size - AHEAD) return
        more()
    }

    /** The listener has the line at `position` in sight. When that is near the first of what has come, the page before it is asked for. */
    fun nearTop(position: Int) {
        if (held || position >= AHEAD) return
        earlier()
    }

    /** Asks for what did not come: the top of the list, or the page after what is on show. Where the pages do not fit together, it is the top. */
    fun again() {
        if (asking) return
        held = false
        if (total == null || topless) begin(topFresh) else more()
    }

    private fun more() {
        if (asking || total == null || complete) return
        asking = true
        send(Asking(reached, Wire.PAGE, false, turn, Way.After))
    }

    private fun earlier() {
        if (asking || total == null || first == 0) return
        val from = maxOf(0, first - Wire.PAGE)
        asking = true
        send(Asking(from, first - from, false, turn, Way.Before))
    }

    /**
     * Where among the lines on show the helper's line after `offset` others is. Null when it is
     * not among them.
     */
    fun indexOf(offset: Int): Int? {
        if (offset < first || offset >= reached) return null
        val page = pages.lastOrNull { it.offset <= offset } ?: return null
        if (page.lines == 0) return null
        // A page may hold lines this build could not read. The place is then the nearest it has.
        return page.index + (offset - page.offset).coerceAtMost(page.lines - 1)
    }

    /**
     * Which of [letters] the line at `position` among those on show is under, by its place among
     * them. 0 for a line before the first of them, and for a list that has none.
     */
    fun letterAt(position: Int): Int {
        val page = pages.lastOrNull { it.index <= position } ?: return 0
        val offset = page.offset + position - page.index
        return letters.indexOfLast { it.offset <= offset }.coerceAtLeast(0)
    }

    /**
     * The listener chose the letter that begins after `offset` lines. When that line is not on
     * show, the page at it is asked for, and whatever page was on its way is no longer wanted.
     * False when the list has no such line, or when the line is on show already.
     */
    fun to(offset: Int): Boolean {
        val all = total ?: return false
        if (offset < 0 || offset >= all || indexOf(offset) != null) return false
        turn += 1
        held = false
        topless = false
        asking = true
        send(Asking(offset, Wire.PAGE, false, turn, Way.To))
        return true
    }

    /** A page has come. */
    fun answered(asking: Asking, page: ListPage): Then {
        if (asking.turn != turn) return Then.DROPPED
        this.asking = false
        val told = "${page.revision.orEmpty()}|${page.total}"
        if (asking.way == Way.Top) {
            lines = page.lines
            first = 0
            reached = page.count
            total = page.total
            letters = page.letters
            mark = told
            pages.clear()
            pages.add(Page(0, 0, page.count, page.lines.size))
            run += 1
            before = 0
            return Then.SHOWN
        }
        // The page before what is on show has to reach it, or a line would be left out between the two.
        val short = asking.way == Way.Before && page.count != asking.limit
        if (told != mark || page.offset != asking.offset || short) {
            // Not a page of the list on show. Three times running, and the helper's pages do not fit together at all.
            misfits += 1
            if (misfits > MOST_MISFITS) {
                held = true
                topless = true
                topFresh = false
                return Then.UNFIT
            }
            top(fresh = false)
            return Then.BEGUN_AGAIN
        }
        misfits = 0
        when (asking.way) {
            Way.To -> {
                lines = page.lines
                first = asking.offset
                reached = asking.offset + page.count
                pages.clear()
                pages.add(Page(asking.offset, 0, page.count, page.lines.size))
                run += 1
                before = 0
            }
            Way.Before -> {
                lines = page.lines + lines
                first = asking.offset
                for (one in pages) one.index += page.lines.size
                pages.add(0, Page(asking.offset, 0, page.count, page.lines.size))
                before += page.lines.size
            }
            else -> {
                pages.add(Page(reached, lines.size, page.count, page.lines.size))
                lines = lines + page.lines
                reached += page.count
            }
        }
        // A helper that counts more lines than it sends is not asked for them over and over.
        if (page.count == 0) held = true
        return Then.SHOWN
    }

    /** A page did not come. True when it was one that still counted. What is on show stays. */
    fun failed(asking: Asking): Boolean {
        if (asking.turn != turn) return false
        this.asking = false
        held = true
        if (asking.way == Way.Top) topless = true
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
        letters = emptyList()
        total = null
        first = 0
        reached = 0
        pages.clear()
        mark = null
        misfits = 0
        run += 1
        before = 0
    }

    companion object {
        /** How many lines before the end of what has come the next page is asked for. */
        const val AHEAD = 30

        /** How many times in a row a list is begun again because a page did not fit, before no more is asked for unasked. */
        const val MOST_MISFITS = 2
    }
}
