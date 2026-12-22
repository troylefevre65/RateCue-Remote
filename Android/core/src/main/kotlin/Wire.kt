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

    /** The largest picture the helper gives, in pixels on its longer side. */
    const val LARGEST_ARTWORK = 600

    /** How many lines of a list the app asks for at a time: what the helper sends when it is not told. It sends 200 at most. */
    const val PAGE = 100
}
