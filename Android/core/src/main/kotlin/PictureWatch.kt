// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Which picture goes with the playing track, and when the helper is asked for it.
 *
 * The helper names the picture in the state, and the name changes when the track does. That is
 * not all there is to it. Music may have no picture yet for a track it streams, and it has been
 * seen to give the helper the picture of a track played before, under the new track's name, and
 * to go on giving it. So a new track's picture is asked for again after a moment, and once more
 * after that. A picture is known by what is in it and not by its name alone. And the picture last
 * shown is not shown for another album: no picture is better than the wrong one.
 *
 * The helper's state has also been seen without its track for a quarter of a second, when Music
 * was slow to answer the helper, and with the track back after it. A track that is gone and back
 * has its picture back with it, and is not asked about from the start: on one connection a track
 * is asked about three times and no more, however often it comes and goes.
 *
 * It holds no picture. It says when to ask, and whether what came is to be shown.
 */
class PictureWatch(private val timer: Timer, private val ask: (Asking) -> Unit) {
    /** What a picture is of: the helper's name for it, and the track in words. */
    data class Of(val ref: String, val title: String, val artist: String, val album: String)

    /** One asking of the helper: for which track, and which asking of it this is, from 0. */
    class Asking internal constructor(val of: Of, val attempt: Int, internal val turn: Int)

    /** What becomes of the picture on show when the state's track is looked at. */
    enum class Then {
        /** The track is the one it was, and the picture stays as it is. */
        STAYS,

        /** The picture on show is not this track's, or there is no track. It is taken away. */
        GOES,

        /** The track whose picture was last shown is back. That picture is shown again. */
        RETURNS,
    }

    /** The track last asked about: the askings made of it, and its picture's mark once one was shown. */
    private class Known(val of: Of, var asked: Int = 0, var mark: Int? = null)

    private var current: Of? = null

    /** Counts the tracks seen, so that an answer is held against the seeing it was asked for. */
    private var turn = 0

    /** The picture shown for [current], by its mark. Null when none is shown. */
    private var shown: Int? = null
    private var known: Known? = null

    /** The last picture shown for any track: its album and its mark. */
    private var before: Pair<String, Int>? = null
    private var again: Timer.Pending? = null

    /**
     * The state has this track, or none. It says what becomes of the picture on show. A track not
     * asked about before is asked about at once.
     */
    fun track(of: Of?): Then {
        if (of == current) return Then.STAYS
        again?.cancel()
        again = null
        current = of
        turn += 1
        shown = null
        if (of == null) return Then.GOES
        val same = known?.takeIf { it.of == of } ?: Known(of).also { known = it }
        shown = same.mark
        val then = if (same.mark == null) Then.GOES else Then.RETURNS
        next(same)
        return then
    }

    /**
     * The helper answered an asking, or no answer came. `mark` tells one picture from another,
     * and is null when none came. True when the picture that came is to be shown.
     */
    fun answered(asking: Asking, mark: Int?): Boolean {
        // An answer to an asking made before the track was last seen anew is nobody's.
        if (asking.turn != turn) return false
        val same = known ?: return false
        next(same)
        if (mark == null || mark == shown) return false
        // The picture last shown, given again for another album, is Music not having caught up.
        val old = before
        if (old != null && old.second == mark && old.first != same.of.album) return false
        shown = mark
        same.mark = mark
        before = same.of.album to mark
        return true
    }

    /**
     * There is a new connection. What was asked on the last one does not count against it: the
     * track is asked about from the start, with its picture on show meanwhile.
     */
    fun anew() {
        known?.asked = 0
    }

    /** Makes the next asking of the track, if one is left: the first at once, the others after their wait. */
    private fun next(same: Known) {
        val attempt = same.asked
        if (attempt > AGAIN.size) return
        val mine = turn
        if (attempt == 0) {
            send(same, mine)
            return
        }
        again = timer.after(AGAIN[attempt - 1]) {
            again = null
            if (turn == mine) send(same, mine)
        }
    }

    private fun send(same: Known, mine: Int) {
        val attempt = same.asked
        same.asked += 1
        ask(Asking(same.of, attempt, mine))
    }

    companion object {
        /** How long after an answer the helper is asked again, for the second and the third asking. */
        val AGAIN = listOf(2_500L, 8_000L)
    }
}
