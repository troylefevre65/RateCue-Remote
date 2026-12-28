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
 * with a picture is asked about three times and no more, however often it comes and goes.
 *
 * And the helper has been seen to have no picture at all for a track that was already playing
 * when the handset connected, as it is when a phone is woken in the middle of a track. Two things
 * are done about that. A track of the album whose picture was last shown, by the same artist, has
 * that picture at once: an album has one cover, and the picture then neither goes between two of
 * its tracks nor is missing on waking in a later one. And a track left with no picture on show is
 * asked about again now and then while it stays, in case Music comes to have one.
 *
 * A picture is asked for less since Dec 25, 2026. That morning the helper's question to Music for
 * a library track's picture, a second after a handset's hello, left Music answering nobody for a
 * minute, and two taps on Play went unsent. The handset had asked for a picture it already had:
 * until then every new connection began the askings again. So a track whose picture has come
 * twice the same is settled, and a new connection asks nothing about it. And the app keeps the
 * last settled picture on the phone, so that a track still current when the app is started again
 * has its picture with nothing asked either. A track that is new to the app is asked about as
 * before.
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

        /**
         * The picture last shown is this track's: the track is back, or it is another track of
         * the same album. That picture is shown.
         */
        RETURNS,
    }

    /**
     * The track last asked about: the askings made of it, its picture's mark once one was shown,
     * and how many answers have brought that picture.
     */
    private class Known(val of: Of, var asked: Int = 0, var mark: Int? = null, var times: Int = 0) {
        /** True once the picture has come twice the same: it is the track's, and Music has caught up. */
        val settled: Boolean get() = mark != null && times >= SETTLED_AT
    }

    /** A settled picture that the app kept from before it was started: its track by name and words, and its mark. */
    private class Kept(val ref: String, val words: Int, val mark: Int)

    /** The last picture shown for any track: the album it was shown for, and its mark. */
    private class Last(val album: String, val artist: String, val mark: Int) {
        /** True for a track of that same album. An album with no name is nobody's. */
        fun isOfTheAlbumOf(of: Of): Boolean = album.isNotBlank() && album == of.album && artist == of.artist
    }

    private var current: Of? = null

    /** Counts the tracks seen, so that an answer is held against the seeing it was asked for. */
    private var turn = 0

    /** The picture shown for [current], by its mark. Null when none is shown. */
    private var shown: Int? = null
    private var known: Known? = null
    private var before: Last? = null
    private var kept: Kept? = null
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
        val same = known?.takeIf { it.of == of } ?: (restored(of) ?: Known(of)).also { known = it }
        // Its own picture, when one was shown for it. Failing that, its album's.
        shown = same.mark ?: before?.takeIf { it.isOfTheAlbumOf(of) }?.mark
        val then = if (shown == null) Then.GOES else Then.RETURNS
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
        val show = takes(same, mark)
        // The picture on show, given again, is counted: twice the same and the track is settled.
        // One shown for the album's sake becomes the track's own at its first coming.
        if (!show && mark != null && mark == shown) {
            if (same.mark == mark) same.times += 1 else same.times = 1
            same.mark = mark
        }
        next(same)
        return show
    }

    /**
     * The mark of this track's picture once it is settled, and null until then. The app keeps a
     * settled picture on the phone.
     */
    fun settled(of: Of): Int? = known?.takeIf { it.of == of && it.settled }?.mark

    /**
     * The app has a settled picture from before it was started: of the track with this name and
     * these [words], with this mark. It is that track's until any other picture is shown. Taken
     * only before any track was seen, which is when the app starts.
     */
    fun keep(ref: String, words: Int, mark: Int) {
        if (known == null && before == null) kept = Kept(ref, words, mark)
    }

    /** What was kept is another helper's, or nobody's. */
    fun forgetKept() {
        kept = null
    }

    /** The kept picture's track, as if it had been asked about and settled. Null for any other track. */
    private fun restored(of: Of): Known? {
        val old = kept?.takeIf { it.ref == of.ref && it.words == words(of) } ?: return null
        kept = null
        before = Last(of.album, of.artist, old.mark)
        return Known(of, asked = USED_UP, mark = old.mark, times = SETTLED_AT)
    }

    /** True when the picture with this mark is to be shown for the track, and it is then the one on show. */
    private fun takes(same: Known, mark: Int?): Boolean {
        if (mark == null || mark == shown) return false
        // The picture last shown, given again for another album, is Music not having caught up.
        val old = before
        if (old != null && old.mark == mark && old.album != same.of.album) return false
        shown = mark
        same.mark = mark
        same.times = 1
        before = Last(same.of.album, same.of.artist, mark)
        // The picture the app kept is no longer the one last shown.
        kept = null
        return true
    }

    /**
     * There is a new connection. What was asked on the last one does not count against it: the
     * track is asked about from the start, with its picture on show meanwhile. A settled track
     * is not asked about at all: it has its picture, and the question goes to Music.
     */
    fun anew() {
        val same = known ?: return
        same.asked = if (same.settled) USED_UP else 0
    }

    /**
     * The picture on show was asked for in a smaller size than it is drawn in from now on, and is
     * asked for once more. A track with none on show is not: its next asking is in the new size.
     */
    fun larger() {
        val same = known ?: return
        if (current == null || shown == null) return
        again?.cancel()
        again = null
        send(same, turn)
    }

    /**
     * Makes the next asking of the track, if one is left: the first at once, the next two after
     * their waits, and more after those only while no picture is on show.
     */
    private fun next(same: Known) {
        again?.cancel()
        again = null
        val attempt = same.asked
        val wait = when {
            attempt == 0 -> 0L
            attempt <= AGAIN.size -> AGAIN[attempt - 1]
            shown == null && attempt < MOST -> LATER
            else -> return
        }
        val mine = turn
        if (wait == 0L) {
            send(same, mine)
            return
        }
        again = timer.after(wait) {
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

        /** How long after an answer the helper is asked again after those, while the track has no picture on show. */
        const val LATER = 20_000L

        /** The most askings of one track on one connection: after four minutes without a picture it is left without. */
        const val MOST = 15

        /** How many answers with the same picture settle a track. */
        const val SETTLED_AT = 2

        /** The count of askings at which a track with a picture on show is asked about no more. */
        private val USED_UP = AGAIN.size + 1

        /** A track's words as one number, by which a kept picture knows its track again. The name is left out. */
        fun words(of: Of): Int = of.copy(ref = "").hashCode()
    }
}
