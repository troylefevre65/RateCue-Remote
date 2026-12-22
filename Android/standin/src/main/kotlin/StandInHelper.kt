// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import mockwebserver3.Dispatcher
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import mockwebserver3.RecordedRequest
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okhttp3.tls.HandshakeCertificates
import okhttp3.tls.HeldCertificate
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.Stamp
import org.ratecue.remote.core.Wire
import java.net.InetAddress
import java.net.NetworkInterface
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import kotlin.math.abs

/**
 * A stand-in for the helper: it speaks the protocol to the app as the helper does, over TLS with a
 * certificate of its own, and pairs as the helper pairs. Behind it is a made-up [World] where the
 * helper has Music and RateCue.
 *
 * It is for building and testing the app where there is no Mac. It is not the helper, and what it
 * says about a format is invented. The helper's own behavior is in `Helper/Sources`, and where the
 * two differ the helper is right.
 */
class StandInHelper(
    val identity: HeldCertificate = newIdentity(),
    /** The name the reply to `pair` gives, as the helper gives the Mac's. */
    val name: String = "Stand-in Mac",
    private val clock: () -> Long = System::currentTimeMillis,
    handsets: List<Handset> = emptyList(),
) {
    /** A paired handset. Only the SHA-256 of its token is kept, as the helper keeps it. */
    data class Handset(val id: String, val name: String, val tokenHash: String, val pairedAt: Long)

    /** What the person at the Mac is shown when a pairing is opened. */
    class Pairing(val code: String, val secret: String, val check: String)

    private class Window(val code: String, val secret: String, val opened: Long) {
        var wrongTries = 0
        var used = false

        fun isOpen(now: Long) = !used && wrongTries < MOST_WRONG_TRIES && now - opened < PAIRING_LASTS
    }

    private class Client(val socket: WebSocket) {
        var handset: Handset? = null
    }

    /** SHA-256 of the certificate: what a handset records at pairing. */
    val fingerprint: Fingerprint = Fingerprint.of(identity.certificate.encoded)

    /** Called on the stand-in's thread with a line for its log. It carries no token and no secret. */
    @Volatile
    var log: (String) -> Unit = {}

    /** Called on the stand-in's thread when the list of handsets has changed, to keep it. */
    @Volatile
    var handsetsChanged: (List<Handset>) -> Unit = {}

    /**
     * How long after a command the changed state is sent, in milliseconds. The helper looks at
     * Music again 0.4 s after each command, because Music goes on reporting its old state for a moment.
     */
    @Volatile
    var lag = 150L

    private val world = World(clock)
    private val thread = Executors.newSingleThreadScheduledExecutor { work ->
        Thread(work, "ratecue-remote-standin").apply { isDaemon = true }
    }
    private val server = MockWebServer()
    private val clients = LinkedHashMap<WebSocket, Client>()
    private val handsets = ArrayList(handsets)
    private var window: Window? = null
    private var lastSaid: JsonObject? = null
    private val random = SecureRandom()

    /** The port, once started. */
    val port: Int get() = server.port

    /**
     * Starts listening and returns the port. Port 0 lets the system choose one. Unless
     * `everyInterface`, only this computer can connect.
     */
    fun start(port: Int = 0, everyInterface: Boolean = false): Int {
        server.useHttps(HandshakeCertificates.Builder().heldCertificate(identity).build().sslSocketFactory())
        server.dispatcher = object : Dispatcher() {
            override fun dispatch(request: RecordedRequest): MockResponse {
                val offered = request.headers.values("Sec-WebSocket-Protocol").flatMap { it.split(',') }.map { it.trim() }
                val upgrade = request.headers["Upgrade"].equals("websocket", ignoreCase = true)
                // A web page is not a handset: a browser always sends Origin, and a handset never does.
                if (!upgrade || request.headers["Origin"] != null || Wire.SUBPROTOCOL !in offered) {
                    return MockResponse.Builder().code(400).build()
                }
                return MockResponse.Builder()
                    .webSocketUpgrade(Connection())
                    .setHeader("Sec-WebSocket-Protocol", Wire.SUBPROTOCOL)
                    .build()
            }
        }
        server.start(InetAddress.getByName(if (everyInterface) "0.0.0.0" else "127.0.0.1"), port)
        thread.scheduleWithFixedDelay({ guarded { if (clients.values.any { it.handset != null }) announce() } }, 500, 500, TimeUnit.MILLISECONDS)
        return server.port
    }

    /** Tells every handset the helper is going, and stops listening. */
    fun stop() {
        try {
            ask {
                val bye = buildJsonObject {
                    put("type", "bye")
                    put("reason", "stopping")
                }.toString()
                for (client in clients.values) if (client.handset != null) client.socket.send(bye)
                for (client in clients.values) client.socket.close(1001, null)
            }
            Thread.sleep(150)
        } catch (_: Exception) {
            // The thread has gone already: there is nobody left to tell.
        }
        thread.shutdownNow()
        server.close()
    }

    /**
     * Changes the made-up Mac, as a person at it would: quits Music, turns RateCue off, sets the
     * volume. The changed state is sent to the handsets at once.
     */
    fun <T> change(action: World.() -> T): T = ask {
        val result = world.action()
        announce()
        result
    }

    /** Opens a pairing, replacing one that was open, as `ratecue-remote-helper pair` does. */
    fun openPairing(): Pairing = ask {
        val code = (random.nextInt(1_000_000)).toString().padStart(6, '0')
        val secret = hex(ByteArray(16).also(random::nextBytes))
        window = Window(code, secret, tick())
        log("A pairing was opened, for ${PAIRING_LASTS / 1000} seconds.")
        Pairing(code, secret, fingerprint.checkNumber)
    }

    /** The link the pairing's QR code holds. */
    fun link(host: String, pairing: Pairing): String =
        "${Wire.PAIRING_SCHEME}://pair?host=$host&port=$port&cert=${fingerprint.hex}&secret=${pairing.secret}"

    fun handsets(): List<Handset> = ask { handsets.toList() }

    /** How many handsets have said hello and are still connected. */
    fun connected(): Int = ask { clients.values.count { it.handset != null } }

    /** Removes a handset, as `ratecue-remote-helper forget` does. It is told so and its connections are closed. */
    fun forget(id: String): Boolean = ask {
        if (!handsets.removeAll { it.id == id }) return@ask false
        handsetsChanged(handsets.toList())
        log("The handset $id was removed.")
        val bye = buildJsonObject {
            put("type", "bye")
            put("reason", "removed")
        }.toString()
        for (client in clients.values.toList()) {
            if (client.handset?.id == id) {
                client.socket.send(bye)
                drop(client, after = 200)
            }
        }
        true
    }

    // MARK: Connections

    private inner class Connection : WebSocketListener() {
        override fun onOpen(webSocket: WebSocket, response: Response) = later { accept(webSocket) }

        override fun onMessage(webSocket: WebSocket, text: String) = later { read(webSocket, text) }

        override fun onClosing(webSocket: WebSocket, code: Int, reason: String) {
            webSocket.close(1000, null)
            later { left(webSocket) }
        }

        override fun onClosed(webSocket: WebSocket, code: Int, reason: String) = later { left(webSocket) }

        override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) = later { left(webSocket) }
    }

    private fun accept(socket: WebSocket) {
        val strangers = clients.values.count { it.handset == null }
        if (clients.size >= MOST_CLIENTS || strangers >= MOST_STRANGERS) {
            socket.cancel()
            return
        }
        val client = Client(socket)
        clients[socket] = client
        // A connection that has not said a good hello within five seconds is closed.
        thread.schedule({ guarded { if (client.handset == null && clients[socket] === client) drop(client, after = 0) } }, HELLO_WITHIN, TimeUnit.MILLISECONDS)
    }

    private fun left(socket: WebSocket) {
        val client = clients.remove(socket) ?: return
        client.handset?.let { log("The handset \"${it.name}\" left. ${clients.values.count { one -> one.handset != null }} connected.") }
    }

    private fun drop(client: Client, after: Long) {
        thread.schedule({ guarded {
            client.socket.close(1000, null)
            left(client.socket)
        } }, after, TimeUnit.MILLISECONDS)
    }

    private fun read(socket: WebSocket, text: String) {
        val client = clients[socket] ?: return
        if (text.toByteArray(Charsets.UTF_8).size > Wire.LONGEST_REQUEST) {
            drop(client, after = 0)
            return
        }
        val fields = try {
            Json.parseToJsonElement(text) as? JsonObject
        } catch (_: Exception) {
            null
        }
        val id = fields?.whole("id")
        val type = fields?.text("type")
        val unreadable = when {
            fields == null -> "The message is not a JSON object."
            id == null -> "The request has no id."
            type == null -> "The request has no type."
            else -> null
        }
        if (unreadable != null || fields == null || id == null || type == null) {
            fail(client, id, "badRequest", unreadable ?: "The request could not be read.")
            if (client.handset == null) drop(client, after = 200)
            return
        }
        when (type) {
            "pair" -> pair(client, id, fields)
            "hello" -> hello(client, id, fields)
            else -> {
                if (client.handset == null) {
                    refuse(client, id, "unauthorized", "Say hello first.")
                    return
                }
                handle(client, id, type, fields)
            }
        }
    }

    private fun hello(client: Client, id: Int, fields: JsonObject) {
        val token = fields.text("token")
        val protocol = fields.whole("protocol")
        if (token == null || protocol == null) {
            fail(client, id, "badRequest", "hello needs a token and a protocol.")
            if (client.handset == null) drop(client, after = 200)
            return
        }
        val hash = sha256(token)
        val handset = handsets.firstOrNull { MessageDigest.isEqual(it.tokenHash.toByteArray(), hash.toByteArray()) }
        if (handset == null) {
            refuse(client, id, "unauthorized", "The helper does not know this handset.")
            return
        }
        if (protocol != Wire.VERSION) {
            refuse(client, id, "unsupportedProtocol", "The helper speaks protocol ${Wire.VERSION}.") {
                put("protocols", buildJsonArray { add(JsonPrimitive(Wire.VERSION)) })
            }
            return
        }
        client.handset = handset
        log("The handset \"${handset.name}\" said hello (${fields.text("app").orEmpty().take(40)}). ${clients.values.count { it.handset != null }} connected.")
        val state = world.state()
        lastSaid = state
        reply(client, id) {
            put("helper", VERSION)
            put("protocols", buildJsonArray { add(JsonPrimitive(Wire.VERSION)) })
            put("state", state)
        }
    }

    private fun pair(client: Client, id: Int, fields: JsonObject) {
        val offered = fields.text("secret") ?: fields.text("code") ?: ""
        if (!Proof.isSecret(offered) && !Proof.isCode(offered)) {
            fail(client, id, "badRequest", "pair needs a secret or a code.")
            if (client.handset == null) drop(client, after = 200)
            return
        }
        // Anything that is not the open pairing's secret or code is refused in the same words, so
        // that a guess learns nothing from the answer.
        val now = tick()
        val open = window?.takeIf { it.isOpen(now) }
        val matches = open != null && (same(offered, open.secret) or same(offered, open.code))
        if (open == null || !matches) {
            if (open != null) {
                open.wrongTries += 1
                if (!open.isOpen(now)) log("The pairing was ended by wrong tries.")
            }
            refuse(client, id, "unauthorized", "No pairing is open for this.")
            return
        }
        open.used = true
        if (handsets.size >= MOST_HANDSETS) {
            refuse(client, id, "tooManyHandsets", "The helper has $MOST_HANDSETS handsets paired already. Remove one at the Mac.")
            return
        }
        val token = hex(ByteArray(32).also(random::nextBytes))
        val hash = sha256(token)
        val cleaned = fields.text("name").orEmpty().filter { it != '\n' && it != '\r' }.trim().take(60)
        val handset = Handset(hash.substring(0, 8), cleaned.ifEmpty { "A handset" }, hash, clock())
        handsets.add(handset)
        handsetsChanged(handsets.toList())
        log("Paired the handset \"${handset.name}\" (${handset.id}).")
        reply(client, id) {
            put("token", token)
            put("helper", name)
            put("handset", handset.id)
        }
    }

    private fun handle(client: Client, id: Int, type: String, fields: JsonObject) {
        when (type) {
            "state" -> reply(client, id) { put("state", world.state()) }
            "transport" -> {
                val action = fields.text("action")
                val position = fields.number("position")
                if (action == null) {
                    fail(client, id, "badRequest", "transport needs an action.")
                    return
                }
                if (action == "seek" && (position == null || position < 0)) {
                    fail(client, id, "badRequest", "seek needs a position that is not before the start.")
                    return
                }
                val refusal = world.transport(action, position)
                if (refusal != null) fail(client, id, refusal.code, refusal.message) else reply(client, id)
                thread.schedule({ guarded { announce() } }, lag, TimeUnit.MILLISECONDS)
            }
            "musicVolume" -> {
                val percent = fields.whole("percent")
                if (percent == null) {
                    fail(client, id, "badRequest", "musicVolume needs a percent.")
                    return
                }
                val refusal = world.setVolume(percent)
                if (refusal != null) fail(client, id, refusal.code, refusal.message) else reply(client, id)
                thread.schedule({ guarded { announce() } }, lag, TimeUnit.MILLISECONDS)
            }
            "artwork" -> {
                val size = fields.whole("size")
                val index = world.index
                if (fields.text("ref") == null || size == null || size < 1) {
                    fail(client, id, "badRequest", "artwork needs a ref and a size.")
                } else if (index == null || fields.text("ref") != world.artworkRef()) {
                    fail(client, id, "badRequest", "There is no picture for that.")
                } else {
                    val picture = Pictures.cover(index, world.songs[index].title, world.album, minOf(size, Wire.LARGEST_ARTWORK))
                    reply(client, id) {
                        put("mime", "image/jpeg")
                        put("data", Base64.getEncoder().encodeToString(picture))
                    }
                }
            }
            // What the person at the Mac does. A handset that asks is told so, and stays connected.
            "pairingOpen", "pairingState", "handsets", "forget" -> fail(client, id, "unauthorized", "That is done at the Mac.")
            "search", "album", "playlists", "play" -> fail(client, id, "searchUnavailable", "The stand-in has no search and no play sequence yet.")
            else -> fail(client, id, "badRequest", "The helper does not know the request \"${type.take(40)}\".")
        }
    }

    /** Sends the state to every handset when a listener would see a difference. */
    private fun announce() {
        val state = world.state()
        if (looksTheSame(state, lastSaid)) return
        lastSaid = state
        val event = JsonObject(state + ("type" to JsonPrimitive("state"))).toString()
        for (client in clients.values) if (client.handset != null) client.socket.send(event)
    }

    /**
     * True when nothing changed but the clock, and the position is where the passing of time alone
     * would have put it. This is the helper's own rule, `looksTheSame` in `RemoteState.swift`.
     */
    private fun looksTheSame(now: JsonObject, before: JsonObject?): Boolean {
        if (before == null) return false
        fun still(state: JsonObject): JsonObject {
            val track = (state["track"] as? JsonObject)?.let { JsonObject(it - "position" - "positionAt") }
            return JsonObject(state - "at" - "track" + if (track != null) mapOf("track" to track) else emptyMap<String, JsonElement>())
        }
        if (still(now) != still(before)) return false
        val track = now["track"] as? JsonObject ?: return true
        val was = before["track"] as? JsonObject ?: return true
        val position = track.number("position") ?: return true
        val earlier = was.number("position") ?: return true
        val playing = (now["music"] as? JsonObject)?.text("player") == "playing"
        val between = (Stamp.millis(track.text("positionAt")) ?: 0L) - (Stamp.millis(was.text("positionAt")) ?: 0L)
        return abs(position - (earlier + if (playing) between / 1000.0 else 0.0)) <= 1.5
    }

    private fun reply(client: Client, id: Int, more: JsonObjectBuilder.() -> Unit = {}) {
        client.socket.send(buildJsonObject {
            put("id", id)
            put("ok", true)
            more()
        }.toString())
    }

    private fun fail(client: Client, id: Int?, code: String, message: String, more: JsonObjectBuilder.() -> Unit = {}) {
        client.socket.send(buildJsonObject {
            id?.let { put("id", it) }
            put("ok", false)
            put("error", code)
            put("message", message)
            more()
        }.toString())
    }

    /** Refuses, and closes the connection a moment later, so that the answer arrives first. */
    private fun refuse(client: Client, id: Int, code: String, message: String, more: JsonObjectBuilder.() -> Unit = {}) {
        fail(client, id, code, message, more)
        drop(client, after = 200)
    }

    // MARK: The stand-in's one thread

    private fun later(action: () -> Unit) {
        try {
            thread.execute { guarded(action) }
        } catch (_: RejectedExecutionException) {
            // Stopped: what a closing connection still says is not wanted.
        }
    }

    private fun guarded(action: () -> Unit) {
        try {
            action()
        } catch (failure: Exception) {
            log("The stand-in failed: $failure")
        }
    }

    private fun <T> ask(action: () -> T): T = thread.submit(action).get(10, TimeUnit.SECONDS)

    private fun tick(): Long = System.nanoTime() / 1_000_000

    companion object {
        /** The helper's version is `0.2.0`. The stand-in says what it is, wherever that version is shown. */
        const val VERSION = "0.2.0 stand-in"
        const val DEFAULT_PORT = 47_826
        const val PAIRING_LASTS = 120_000L
        const val MOST_WRONG_TRIES = 5
        const val MOST_HANDSETS = 16
        const val MOST_CLIENTS = 8
        const val MOST_STRANGERS = 4
        const val HELLO_WITHIN = 5_000L

        /** A P-256 key and a certificate for it that nobody signed, good for ten years, as the helper's is. */
        fun newIdentity(): HeldCertificate = HeldCertificate.Builder()
            .ecdsa256()
            .commonName("RateCue Remote stand-in helper")
            .duration(3650, TimeUnit.DAYS)
            .build()

        /** This computer's addresses on the home network, for the pairing's QR code. */
        fun homeAddresses(): List<String> {
            val found = ArrayList<String>()
            for (card in NetworkInterface.getNetworkInterfaces().asSequence()) {
                if (!card.isUp || card.isLoopback || card.isVirtual) continue
                for (address in card.inetAddresses.asSequence()) {
                    if (address is java.net.Inet4Address && address.isSiteLocalAddress) found.add(address.hostAddress)
                }
            }
            return found.distinct()
        }

        fun sha256(text: String): String = hex(MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8)))

        private fun hex(bytes: ByteArray): String = bytes.joinToString("") { (it.toInt() and 0xFF).toString(16).padStart(2, '0') }

        /** Compares two strings in a time that does not depend on where they differ. */
        private fun same(a: String, b: String): Boolean =
            a.isNotEmpty() && MessageDigest.isEqual(a.toByteArray(Charsets.UTF_8), b.toByteArray(Charsets.UTF_8))

        private fun JsonObject.text(name: String): String? = (this[name] as? JsonPrimitive)?.takeIf { it.isString }?.content

        private fun JsonObject.whole(name: String): Int? = (this[name] as? JsonPrimitive)?.takeIf { !it.isString }?.intOrNull

        private fun JsonObject.number(name: String): Double? = (this[name] as? JsonPrimitive)?.takeIf { !it.isString }?.doubleOrNull
    }
}
