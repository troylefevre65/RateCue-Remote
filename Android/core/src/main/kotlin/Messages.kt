// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.add
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray

/** The helper says which commit it was built from in forty characters at the most. */
private const val MOST_OF_A_COMMIT = 40

/** One of Music's transport commands, as the protocol names them. */
enum class TransportAction(val wire: String) {
    Play("play"), Pause("pause"), PlayPause("playpause"), Next("next"),

    /** To the start of the track, or to the track before when already at the start. */
    Back("back"),
    Previous("previous"),
}

enum class SearchScope(val wire: String) { Catalog("catalog"), Library("library") }

/**
 * What a search is for. One request gives one kind. `Artists` is in the protocol since Dec 24,
 * 2026, and so is the library searched for anything but songs. A helper built before that day
 * refuses each as a bad request.
 */
enum class SearchKind(val wire: String) { Songs("songs"), Albums("albums"), Artists("artists") }

/** The lists the helper makes of the listener's library. Each may be of the whole library or of a part of it. */
enum class LibraryList(val wire: String) {
    Artists("artists"), Albums("albums"), Songs("songs"), Genres("genres"), Composers("composers");

    companion object {
        /** Null for a list this build does not know. */
        fun of(wire: String?): LibraryList? = entries.firstOrNull { it.wire == wire }
    }
}

/**
 * What the helper made to stand for something that can be played. The handset hands one back
 * unchanged. It does not build one or read into it.
 */
data class ItemReference(val fields: JsonObject)

/** What a handset offers to be paired: what the person at the Mac was shown. */
sealed class Proof {
    /** The one-time secret the camera read from the QR code: 32 hexadecimal digits. */
    data class Secret(val text: String) : Proof()

    /** The pairing's code, which is the first six of the digits a person typed. */
    data class Code(val digits: String) : Proof()

    companion object {
        fun isSecret(text: String): Boolean = text.length == 32 && text.all { it in '0'..'9' || it in 'a'..'f' }

        fun isCode(text: String): Boolean = text.length == 6 && text.all { it in '0'..'9' }
    }
}

/** What a handset asks of the helper. */
sealed class Request {
    /** The first message on a connection. */
    data class Hello(val token: String, val app: String, val protocol: Int = Wire.VERSION) : Request()

    /**
     * The one thing a handset that has not paired may ask, and the first message on its connection.
     * `name` is what the Mac's list of handsets calls this one, of 60 characters at most.
     */
    data class Pair(val proof: Proof, val name: String) : Request()
    data object State : Request()
    data class Transport(val action: TransportAction) : Request()
    data class Seek(val position: Double) : Request()
    data class Search(val text: String, val scope: SearchScope, val kind: SearchKind, val limit: Int? = null) : Request()
    data class Album(val album: ItemReference) : Request()

    /**
     * The albums of an artist of Apple Music's catalog. The reference is the one a search for
     * artists gave, handed back unchanged. The helper has the request since Dec 24, 2026. One
     * built before it answers that it does not know the request.
     */
    data class Artist(val artist: ItemReference) : Request()
    data object Playlists : Request()

    /**
     * One list of the listener's library, or of the part of it that `within` names: the reference
     * of an artist, an album, a genre or a composer from an earlier list, handed back unchanged.
     * The helper passes over `offset` lines and sends `limit` at most. `fresh` has it read the
     * library from Music again, for a listener who wants to see what was just added.
     */
    data class Library(
        val list: LibraryList,
        val within: ItemReference? = null,
        val offset: Int = 0,
        val limit: Int = Wire.PAGE,
        val fresh: Boolean = false,
    ) : Request()

    /** The tracks of one of the listener's playlists, in the playlist's own order, a page at a time. */
    data class Playlist(val playlist: ItemReference, val offset: Int = 0, val limit: Int = Wire.PAGE, val fresh: Boolean = false) : Request()

    /**
     * Apple Music's Home, for the listener whose account it is: what Apple Music has picked, in
     * sections under its own titles. The helper has it from Apple and not from Music, so it needs
     * neither Music running nor anything playing.
     *
     * The helper has the request since Dec 23, 2026, and gives Home once that is turned on at its
     * Mac. One built before it answers that it does not know the request.
     */
    data object Home : Request()

    data class Play(val item: ItemReference) : Request()

    /**
     * Has one track play after the one that plays, with what Music was on going on after it. The
     * reference is a song's, handed back unchanged. The answer is the whole of it: the helper has
     * taken the track, or says why it cannot. It comes when Music has taken the track, which is
     * seconds after the request, and no event follows it.
     *
     * A helper built before the request answers that it does not know it.
     */
    data class PlayNext(val item: ItemReference) : Request()

    /**
     * Asks what comes after the playing track. It is shown and not changed. The names here are
     * the ones this app's side proposed on Dec 25, 2026, and the development Mac's session took
     * for the protocol that day. A helper built before the request answers that it does not know
     * it, and the app then shows nothing of Up Next.
     */
    data object UpNext : Request()

    /**
     * Asks after the passcode by which Music at the Mac takes the helper for one of its remotes,
     * which it does once, before it says what plays next: [PasscodeWatch] has how. With `open`
     * true the helper makes one and waits for somebody to type it in Music. With false it waits
     * no more. With null it says how that stands and changes nothing. A helper that has `upNext`
     * has this as well.
     */
    data class MusicPairing(val open: Boolean? = null) : Request()

    /**
     * Plays a playlist in an order Music makes up for the one playing, and not in the playlist's
     * own. The reference is a playlist's, handed back unchanged. It is answered as `play` is: the
     * helper accepts it at once, and what becomes of it follows in `play` events that name this
     * request. Music's shuffle is then on. The helper turns it off before it plays what a `play`
     * chose, so that every other choice plays in its order.
     *
     * A helper built before the request answers that it does not know it.
     */
    data class PlayShuffled(val item: ItemReference) : Request()

    /**
     * Turns Music's shuffle on or off, and changes nothing else: what is playing goes on. The state
     * that follows says how it stands, in [RemoteState.Music.shuffle].
     *
     * Now Playing sends it since Dec 24, 2026, from its mark for shuffle.
     */
    data class Shuffle(val on: Boolean) : Request()

    /**
     * Sets Music's repeat, and changes nothing else: what is playing goes on. The state that
     * follows says how it stands, in [RemoteState.Music.repeat]. The helper has the request since
     * Dec 23, 2026, and since then a choice from a handset ends a repeat of one track by itself.
     *
     * Now Playing sends it since Dec 24, 2026, from its mark for repeat.
     */
    data class Repeat(val mode: MusicRepeat) : Request()

    /**
     * Marks the track that plays as a favorite, with Music's star, or takes the mark off. It is
     * the one request that changes the listener's library. `ref` is the `artwork` the state gave
     * with the track, handed back unchanged: it names the track, and the helper marks nothing when
     * Music has gone on to another. The state that follows says how the mark stands, in
     * [RemoteState.Track.favorite], and the star is filled from that and not from the answer.
     *
     * The helper has the request since Dec 24, 2026. One built before it does not say
     * `favorite` in its state, so the app shows no star and does not send this.
     */
    data class Favorite(val ref: String, val on: Boolean) : Request()

    /**
     * Adds the track that plays to one of the listener's playlists. It is the second request that
     * changes the listener's library, after [Favorite], and the owner asked for it on Dec 24,
     * 2026. `ref` is the `artwork` the state gave with the track, handed back unchanged, as for
     * the star: the helper adds nothing when Music has gone on to another. `playlist` is the
     * reference of a line of `playlists` that has [Entry.takesTracks], handed back unchanged.
     *
     * The answer says that Music added it, and no event follows. A track the playlist has already
     * is not added again: the helper answers [Errors.NOT_ADDED], in words. A helper built before
     * the request names no playlist that takes a track, so the app offers none and does not send
     * this.
     */
    data class AddToPlaylist(val ref: String, val playlist: ItemReference) : Request()

    /**
     * Asks whether a newer helper is released, and which app is the newest. The helper looks
     * where the project is published and keeps what it found for a day. With `fresh` it looks
     * now, but not within five minutes of its last look. It tells and installs nothing, and
     * neither does the app. A helper built before the evening of Dec 24, 2026 does not know the
     * request, and Settings then says nothing of releases.
     */
    data class Updates(val fresh: Boolean = false) : Request()

    /**
     * Asks for the words of the track that plays, while a page shows them. `ref` is the `artwork`
     * the state gave with the track, handed back unchanged, as for the star. `ask` names the
     * services on the web that the listener has said the helper may ask for them, and is left out
     * where there is none: nothing leaves the Mac then. The helper has the request since Dec 28,
     * 2026. One built before it answers that it does not know it.
     */
    data class Lyrics(val ref: String, val ask: List<String> = emptyList()) : Request()
    data class Artwork(val ref: String, val size: Int) : Request()
    data class MusicVolume(val percent: Int) : Request()

    /**
     * Has the helper open Music on the Mac, behind what is in front there. Nothing is played. The
     * owner asked for it on Dec 26, 2026: at a Mac with no screen nobody opens Music for a
     * listener with a remote. The answer says that macOS was asked, and the state says when Music
     * is open. With Music open already the helper does nothing and answers the same.
     *
     * It is sent from the button where the app says that Music is not open, and only to a helper
     * whose state has [RemoteState.Music.canOpen]. No choice to play opens Music.
     */
    data object OpenMusic : Request()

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
                when (val proof = request.proof) {
                    is Proof.Secret -> put("secret", proof.text)
                    is Proof.Code -> put("code", proof.digits)
                }
                put("name", shortened(request.name))
            }
            State -> put("type", "state")
            is Transport -> {
                put("type", "transport")
                put("action", request.action.wire)
            }
            is Seek -> {
                put("type", "transport")
                put("action", "seek")
                // JSON has no way to write what is no number.
                put("position", request.position.takeIf { it.isFinite() })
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
            is Artist -> {
                put("type", "artist")
                put("artist", request.artist.fields)
            }
            Playlists -> put("type", "playlists")
            is Library -> {
                put("type", "library")
                put("list", request.list.wire)
                request.within?.let { put("within", it.fields) }
                put("offset", request.offset)
                put("limit", request.limit)
                if (request.fresh) put("fresh", true)
            }
            is Playlist -> {
                put("type", "playlist")
                put("playlist", request.playlist.fields)
                put("offset", request.offset)
                put("limit", request.limit)
                if (request.fresh) put("fresh", true)
            }
            Home -> put("type", "home")
            is Play -> {
                put("type", "play")
                put("item", request.item.fields)
            }
            is PlayNext -> {
                put("type", "playNext")
                put("item", request.item.fields)
            }
            UpNext -> put("type", "upNext")
            is MusicPairing -> {
                put("type", "musicPairing")
                request.open?.let { put("open", it) }
            }
            is PlayShuffled -> {
                put("type", "playShuffled")
                put("item", request.item.fields)
            }
            is Shuffle -> {
                put("type", "shuffle")
                put("on", request.on)
            }
            is Repeat -> {
                put("type", "repeat")
                put("mode", request.mode.wire)
            }
            is Favorite -> {
                put("type", "favorite")
                put("ref", request.ref)
                put("on", request.on)
            }
            is AddToPlaylist -> {
                put("type", "addToPlaylist")
                put("ref", request.ref)
                put("playlist", request.playlist.fields)
            }
            is Updates -> {
                put("type", "updates")
                if (request.fresh) put("fresh", true)
            }
            is Lyrics -> {
                put("type", "lyrics")
                put("ref", request.ref)
                if (request.ask.isNotEmpty()) putJsonArray("ask") { request.ask.forEach { add(it) } }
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
            OpenMusic -> put("type", "openMusic")
        }
    }.toString()

    companion object {
        /** The longest name the helper lists a handset under. */
        const val LONGEST_NAME = 60

        /** `name` cut to the longest the helper keeps, and never through the middle of a character. */
        internal fun shortened(name: String): String = name.trim().cutTo(LONGEST_NAME)
    }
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
) {
    /**
     * True when the helper says it does not know the request. A helper built before a request was
     * added answers so, in these words, and by them a handset tells that the helper it has found
     * is the older of the two. The helper's version does not say it.
     */
    val unknownRequest: Boolean get() = code == Errors.BAD_REQUEST && message.startsWith(UNKNOWN_REQUEST)

    /**
     * True when the helper says the request is not one it takes as it was written. To a search
     * for artists, or of the library for albums or artists, a helper built before Dec 24, 2026
     * answers so: it searches for songs and albums, and the library for songs. The app sends no
     * other search that a helper refuses so.
     */
    val badRequest: Boolean get() = code == Errors.BAD_REQUEST

    companion object {
        /** How the helper begins when it refuses a request it does not know, by the protocol. */
        const val UNKNOWN_REQUEST = "The helper does not know the request"
    }
}

object Errors {
    const val UNAUTHORIZED = "unauthorized"
    const val UNSUPPORTED_PROTOCOL = "unsupportedProtocol"
    const val BAD_REQUEST = "badRequest"
    const val MUSIC_NOT_RUNNING = "musicNotRunning"

    /** For `openMusic`: macOS did not open Music, and the words say so. */
    const val MUSIC_NOT_OPENED = "musicNotOpened"
    const val MUSIC_REFUSED = "musicRefused"
    const val MUSIC_TIMEOUT = "musicTimeout"
    const val MUSIC_VOLUME_ZERO = "musicVolumeZero"
    const val MUSIC_NOT_RESPONDING = "musicNotResponding"
    const val SEARCH_UNAVAILABLE = "searchUnavailable"
    const val SEARCH_LIMITED = "searchLimited"
    const val NOT_STREAMABLE = "notStreamable"
    const val WRONG_TRACK = "wrongTrack"

    /** For `addToPlaylist`: Music has not added the track. The playlist has it already, is gone, or is one Music fills, or Music would not. The words say which. */
    const val NOT_ADDED = "notAdded"

    /**
     * For `addToPlaylist`: Music was told to add the track, and the helper could not see that the
     * playlist has it. The words say why. It may have been added all the same, so the playlists are
     * read again: [AddWatch]. Every helper after 0.3.18 looks for the track before it says that it
     * is there.
     */
    const val NOT_CONFIRMED = "notConfirmed"
    const val PLAY_FAILED = "playFailed"
    const val REPLACED = "replaced"

    /** For a station: Music was handed its link and goes on with what it was playing, as it does when that station is on already. It is the `reason` of a `failed` stage, and no fault of anybody's. Helper 0.3.5 says `playFailed` there. */
    const val MUSIC_WENT_ON = "musicWentOn"
    const val VOLUME_LOCKED = "volumeLocked"
    const val TOO_MANY_HANDSETS = "tooManyHandsets"

    /**
     * For `hello` and `pair`: the helper cannot read its list of the paired remotes just now, or
     * cannot write it. It says nothing against this remote, whose pairing stands. So the session
     * goes on trying, as it does after every refusal of a `hello` but [UNAUTHORIZED] and
     * [UNSUPPORTED_PROTOCOL].
     */
    const val HANDSETS_UNAVAILABLE = "handsetsUnavailable"

    /** For `home`: Home is not turned on at the Mac, or macOS has not let the helper use Apple Music. Nothing was sent to Apple. */
    const val HOME_NOT_ALLOWED = "homeNotAllowed"

    /** For `home`: there is no Home to give, and the words say why. */
    const val HOME_UNAVAILABLE = "homeUnavailable"

    /** For `upNext`: Music did not say what plays next, or this helper has no way to ask it. */
    const val UP_NEXT_UNAVAILABLE = "upNextUnavailable"

    /** For `upNext`: Music says what plays next to the remotes it knows, and the helper is none of them yet. A passcode mends it: [PasscodeWatch]. */
    const val MUSIC_NOT_PAIRED = "musicNotPaired"

    /** For `lyrics`: the words would come from a service on the web, and the request did not say that it may be asked. Nothing was sent. */
    const val LYRICS_NOT_ALLOWED = "lyricsNotAllowed"

    /** For `lyrics`: the service gave no answer, or is left alone for a while. `retryAfter` says for how long, where that is known. */
    const val LYRICS_UNAVAILABLE = "lyricsUnavailable"

    /** For `updates`: the check for updates is turned off at the Mac, and nobody was asked anything. */
    const val UPDATES_OFF = "updatesOff"

    /** For `updates`: the releases could not be looked at, and the words say why. */
    const val UPDATES_UNAVAILABLE = "updatesUnavailable"
}

enum class PlayStage { Opening, Starting, Skipping, Playing, Failed }

/** One stage of a play sequence, as the helper reports it while it happens. */
data class PlayEvent(
    /** The `id` of the `play` request this belongs to. */
    val request: Int,
    val stage: PlayStage,
    /** With `Skipping`: the track this skip goes to and the chosen one, each by its place on the album. */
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

        /**
         * The commit the helper was built from, in the reply to `hello`: the first seven characters
         * of the commit's name, with `-dirty` after them when the files had been changed. A helper
         * says it only when its build wrote it down. One made before the evening of Dec 23, 2026
         * does not, and neither does one that the build script did not make. It is one word of
         * forty characters at the most: the helper gives no other, and no other is kept.
         */
        val commit: String?
            get() = fields.text("commit")?.takeIf { word ->
                word.length in 1..MOST_OF_A_COMMIT && word.none { it.isWhitespace() || it.isISOControl() }
            }

        /** The token for this handset, in the reply to `pair`. */
        val token: String? get() = fields.text("token")

        /** What the Mac's list calls this handset by, in the reply to `pair`: eight hexadecimal digits. */
        val handset: String? get() = fields.text("handset")

        /** The picture in the reply to `artwork`, still in base64. */
        val artworkData: String? get() = fields.text("data")
        val artworkMime: String? get() = fields.text("mime")

        /** What a `search` found. An empty list is a search that found nothing, and null a reply with no list. */
        val results: List<Entry>? get() = Entry.list(fields, "results")

        /**
         * True where a `search` of Apple Music for songs or for albums looked for the explicit ones
         * as well, which Apple's public search leaves out. An older helper does not look for them,
         * and a newer one does not say so of a search in which it could not.
         */
        val originals: Boolean get() = fields.flag("originals") == true

        /**
         * Beside the results of a `search` that has no [originals]: how many seconds later the same
         * search may have them. Null from an older helper, and wherever there is nothing to wait for.
         */
        val retryAfter: Int? get() = fields.whole("retryAfter")

        /** The listener's own playlists, in the reply to `playlists`. */
        val playlists: List<Entry>? get() = Entry.list(fields, "playlists")

        /** The album and its tracks, in the reply to `album`. */
        val album: AlbumListing? get() = fields.part("album")?.let(AlbumListing::read)

        /** An artist of Apple Music's catalog and its albums, in the reply to `artist`. */
        val artist: ArtistListing? get() = fields.part("artist")?.let(ArtistListing::read)

        /** Some lines of one list of the library, in the reply to `library`. */
        val library: LibraryPage? get() = fields.part("library")?.let(LibraryPage::read)

        /** A playlist and some of its tracks, in the reply to `playlist`. */
        val playlist: PlaylistListing? get() = fields.part("playlist")?.let(PlaylistListing::read)

        /** Apple Music's Home in its sections, in the reply to `home`. */
        val home: HomeListing? get() = fields.part("home")?.let(HomeListing::read)

        /** What comes after the playing track, in the reply to `upNext`. */
        val upNext: UpNextListing? get() = fields.part("upNext")?.let(UpNextListing::read)

        /** How it stands with the passcode to be typed in Music, in the reply to `musicPairing`. */
        val passcode: Passcode? get() = fields.part("musicPairing")?.let(Passcode::read)

        /** The words of a track, in the reply to `lyrics`. With no lines none are known for it. Null is a reply with no list. */
        val lyrics: Lyrics? get() = fields.part("lyrics")?.let(Lyrics::read)

        /** Which helper and which app are released, in the reply to `updates`. */
        val releases: Releases? get() = fields.part("updates")?.let(Releases::read)

        /**
         * True in the reply to `addToPlaylist` when Music put the track in the library as well: a
         * track of Apple Music that was not there, which Music adds to no playlist from outside.
         */
        val addedToLibrary: Boolean get() = fields.flag("addedToLibrary") == true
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
