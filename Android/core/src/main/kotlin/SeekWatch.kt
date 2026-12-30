// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * The position in the track from the finger that let it go until the helper's state has it.
 *
 * The helper has Music go there and answers, and Music goes on reporting its old position for a
 * moment. The helper looks at it at once, 0.4 seconds after the answer and once more after a
 * second, and says the new position in the state that follows. Until then the state has the old
 * one, and a bar that showed it went back to where the track had been and then forward again.
 *
 * So the place where it was let go is shown meanwhile. That ends when the state says that the
 * track is about there. It ends at once when the helper refuses, when no answer comes, and when
 * the track is another. And it ends [WAITS] after the answer, for a Music that went somewhere
 * else. Times are the ticks of the app's timer, in milliseconds, and positions are in seconds.
 *
 * That is right for a bar, on which nobody sees a second. Words that are read along with the music
 * have [forWords], which asks more of a state.
 */
class SeekWatch {
    private class LetGo(val to: Double, val track: String?, val at: Long, val readAt: Long?) {
        /** When the helper answered that Music went there. */
        var answeredAt: Long? = null
    }

    private var last: LetGo? = null

    /** The same for [forWords], which can go by it when [shown] does no more. */
    private var lastForWords: LetGo? = null
    private var turn = 0

    /**
     * The position was let go at `to`, in the track of this name. `readAt` is when the helper had read
     * the state that was there then, by the helper's own clock. What it gives back goes with the answer.
     */
    fun letGo(to: Double, track: String?, now: Long, readAt: Long? = null): Int {
        last = LetGo(to, track, now, readAt)
        lastForWords = last
        turn += 1
        return turn
    }

    /** The helper answered the asking of this `turn`: Music went there, or it was refused or lost. */
    fun answered(turn: Int, taken: Boolean, now: Long) {
        if (turn != this.turn) return
        if (taken) {
            last?.answeredAt = now
            lastForWords?.answeredAt = now
        } else {
            last = null
            lastForWords = null
        }
    }

    /** What to show at `now` where the state has the track of this name at `position`. */
    fun shown(position: Double?, track: String?, now: Long): Double? {
        val last = last ?: return position
        if (track == last.track && holds(last.to, now - last.at, last.answeredAt?.let { now - it }, position)) return last.to
        this.last = null
        return position
    }

    /**
     * The same for words that go by with the music, to which a second matters. `readAt` is when the
     * helper read this state, and `plays` whether Music plays.
     *
     * The state that was there when the place was let go says nothing of the new one, however near
     * the two are. Words that went by it went back a line after a tap and then on again. So the
     * place counts until there is a state that was read later, and from the helper's answer on it
     * goes on with the music.
     */
    fun forWords(position: Double?, track: String?, readAt: Long?, plays: Boolean, now: Long): Double? {
        val last = lastForWords
        val since = last?.answeredAt?.let { now - it } ?: 0
        if (last == null || track != last.track || readAt != last.readAt || since >= WAITS) {
            lastForWords = null
            return shown(position, track, now)
        }
        return last.to + if (plays) since / 1_000.0 else 0.0
    }

    companion object {
        /**
         * True while the place where it was let go is shown and not the state's `position`: `since`
         * after it was let go `to` there, and `answered` after the helper's answer, which is null
         * before there is one.
         */
        fun holds(to: Double, since: Long, answered: Long?, position: Double?): Boolean {
            if (answered != null && answered >= WAITS) return false
            // The track may have been playing on from there since it was let go.
            return position == null || position < to - NEAR || position > to + since / 1_000.0 + NEAR
        }

        /** How long the state is waited for after the answer, in milliseconds. The helper's last look at Music comes after one second. */
        const val WAITS = 2_000L

        /** How far from the place a position may be that is still taken for it, in seconds. Music goes to about there. */
        const val NEAR = 2.0
    }
}
