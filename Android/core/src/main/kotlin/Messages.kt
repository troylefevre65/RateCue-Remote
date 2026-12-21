// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

/** One of Music's transport commands, as the protocol names them. */
enum class TransportAction(val wire: String) {
    Play("play"), Pause("pause"), PlayPause("playpause"), Next("next"),

    /** To the start of the track, or to the track before when already at the start. */
    Back("back"),
    Previous("previous"),
}

enum class SearchScope(val wire: String) { Catalog("catalog"), Library("library") }

enum class SearchKind(val wire: String) { Songs("songs"), Albums("albums") }

/**
 * What the helper made to stand for something that can be played. The handset hands one back
 * unchanged. It does not build one or read into it.
 */
data class ItemReference(val fields: JsonObject)

/** What a handset asks of the helper. */
sealed class Request {
    /** The first message on a connection. */
    data class Hello(val token: String, val app: String, val protocol: Int = Wire.VERSION) : Request()

    /** The one thing a handset that has not paired may ask. `secret` is from the QR code. */
    data class Pair(val secret: String, val name: String) : Request()
    data object State : Request()
    data class Transport(val action: TransportAction) : Request()
    data class Seek(val position: Double) : Request()
    data class Search(val text: String, val scope: SearchScope, val kind: SearchKind, val limit: Int? = null) : Request()
    data class Album(val album: ItemReference) : Request()
    data object Playlists : Request()
    data class Play(val item: ItemReference) : Request()
    data class Artwork(val ref: String, val size: Int) : Request()
    data class MusicVolume(val percent: Int) : Request()

    /** The request as the text of one message. */
    fun text(id: Int): String = buildJsonObject {
        put("id", id)
        when (val request = this@Request) {
            is Hello -> {
                put("type", "hello")
                put("token", request.token)
                put("protocol", request.protocol)
                put("app", request.app)
            }
            is Pair -> {
                put("type", "pair")
                put("secret", request.secret)
                put("name", request.name)
            }
            State -> put("type", "state")
            is Transport -> {
                put("type", "transport")
                put("action", request.action.wire)
            }
            is Seek -> {
                put("type", "transport")
                put("action", "seek")
                put("position", request.position)
            }
            is Search -> {
                put("type", "search")
                put("text", request.text)
                put("scope", request.scope.wire)
                put("kind", request.kind.wire)
                request.limit?.let { put("limit", it) }
            }
            is Album -> {
                put("type", "album")
                put("album", request.album.fields)
            }
            Playlists -> put("type", "playlists")
            is Play -> {
                put("type", "play")
                put("item", request.item.fields)
            }
            is Artwork -> {
                put("type", "artwork")
                put("ref", request.ref)
                put("size", request.size)
            }
            is MusicVolume -> {
                put("type", "musicVolume")
                put("percent", request.percent)
            }
        }
    }.toString()
}

/** A failure as the helper tells of it: a code from the protocol and words for the screen. */
data class RemoteError(
    /** One of [Errors], or a code of a later protocol that this build does not know. */
    val code: String,
    val message: String,
    /** With `searchLimited`: how many seconds to wait. */
    val retryAfter: Int? = null,
    /** With `unsupportedProtocol`: the versions the helper speaks. */
    val protocols: List<Int> = emptyList(),
)

object Errors {
    const val UNAUTHORIZED = "unauthorized"
    const val UNSUPPORTED_PROTOCOL = "unsupportedProtocol"
    const val BAD_REQUEST = "badRequest"
    const val MUSIC_NOT_RUNNING = "musicNotRunning"
    const val MUSIC_REFUSED = "musicRefused"
    const val MUSIC_TIMEOUT = "musicTimeout"
    const val MUSIC_VOLUME_ZERO = "musicVolumeZero"
    const val MUSIC_NOT_RESPONDING = "musicNotResponding"
    const val SEARCH_UNAVAILABLE = "searchUnavailable"
    const val SEARCH_LIMITED = "searchLimited"
    const val NOT_STREAMABLE = "notStreamable"
    const val WRONG_TRACK = "wrongTrack"
    const val PLAY_FAILED = "playFailed"
    const val REPLACED = "replaced"
    const val VOLUME_LOCKED = "volumeLocked"
}

enum class PlayStage { Opening, Starting, Skipping, Playing, Failed }

/** One stage of a play sequence, as the helper reports it while it happens. */
data class PlayEvent(
    /** The `id` of the `play` request this belongs to. */
    val request: Int,
    val stage: PlayStage,
    /** With `Skipping`: the track reached so far, and the one chosen. */
    val track: Int? = null,
    val of: Int? = null,
    /** With `Failed`: a code from [Errors], and words for the screen. */
    val reason: String? = null,
    val message: String? = null,
    /** With `Failed`: what Music was left playing, when it is not what was chosen. */
    val playingInstead: Left? = null,
) {
    data class Left(val title: String, val album: String)

    /** `Playing` and `Failed` end the sequence. */
    val ends: Boolean get() = stage == PlayStage.Playing || stage == PlayStage.Failed
}

/** What the helper sends: a reply to a request, or an event. */
sealed class Incoming {
    /** The answer to the request with the same `id`. `error` is null when the helper did as asked. */
    data class Reply(val id: Int?, val fields: JsonObject, val error: RemoteError?) : Incoming() {
        val ok: Boolean get() = error == null

        /** The state in the reply to `hello` and to `state`. */
        val state: RemoteState? get() = fields.part("state")?.let(RemoteState::read)

        /** The helper's version, in the reply to `hello`. Its name, in the reply to `pair`. */
        val helper: String? get() = fields.text("helper")

        /** The token for this handset, in the reply to `pair`. */
        val token: String? get() = fields.text("token")

        /** The picture in the reply to `artwork`, still in base64. */
        val artworkData: String? get() = fields.text("data")
        val artworkMime: String? get() = fields.text("mime")
    }

    data class State(val state: RemoteState) : Incoming()
    data class Play(val event: PlayEvent) : Incoming()

    /** Sent before the helper closes the connection on purpose: `stopping`, `removed` or `protocol`. */
    data class Bye(val reason: String) : Incoming()

    /** A message this build does not know or cannot read. The protocol asks that it be ignored. */
    data class Unread(val why: String) : Incoming()
}

/** Reads what the helper sends. */
object Messages {
    fun read(text: String): Incoming {
        val fields = try {
            Json.parseToJsonElement(text) as? JsonObject
        } catch (_: Exception) {
            null
        } ?: return Incoming.Unread("The message is not a JSON object.")

        val ok = fields.flag("ok")
        if (ok != null) return Incoming.Reply(fields.whole("id"), fields, if (ok) null else error(fields))

        return when (val type = fields.text("type")) {
            "state" -> RemoteState.read(fields)?.let { Incoming.State(it) } ?: Incoming.Unread("The state has no music.")
            "play" -> play(fields)?.let { Incoming.Play(it) } ?: Incoming.Unread("The play event has no request or stage.")
            "bye" -> Incoming.Bye(fields.text("reason") ?: "")
            null -> Incoming.Unread("The message has no type.")
            else -> Incoming.Unread("This build does not know the event \"${type.take(40)}\".")
        }
    }

    private fun error(fields: JsonObject) = RemoteError(
        code = fields.text("error") ?: "",
        message = fields.text("message")?.takeIf { it.isNotBlank() } ?: "The helper refused the request.",
        retryAfter = fields.whole("retryAfter"),
        protocols = fields.list("protocols").orEmpty().mapNotNull { it.asWhole },
    )

    private fun play(fields: JsonObject): PlayEvent? {
        val request = fields.whole("request") ?: return null
        val stage = when (fields.text("stage")) {
            "opening" -> PlayStage.Opening
            "starting" -> PlayStage.Starting
            "skipping" -> PlayStage.Skipping
            "playing" -> PlayStage.Playing
            "failed" -> PlayStage.Failed
            else -> return null
        }
        return PlayEvent(
            request = request,
            stage = stage,
            track = fields.whole("track"),
            of = fields.whole("of"),
            reason = fields.text("reason"),
            message = fields.text("message"),
            playingInstead = fields.part("playingInstead")?.let {
                PlayEvent.Left(it.text("title").orEmpty(), it.text("album").orEmpty())
            },
        )
    }
}
