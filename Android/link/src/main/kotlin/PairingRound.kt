// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Timer

/**
 * A pairing with the helper at one place. Where the typed digits say which helper is meant it may be
 * at any of several. They are all connected to at once, so that one that sleeps costs no time, and
 * each connection ends by itself where the certificate is not the one that the digits name.
 *
 * The first connection to be made is the only one that anything is sent over. The others are let go
 * of then, so a helper that was found under two names is sent the code once. What comes of that one
 * is the end.
 *
 * Everything here runs on the thread of `timer`, as a session does, and `done` is called there.
 */
class PairingRound(
    places: List<Place>,
    /** Makes a connection of its own to each of them. */
    private val lineTo: (Endpoint) -> HelperLine,
    private val timer: Timer,
    private val proof: Proof,
    /** What the Mac's list of remotes calls this one. */
    private val name: String,
    private val done: (Ended) -> Unit,
) {
    /** Where a helper may be, and what Bonjour said of it where it was found there. */
    class Place(val at: Endpoint, val found: Sighting? = null)

    /** What became of it, with which of the places, and the certificate that was taken there. Where none was the helper that is meant, `away` are those that did not say what they are. */
    class Ended(val result: PairingAttempt.Result, val with: Place, val shown: Fingerprint?, val away: List<Place>)

    private inner class Try(val place: Place) {
        val line = lineTo(place.at)
        val attempt = PairingAttempt(line, timer, proof, name, connected = { goOnWith(this) }) { came(this, it) }

        /** Why no connection to it was made. */
        var failed: PairingAttempt.Result.Failed? = null

        fun letGo() {
            attempt.cancel()
            line.shutDown()
        }
    }

    private val tries = places.map(::Try)

    fun start() = tries.forEach { it.attempt.start() }

    /** Lets go of the connections, made or not. Nothing more is told. */
    fun cancel() = tries.forEach(Try::letGo)

    private fun goOnWith(one: Try) {
        for (other in tries) if (other !== one) other.letGo()
    }

    private fun came(one: Try, result: PairingAttempt.Result) {
        // The line forgets the certificate as it is let go of.
        val shown = one.line.shown
        one.letGo()
        if (result !is PairingAttempt.Result.Failed || shown != null) {
            goOnWith(one)
            return done(Ended(result, one.place, shown, emptyList()))
        }
        one.failed = result
        if (tries.any { it.failed == null }) return
        // That another one answered says more than that one could not be reached.
        val (others, away) = tries.partition { it.failed?.why == HelperLine.NOT_THE_NAMED_HELPER }
        val told = others.firstOrNull() ?: one
        done(Ended(told.failed ?: result, told.place, null, away.map { it.place }))
    }
}
