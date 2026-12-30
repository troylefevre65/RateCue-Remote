// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import okhttp3.Dns
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.HomeNetwork
import org.ratecue.remote.core.Line
import org.ratecue.remote.core.TypedCode
import org.ratecue.remote.core.Wire
import java.net.InetAddress
import java.net.UnknownHostException
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLException

/**
 * Where the helper is, and which certificate is its own.
 *
 * `certificate` is null in one case only: pairing by what was typed, where the handset has not yet
 * learned it. The connection then takes the one certificate that the `typed` digits name. Where
 * they name none it takes whatever it is shown, and [HelperLine.shown] says which, for a person to
 * compare before the pairing is kept.
 */
data class Endpoint(val host: String, val port: Int, val certificate: Fingerprint?, val typed: TypedCode? = null)

/**
 * The connection to the helper: a WebSocket that names the protocol as its subprotocol, over TLS
 * that accepts the helper's certificate and no other. Nothing is sent in the clear, and there is
 * no way to ask for that.
 *
 * `endpoint` is asked at every new connection, so that a helper whose address has changed is found
 * where it is now. `onSession` runs its argument on the session's thread: the connection's own
 * threads never call the session. `tick` is the session's clock, and is read on the connection's
 * thread as something comes, since the session's may have its hands full. `unreachable` is told on
 * the session's thread of every connection that failed: true where the system had no way to send
 * anything, so that nothing left this device. What it gives is said in place of "The helper cannot
 * be reached."
 */
class HelperLine(
    private val endpoint: () -> Endpoint?,
    private val onSession: (() -> Unit) -> Unit,
    private val tick: () -> Long,
    private val unreachable: (stayed: Boolean) -> String? = { null },
) : Line {
    private var shared: OkHttpClient? = null
    private var client: OkHttpClient? = null
    private var trust: HelperTrust? = null
    private var trustFor: Fingerprint? = null
    private var socket: WebSocket? = null

    /** The certificate the present connection was shown and took. Null until TLS is made. */
    val shown: Fingerprint? get() = trust?.shown

    override fun open(events: Line.Events) {
        close()
        // What a pairing code or an advertisement gave is gone to only where it is an address of the home network.
        val to = endpoint()?.takeIf { HomeNetwork.allows(it.host) }
        val url = try {
            to?.let { HttpUrl.Builder().scheme("https").host(it.host).port(it.port).build() }
        } catch (_: IllegalArgumentException) {
            null
        }
        if (to == null || url == null) {
            onSession { events.closed(ADDRESS_NOT_KNOWN) }
            return
        }
        // No Origin is sent: a browser sends one, and the helper refuses whatever does.
        val request = Request.Builder().url(url).header("Sec-WebSocket-Protocol", Wire.SUBPROTOCOL).build()
        socket = client(to.certificate, to.typed).newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (response.header("Sec-WebSocket-Protocol") != Wire.SUBPROTOCOL) {
                    webSocket.cancel()
                    onSession { events.closed(NOT_THE_PROTOCOL) }
                    return
                }
                onSession { events.opened() }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                val at = tick()
                onSession { events.text(text, at) }
            }

            override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
                webSocket.close(1000, null)
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                onSession { events.closed(null) }
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                val why = words(t, response)
                val stayed = response == null && staysHere(t)
                onSession {
                    val better = unreachable(stayed)
                    events.closed(if (why == CANNOT_BE_REACHED && better != null) better else why)
                }
            }
        })
    }

    override fun send(text: String): Boolean = socket?.send(text) ?: false

    override fun close() {
        socket?.cancel()
        socket = null
    }

    /** Lets go of the connection's threads. The line is not used again. */
    fun shutDown() {
        close()
        shared?.let {
            it.dispatcher.executorService.shutdown()
            it.connectionPool.evictAll()
        }
        shared = null
        client = null
        trust = null
    }

    private fun client(certificate: Fingerprint?, typed: TypedCode?): OkHttpClient {
        // A connection that takes any certificate starts from nothing each time, so that what it
        // was shown before is never taken for what it is shown now.
        client?.let { if (certificate != null && certificate == trustFor) return it }
        val base = shared ?: OkHttpClient.Builder()
            .connectTimeout(CONNECT_WITHIN, TimeUnit.MILLISECONDS)
            // A helper that has gone without a word is noticed by the pings it no longer answers.
            .pingInterval(PING_EVERY, TimeUnit.MILLISECONDS)
            .retryOnConnectionFailure(false)
            .dns(NoNames)
            .build()
            .also { shared = it }
        val judge = when {
            certificate != null -> PinnedTrust(certificate)
            typed?.namesTheHelper == true -> NamedTrust(typed)
            else -> UnprovenTrust()
        }
        val made = base.newBuilder()
            .sslSocketFactory(judge.socketFactory(), judge)
            .hostnameVerifier(judge.hostnameVerifier())
            .build()
        trust = judge
        trustFor = certificate
        client = made
        return made
    }

    /** No name is looked up, whatever came as an address. An address in numbers is never asked of this. */
    private object NoNames : Dns {
        override fun lookup(hostname: String): List<InetAddress> = throw UnknownHostException("No name is looked up.")
    }

    companion object {
        const val CONNECT_WITHIN = 4_000L
        const val PING_EVERY = 5_000L

        const val ADDRESS_NOT_KNOWN = "The helper's address is not known."
        const val CANNOT_BE_REACHED = "The helper cannot be reached."
        const val NOT_THE_PAIRED_HELPER = "The Mac that answered is not the helper this remote is paired with."
        const val NOT_THE_NAMED_HELPER = "A digit is mistyped, or what answered is not the Mac that shows these digits. Nothing was sent to it."
        const val NOT_SECURE = "No encrypted connection to the helper could be made."
        const val REFUSED_THE_CONNECTION = "The helper refused the connection."
        const val NOT_THE_PROTOCOL = "What answered does not speak this app's protocol."

        /** Why a connection failed, in words for the screen. */
        internal fun words(failure: Throwable, response: Response?): String {
            if (response != null) return REFUSED_THE_CONNECTION
            if (causes(failure).any { it.message == HelperTrust.NOT_THE_HELPER }) return NOT_THE_PAIRED_HELPER
            if (causes(failure).any { it.message == HelperTrust.NOT_NAMED }) return NOT_THE_NAMED_HELPER
            return if (failure is SSLException) NOT_SECURE else CANNOT_BE_REACHED
        }

        /**
         * True where the system had no way to send anything to that address, so that nothing left
         * this device. The system's own words are all there is to know it by: ENETUNREACH.
         */
        internal fun staysHere(failure: Throwable): Boolean =
            causes(failure).any { it.message?.contains("Network is unreachable", ignoreCase = true) == true }

        private fun causes(failure: Throwable): Sequence<Throwable> = generateSequence(failure) { it.cause }.take(8)
    }
}
