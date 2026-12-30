// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.hypot

/**
 * Tells the second of two taps from a tap of its own, where the first has put something else under
 * the finger.
 *
 * Whoever taps twice, by habit or since nothing seemed to happen, means what was there at first.
 * By the second tap a page has come, with something else at that place. Where the library has the
 * bar that leads to Now Playing, Now Playing has Play. Where Now Playing has the way to the lyrics,
 * their page has the track's position. Where a list has an album, the album has its songs, and under
 * "Play next" in the window that asks there is a song of the list. So a second tap paused the music,
 * moved it or played another song, and nobody had asked for that.
 *
 * Only a tap at the same place is a second half, and only for a moment. One anywhere else is meant
 * for what has come, however soon it is. And where a tap leaves everything in its place, as one on
 * the mark for the next track does, two of them are two.
 *
 * A mark can also turn into its own opposite, once Music has done what it is for. Play is Pause
 * then, so two taps on it started the music and paused it again, and two on Pause let it play on.
 *
 * What is under the finger can change by itself as well, while a tap is on its way. Words that say
 * what became of a choice go after a while, and Play is there again. A star is another track's once
 * that has come. And where two people reach for Pause as the phone rings, each with a remote, the
 * first pauses the music, and the second finds Play. Such a tap was meant for what was there before.
 *
 * And the first of the two may not have been in the app at all: on its icon, on a key of the
 * keyboard that lay over it, or beside Android's panel with the notifications. Where that was is not
 * known, so for a moment no tap counts at any place, or at any that the keyboard may have had.
 *
 * `near` is how far from the first its second half can land, in the pixels the taps are told in.
 * The times are in milliseconds, by the clock the taps are told with.
 */
class SecondTap(private val near: Float) {
    private class Tap(val x: Float, val y: Float, val at: Long)

    /**
     * Until when a tap is held back. One right after a tap that was held back belongs to it, and is
     * held back too, but for half a second longer at the most: what has come can be Pause, and whoever
     * hits that again and again, since the music is too loud, is to get through.
     */
    private class Hold(end: Long, val most: Long = end + SEEN) {
        var until = end
            private set

        fun kept(at: Long) {
            // It was this one that held it back only where it has not ended long ago.
            if (at < until + AGAIN) until = maxOf(until, minOf(at + AGAIN, most))
        }
    }

    /** A mark that turns into its own opposite: Play or Pause, the star of a favorite, and shuffle. */
    enum class Mark { Player, Star, Shuffle }

    private var last: Tap? = null

    /** Until when another at its place is its second half. Null while the last tap has put nothing else there. */
    private var until: Hold? = null

    /** True where one more right after a second half belongs to it as well. */
    private var joins = true

    /** True while the page that the last tap opened is on its way. */
    private var coming = false

    /** The mark that was tapped last, and the tap, until it has turned. */
    private var turning: Pair<Mark, Tap>? = null

    /** When the app began to come in front, until it is there. */
    private var arrived: Long? = null

    /** Which page something of Android's came to lie over, or one of the app's own questions, and when, until it is gone. */
    private var covered: Pair<Int, Long>? = null

    /** The page that has the keys, as far as it is told. */
    private var front = 0

    /** A part of the screen in which something has changed by itself, and until when a tap there is not meant for what has come. */
    private class Place(val left: Float, val top: Float, val right: Float, val bottom: Float, val hold: Hold) {
        fun has(x: Float, y: Float) = x in left..right && y in top..bottom
    }

    private var changed: List<Place> = emptyList()

    /** When a mark has turned with nobody here having tapped it, and whether it pauses since. */
    private class Turn(val at: Long, val toPause: Boolean)

    private val byItself = HashMap<Mark, Turn>()

    /** Until when a tap is a second half at any place from [unseenFrom] down, since what was tapped was not in the app. */
    private var unseen: Hold? = null
    private var unseenFrom = 0f

    /** A finger came down here, or was lifted here. */
    fun tapped(x: Float, y: Float, at: Long) {
        last = Tap(x, y, at)
        until = null
        joins = true
        coming = false
        unseen = null
    }

    /** What was tapped opens another page, which takes a moment to be there. [came] tells when it is. */
    fun opens() {
        val last = last ?: return
        until = Hold(last.at + COMES_WITHIN)
        coming = true
    }

    /**
     * The app is coming in front of another, or back as the device wakes. What was tapped for that
     * was not in the app. [came] tells when it is there.
     */
    fun arrives(at: Long) {
        outside(at + COMES_WITHIN)
        arrived = at
        covered = null
    }

    /**
     * This page of the app's has the keys no longer. Something lies over it: Android's panel with the
     * notifications, or a question of the app's own. [came] tells when it is gone. Or another page of
     * the app's has them, and then it is for that one that [came] is told.
     */
    fun covered(at: Long, page: Int = 0) {
        // Android can say so after it has given them to the other.
        if (page == front) covered = page to at
    }

    /**
     * The keyboard goes, since one of its keys was tapped that says so. It had the app's window from
     * this place down, at the most.
     */
    fun uncovered(from: Float, at: Long) = outside(at + SETTLES, from)

    /**
     * This page is there and can be tapped. That says something only where the last tap opened one, where
     * the app itself has just come, or where something lay over it that was not tapped away in the app.
     */
    fun came(at: Long, page: Int = 0) {
        val arrived = arrived
        // Where another page had the keys before, it was this one that came over that, and nothing of Android's.
        val covered = covered?.takeIf { it.first == page }?.second
        this.arrived = null
        this.covered = null
        if (page != 0) front = page
        when {
            arrived != null -> if (at - arrived <= COMES_WITHIN) unseen = Hold(maxOf(arrived + SETTLES, at + SEEN))
            coming -> {
                coming = false
                did(at)
            }
            // Whoever swipes the panel away knows what is beneath, and can be at it soon. So this is no longer than two taps take.
            covered != null && (last?.at ?: 0L) < covered -> outside(at + AGAIN)
        }
    }

    /**
     * What was tapped has done what it is for: something else is at its place now, or a song was asked
     * for. Where it has opened a page that is still on its way, this says nothing of when that is there.
     */
    fun did(at: Long) {
        val last = last ?: return
        if (coming) return
        joins = true
        // What comes about so long after a tap has not come of it.
        if (at - last.at <= COMES_WITHIN) until = Hold(maxOf(last.at + SETTLES, at + SEEN))
    }

    /**
     * What was tapped is this mark, which turns into its opposite once Music has done what it is for.
     * [turned] tells when it has.
     *
     * False where the tap is to do nothing, since the mark has turned under the finger. A button hears
     * of its tap a moment after the lifting, and does what the mark says by then. Or somebody else has
     * just done the same, and what the finger was to do is so already.
     */
    fun turns(mark: Mark, at: Long): Boolean {
        val turn = byItself[mark]?.takeIf { at - it.at < SEEN }
        when {
            isOvertaken(at) -> kept(at)
            // Whoever taps Pause again means it, since the music that has just begun may be too loud. Any other mark
            // is held a moment longer: another tap right after this one would undo what somebody else has done.
            turn != null -> if (turn.toPause) byItself.remove(mark) else last?.let { until = Hold(it.at + SETTLES, FOR_AS_LONG_AS_THEY_COME) }
            else -> {
                turning = last?.let { mark to it }
                return true
            }
        }
        return false
    }

    /**
     * This mark has turned into its opposite, however long that took. A second tap would take back
     * what the first has done.
     *
     * Where the mark is `toPause` now, one that was held back does not hold back the one after it.
     * Whoever taps it again and again, since the music is too loud, is to get through.
     *
     * Or it has turned by itself: somebody else has tapped theirs, or Music has gone on or stopped.
     */
    fun turned(mark: Mark, at: Long, toPause: Boolean = false) {
        val tap = turning?.takeIf { it.first == mark }?.second
        if (tap != null) turning = null
        val before = byItself.remove(mark)
        val last = last
        // Something else was tapped after it, and that was meant. One at the same place is the second half, and may be on its way still.
        if (tap != null && last != null && (last === tap || hypot(last.x - tap.x, last.y - tap.y) <= near)) {
            // Whoever has paused the music by the third of five taps on Pause does not start it by the last.
            until = Hold(maxOf(tap.at + SETTLES, at + SEEN), FOR_AS_LONG_AS_THEY_COME)
            joins = !toPause
        } else if (before == null || at - before.at >= SEEN) {
            byItself[mark] = Turn(at, toPause)
        }
        // One that turns back so soon was seen by nobody as anything else: Music can stand still for a moment between two tracks.
    }

    /**
     * What was at this place has gone by itself, or is another track's now, and nobody has tapped it
     * away. A finger that is there before what has come was seen was on its way to what was there.
     */
    fun changed(left: Float, top: Float, right: Float, bottom: Float, at: Long) {
        changed = changed.filter { at < it.hold.most } + Place(left, top, right, bottom, Hold(at + SEEN))
    }

    /**
     * Something that takes a tap has come to another height by itself, as what stands under the picture
     * does where the next track's name takes a line more. Where it was before too, a finger is meant for
     * it. Where it was not, the finger was on its way to what was there.
     */
    fun moved(left: Float, right: Float, from: ClosedFloatingPointRange<Float>, to: ClosedFloatingPointRange<Float>, at: Long) {
        if (to.start < from.start) changed(left, to.start, right, minOf(from.start, to.endInclusive), at)
        if (to.endInclusive > from.endInclusive) changed(left, maxOf(from.endInclusive, to.start), right, to.endInclusive, at)
    }

    /** True where a finger that comes down here now is at the second half of the last tap, or was on its way to what has changed by itself. */
    fun isSecond(x: Float, y: Float, at: Long): Boolean {
        if (at < (unseen?.until ?: at) && y >= unseenFrom) return true
        if (changed.any { at < it.hold.until && it.has(x, y) }) return true
        val last = last ?: return false
        return at < (until?.until ?: return false) && hypot(x - last.x, y - last.y) <= near
    }

    /**
     * True where the last tap has become a second half since its finger was lifted: what it tapped has
     * turned meanwhile, by the tap before it. A button hears of its tap a moment after the lifting, and
     * is to ask this before it does what it says by then.
     */
    fun isOvertaken(at: Long): Boolean = last?.let { isSecond(it.x, it.y, at) } == true

    /** How far down the screen a finger was last, where that was since then. Null where it was not: a key has chosen something, or a screen reader. */
    fun height(since: Long): Float? = last?.takeIf { it.at >= since }?.y

    /** Such a one was lifted, and has done nothing. One more right after it belongs to it as well, whichever of these held it back. */
    fun kept(at: Long) {
        unseen?.kept(at)
        for (place in changed) place.hold.kept(at)
        if (joins) until?.kept(at)
    }

    /** What was tapped was not in the app. Until then no tap counts from this place down. */
    private fun outside(until: Long, from: Float = Float.NEGATIVE_INFINITY) {
        last = null
        this.until = null
        coming = false
        unseen = Hold(until)
        unseenFrom = from
    }

    companion object {
        /** How far apart the two can be, in dp. Android takes that much for the width of what a finger hits. */
        const val NEAR = 48

        /**
         * How long after a tap another is its second half. Android takes two within 300 ms for a
         * double tap. Whoever taps again since nothing seemed to happen takes longer than that.
         */
        const val SETTLES = 700L

        /** How long something is there before a tap can be meant for it. Nobody has seen it and has a finger there sooner. */
        const val SEEN = 500L

        /** How long a page is waited for that a tap has opened. */
        const val COMES_WITHIN = 2_000L

        /** How soon after a second half one more is taken for a part of it, as Android has it for two taps. */
        const val AGAIN = 300L

        private const val FOR_AS_LONG_AS_THEY_COME = Long.MAX_VALUE
    }
}
