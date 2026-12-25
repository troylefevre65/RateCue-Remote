// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/** The protocol's version, and how a connection names it: as a WebSocket subprotocol. */
object Wire {
    const val VERSION = 0
    const val SUBPROTOCOL = "ratecue-remote.v0"

    /** The longest message the helper reads from a handset, in bytes. */
    const val LONGEST_REQUEST = 16 * 1024

    /** The Bonjour service type the helper advertises. */
    const val SERVICE_TYPE = "_ratecue-remote._tcp"

    /** The scheme of the link a pairing QR code holds. */
    const val PAIRING_SCHEME = "ratecue-remote"

    /** The largest picture the helper gives, in pixels on its longer side. One built before Dec 25, 2026 gives 600 at most, whatever it is asked for. */
    const val LARGEST_ARTWORK = 1200

    /**
     * The size in which a picture is asked for that is drawn this many pixels wide: the next full
     * hundred, so that a few pixels more or less are not another picture. It is never smaller than
     * a list's line has, nor larger than the helper gives.
     */
    fun artworkSize(drawn: Int): Int = (drawn + 99).floorDiv(100).times(100).coerceIn(CoverWatch.LINE, LARGEST_ARTWORK)

    /** How many lines of a list the app asks for at a time: what the helper sends when it is not told. It sends 200 at most. */
    const val PAGE = 100
}
