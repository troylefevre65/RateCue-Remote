// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Where a page that scrolls has to stand for a part of it to be in sight.
 *
 * A notice that goes by itself can come under the edge of such a page, as on a small phone in
 * large letters. It would be gone before anybody had moved the page to it.
 */
object InSight {
    /**
     * Where the page has to stand, counted from its beginning. It stands at `now` and is `long`,
     * and `room` of it is seen, which fades out over `edge` at each end that is not the page's
     * own. The part goes from `top` to `bottom`. The page moves as little as will do, and not at
     * all for a part that is in sight. Of one that is higher than the room the beginning is shown.
     */
    fun at(now: Int, long: Int, room: Int, edge: Int, top: Int, bottom: Int): Int {
        val least = minOf(bottom + edge, long) - room
        val most = maxOf(top - edge, 0)
        return now.coerceAtLeast(least).coerceAtMost(most).coerceIn(0, maxOf(long - room, 0))
    }
}
