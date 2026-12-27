// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.Timer

/**
 * A pairing with the helper at one place. Where the typed digits say which helper is meant it may be
 * at any of several: they are connected to one after the other, until one has the certificate that
 * the digits name. That one is sent the code, and what comes of it is the end. The others are sent
 * nothing.
 *
 * Everything here runs on the thread of `timer`, as a session does, and `done` is called there.
 */
class PairingRound(
    private val places: List<Endpoint>,
    /** Makes a connection of its own to each of them. */
    private val lineTo: (Endpoint) -> HelperLine,
    private val timer: Timer,
    private val proof: Proof,
    /** What the Mac's list of remotes calls this one. */
    private val name: String,
    private val done: (Ended) -> Unit,
) {
    /** What became of it, with which of the places, and the certificate that was taken there. */
    class Ended(val result: PairingAttempt.Result, val to: Endpoint, val shown: Fingerprint?)

    private var at = 0
    private var line: HelperLine? = null
    private var attempt: PairingAttempt? = null

    /** What the first of them came to that answered and is not the one. It says more than that another could not be reached. */
    private var anotherAnswered: Ended? = null

    fun start() {
        val to = places[at]
        val line = lineTo(to)
        this.line = line
        attempt = PairingAttempt(line, timer, proof, name) { came(it, to, line) }.also { it.start() }
    }

    /** Lets go of the connection, made or not. Nothing more is told. */
    fun cancel() {
        attempt?.cancel()
        letGo()
    }

    private fun came(result: PairingAttempt.Result, to: Endpoint, line: HelperLine) {
        // The line forgets the certificate as it is let go of.
        val ended = Ended(result, to, line.shown)
        letGo()
        if (result !is PairingAttempt.Result.Failed || ended.shown != null) return done(ended)
        if (result.why == HelperLine.NOT_THE_NAMED_HELPER && anotherAnswered == null) anotherAnswered = ended
        at += 1
        if (at < places.size) start() else done(anotherAnswered ?: ended)
    }

    private fun letGo() {
        attempt = null
        line?.shutDown()
        line = null
    }
}
