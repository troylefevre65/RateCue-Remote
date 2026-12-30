// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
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
import org.ratecue.remote.core.TypedCode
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
import kotlin.math.ceil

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

    /**
     * What the person at the Mac is shown when a pairing is opened. The `digits` are what is typed.
     * The first six of them are the `code`, which is all that an older app takes. It then shows the
     * `check` number.
     */
    class Pairing(val digits: String, val code: String, val secret: String, val check: String)

    private class Window(val code: String, val secret: String, val opened: Long) {
        var wrongTries = 0
        var used = false

        fun isOpen(now: Long) = !used && wrongTries < MOST_WRONG_TRIES && now - opened < PAIRING_LASTS
    }

    private class Client(val socket: WebSocket) {
        var handset: Handset? = null

        /** When each of its last requests came, on a clock that never jumps, for the most a connection may send. */
        val came = ArrayDeque<Long>()
    }

    /** What a handset handed back to be played or listed, read as the helper reads it. */
    private sealed class Chosen {
        class OfTheCatalog(val albumId: Int, val trackId: Int?) : Chosen()
        class OfTheLibrary(val persistentId: String) : Chosen()
        class Playlist(val persistentId: String) : Chosen()

        /** One track of a playlist, with its place in the playlist counted from 1. */
        class PlaylistTrack(val playlistId: String, val trackId: String, val index: Int) : Chosen()

        /** An artist, an album, a genre or a composer of the library. It is listed, and not played. */
        class PartOfTheLibrary(val scope: Index.Scope) : Chosen()

        /** A station, by Apple Music's name for it: one kept at the Mac, or one of Home's. */
        class Station(val id: String) : Chosen()
    }

    /** One play sequence under way: who asked for it, and in which request. */
    private class Run(val client: Client, val request: Int)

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

    /**
     * How long each step of a play sequence takes, in milliseconds: the album's page opening, Music
     * starting, each skip, and the position beginning to move. On the Hi-Fi Mac a step took a
     * second or two.
     */
    @Volatile
    var pace = 900L

    /** False while Apple's search service does not answer, which a search of the catalog and an album's listing then say. */
    @Volatile
    var searchAnswers = true

    /**
     * False to answer as a helper built before the library's lists: `library` and `playlist` are
     * then requests it does not know. The helper's version does not say which it is.
     */
    @Volatile
    var knowsTheLists = true

    /**
     * False to answer as a helper built before Play next: `playNext` is then a request it does
     * not know. The helper on the Hi-Fi Mac was such a one on Dec 22, 2026, when the app first
     * asked for it.
     */
    @Volatile
    var knowsPlayNext = true

    /**
     * False to answer as a helper built before Shuffle: `playShuffled` and `shuffle` are then
     * requests it does not know, and its state does not say how Music's shuffle stands. The helper
     * on the Hi-Fi Mac was such a one on Dec 22, 2026, when the app got its Shuffle button.
     */
    @Volatile
    var knowsShuffle = true

    /**
     * False to answer as a helper built before Dec 23, 2026, when the helper came to look at
     * Music's repeat: `repeat` is then a request it does not know, its state does not say how the
     * repeat stands, and a choice leaves a repeat of one track as it is. So a playlist chosen from
     * a handset plays its first track without end, as the owner heard on Dec 22.
     */
    @Volatile
    var knowsRepeat = true

    /**
     * False to answer as a helper built before Dec 24, 2026: a search for artists and a search of
     * the library for albums or artists are then bad requests, `artist` is a request it does not
     * know, and a list of the library comes without `letters`.
     */
    @Volatile
    var knowsArtists = true

    /**
     * False to answer as a helper built before the covers of a list's lines, later on Dec 24, 2026:
     * a line of the catalog then names no cover, and `artwork` has no picture for such a name.
     */
    @Volatile
    var knowsCovers = true

    /**
     * False to answer as a helper up to 0.3.13: a search of the catalog leaves out what is explicit,
     * as Apple's public search does, and no line says which edition it is.
     */
    @Volatile
    var knowsEditions = true

    /**
     * False while the helper cannot ask for the artists' lists, which have what Apple's public
     * search leaves out, as with too many searches in a minute. A search is then without the
     * originals. Its answer does not say that they were looked for, and gives three seconds as the
     * time after which it may have them, again and again.
     */
    @Volatile
    var findsOriginals = true

    /** When the artists' lists are there, by the stand-in's clock. A search before then is without the originals too, and its answer says how long that still is. */
    @Volatile
    private var originalsFrom = 0L

    /** Has the artists' lists come so many seconds from now. */
    fun originalsLate(seconds: Int) {
        findsOriginals = true
        originalsFrom = tick() + seconds * 1_000L
    }

    /**
     * False to answer as a helper that names a cover in Up Next for a track of an album it has
     * looked up, and for no other line. One that has it names a cover for every line with an
     * artist and an album: by their words where it does not know the album's number, and it looks
     * for that cover when it is asked for it. The app's side proposed it on Dec 26, 2026, when the
     * owner had asked for the covers of that list.
     */
    @Volatile
    var namesEveryCover = true

    /** False to answer as a helper up to 0.3.13, whose state does not have what Music turns the track to by itself. */
    @Volatile
    var passesTheLevelOn = true

    /** False to answer as a helper up to 0.3.14, whose state does not have whether the device has the track's format. */
    @Volatile
    var passesTheMatchOn = true

    /** False to answer as a helper up to 0.3.17, whose state does not have how the track was mastered. */
    @Volatile
    var passesTheMasterOn = true

    /**
     * False to answer as a helper that does not say that a station plays. One that does knows of a
     * station that a remote had it begin, until something else is chosen, and of none that was
     * begun at the Mac.
     */
    @Volatile
    var tellsOfStations = true

    /** False to answer as a helper up to 0.3.18, which has no lyrics. */
    @Volatile
    var knowsLyrics = true

    /** What the made-up service has for a track that it is asked about. */
    enum class Words {
        /** Lines with a time each. */
        Timed,

        /** Lines without times. */
        Plain,

        /** It has no words for the track. */
        None,

        /** It says that nothing is sung in the track. */
        Unsung,

        /** It does not answer, and the helper leaves it alone for [leftAloneFor] seconds. */
        Down,

        /** There is no such service: a helper that has nobody to ask. */
        Nobody,
    }

    @Volatile
    var words = Words.Timed

    /** How long the service is left alone after it did not answer, in seconds. */
    @Volatile
    var leftAloneFor = 10

    /** How long the service takes to answer, in milliseconds. */
    @Volatile
    var wordsTake = WORDS_TAKE

    /**
     * What the service said of the tracks it was asked about, by title, artist, album and length.
     * Every remote is given it, whether it says that the service may be asked or not.
     */
    private val sung = LinkedHashMap<List<Any?>, JsonObject>()

    /** The requests that wait for the service, by the same four. The first of them had it asked, for all of them. */
    private val waitForWords = HashMap<List<Any?>, MutableList<Pair<Client, Int>>>()

    /** Until when the service is left alone, in the time of [tick]. */
    private var wordsLeftAloneUntil = 0L

    /** How often the service was asked. */
    @Volatile
    var lookups = 0
        private set

    /** Forgets what the service said, as a helper that was started anew. */
    fun forgetWords() = ask {
        sung.clear()
        wordsLeftAloneUntil = 0L
    }

    /**
     * False to answer as a helper up to 0.3.16, which says nothing of a Music that came to a track
     * and does not play it, and sends it a play as to any other. A later one says so in its state,
     * and a play or a skip from a remote goes past that track.
     */
    @Volatile
    var goesPast = true

    /**
     * True to go past such a track with nobody asking, as a helper from 0.3.17 on does after five
     * seconds where RateCue says that Music paused for an error. This one leaves it to the person
     * at the app unless it is told to.
     */
    @Volatile
    var goesOnByItself = false

    /** How long it takes, in milliseconds, until that begins, and until a going past that did not help is given up. The helper's own takes 16 seconds at the most. */
    @Volatile
    var goingPastTakes = 4_000L

    /** How long the state says that Music went on by itself, in milliseconds. */
    @Volatile
    var wentOnLasts = 20_000L

    /** False while Music does not play the track after such a one either. */
    private var goingPastHelps = true

    /** Music came to a track and does not play it, and nothing was done about that yet. */
    private var standsStill = false

    /** The state says that Music went on by itself. */
    private var wentOn = false

    /** False while Apple's image host gives no cover: a line names its cover as before, and `artwork` has no picture for the name. */
    @Volatile
    var hostGivesCovers = true

    /**
     * False to answer as a helper built before the star, later still on Dec 24, 2026: its state
     * does not say whether the track is a favorite, and `favorite` is a request it does not know.
     */
    @Volatile
    var knowsStar = true

    /**
     * False to answer as a helper built before Add to playlist, on the evening of Dec 24, 2026:
     * no line of `playlists` says that it takes a track, and `addToPlaylist` is a request it does
     * not know.
     */
    @Volatile
    var knowsAdding = true

    /**
     * False to answer as a helper built before the check for updates, later on the evening of
     * Dec 24, 2026: `updates` is then a request it does not know.
     */
    @Volatile
    var knowsUpdates = true

    /**
     * False to answer as a helper built before Dec 25, 2026, which plays no station: a station of
     * Home has no reference, none is kept at the Mac, and a `play` that names one is refused.
     */
    @Volatile
    var knowsStations = true

    /**
     * True when a station is kept at the Mac for the remotes. The helper then puts a section of
     * its own before Apple Music's, and gives it alone, with a note of why, where Apple Music's
     * part is missing. The person at the Mac keeps one there. A helper begins with none.
     */
    @Volatile
    var stationsKept = false

    /** The station this Music is on, by its name, while what it lined up for it is still there. */
    private var stationOn: String? = null

    /** How long the helper waits for Music to change what it plays after a station's link, in milliseconds: 15 seconds, as the helper has it. */
    @Volatile
    var stationWait = 15_000L

    /**
     * False to answer as helper 0.3.5, the first with stations, which ends a tap on the station
     * that is on already with `playFailed`, as it ends every other failure. Since 0.3.6 that
     * ending has the reason `musicWentOn`.
     */
    @Volatile
    var saysMusicWentOn = true

    /**
     * False to answer as a helper built before Up Next, as every helper released until the
     * afternoon of Dec 25, 2026 is: `upNext` is then a request it does not know.
     */
    @Volatile
    var knowsUpNext = true

    /**
     * False to answer as the helpers up to 0.3.11, which say that a shuffle or a repeat is done
     * when Music let it go by. A later one asks Music how the setting stands, and refuses it in
     * words.
     */
    @Volatile
    var saysWhatGoesBy = true

    /**
     * False to answer as a helper built before Dec 26, 2026, which skips to a track of an album
     * however far down it is, and plays a track further down a playlist by itself. A later one
     * has Music go straight to the track, by Music's own service for remotes. That takes a Music
     * that knows the helper as one of them, as Up Next does.
     */
    @Volatile
    var goesStraight = true

    /**
     * False to answer as a helper built before the evening of Dec 26, 2026, which never opens
     * Music: `openMusic` is then a request it does not know, and its state says nothing of it.
     */
    @Volatile
    var opensMusic = true

    /** False when macOS does not open Music for the helper. */
    @Volatile
    var macOpensMusic = true

    /**
     * How long Music takes to be there once a handset has it opened, and how long it then answers
     * nothing, in milliseconds. One on the Hi-Fi Mac answered nothing for 66 seconds.
     */
    @Volatile
    var openingTakes = 1_500L

    @Volatile
    var startingTakes = 0L

    /** True while Music is being opened for a handset. A second request meanwhile opens nothing twice. */
    private var isOpening = false

    /** True where this helper has a way to go straight to a track. */
    private val hasTheWay: Boolean get() = goesStraight && upNext == UpNext.Music

    /** How long the helper asks Music for a setting it was sent, in milliseconds. */
    @Volatile
    var settingWait = 1_000L

    /**
     * False while the helper cannot read its list of the paired remotes. It then lets none in and
     * says why under a name of its own: "unauthorized" would tell a remote that it was removed.
     * Each time one asks, the helper tries again. No pairing can be opened at the Mac meanwhile,
     * so a new remote is told what it is told wherever none is open.
     */
    @Volatile
    var readsItsList = true

    /** False while the helper cannot write that list, as on a full disk. A remote is then not paired, and is told so, and the pairing is over. */
    @Volatile
    var writesItsList = true

    /**
     * The helpers there have been, in the order they were built, by the words the command `helper`
     * takes. Each has what the ones before it have and one thing more, and the last has everything.
     */
    enum class Built(val word: String) {
        /** Without the library's lists. */
        Older("older"),

        /** With the lists, as it was on the Hi-Fi Mac until the evening of Dec 22, 2026. */
        Lists("lists"),

        /** With Shuffle, which is in Music's scripting and Play next is not. So a helper may well have the one before the other. */
        Shuffles("shuffles"),

        /** With Play next, as it was on the Hi-Fi Mac from that evening. */
        Next("next"),

        /** With Home. */
        Home("home"),

        /** Looks at Music's repeat, and came to say its commit a few hours later: both on Dec 23, 2026. */
        Newer("newer"),

        /** Of Dec 24, 2026: finds artists, searches the library for albums and artists, and says where each letter begins. */
        Artists("artists"),

        /** Of later that day: a line of the catalog names its cover, and the cover comes by that name. */
        Covers("covers"),

        /** Of later still: its state says whether the track is a favorite, and `favorite` sets the mark. */
        Star("star"),

        /** Of that evening: its playlists say which take a track, and `addToPlaylist` adds the one that plays. */
        Adds("adds"),

        /** Of later that evening: says which helper and which app are released. */
        Updates("updates"),

        /** 0.3.5, of Dec 25, 2026: plays a station, and gives the stations kept at the Mac before Apple Music's Home. */
        Stations("stations"),

        /** 0.3.6 and 0.3.7, of later that day: a tap on the station that is on already ends with a reason of its own. */
        OnAlready("onalready"),

        /** 0.3.8 to 0.3.11, of that afternoon and evening: with Up Next. */
        UpNext("upnext"),

        /** Says in words that Music let a shuffle or a repeat go by. None was released with it when this was written. */
        GoesBy("goesby"),

        /** Goes straight to a chosen track, and has a playlist go on after it. None was released with it either. */
        Straight("straight"),

        /** 0.3.13, of Dec 26, 2026: opens Music when a handset asks for it. */
        Opens("opens"),

        /**
         * Finds the explicit songs that Apple's public search leaves out, and says of a song and of
         * an album which edition it is. No release stands between it and 0.3.14.
         */
        Editions("editions"),

        /** Names a cover for every line of Up Next. No release stands between it and 0.3.14 either. */
        EveryLine("everyline"),

        /** 0.3.14, of the evening of Dec 26, 2026: passes on what Music turns the track to by itself, as RateCue reads it. */
        Levels("levels"),

        /** 0.3.15 and 0.3.16, of the night to Dec 27, 2026: passes on whether the device has the track's format, in RateCue's words. */
        Matches("matches"),

        /** 0.3.17, of the afternoon of Dec 27, 2026: says that Music came to a track and does not play it, and goes past that track at a play or a skip. */
        GoesPast("goespast"),

        /** Passes on how the track was mastered, as RateCue reads it in Music's log. None was released with it when this was written. */
        Masters("masters"),

        /** 0.3.18, of the evening of Dec 27, 2026: says that a station plays, where a remote had it begin one. */
        TellsOfStations("tellsofstations"),

        /** Has the words of the track that plays. None was released with it when this was written. */
        Lyrics("lyrics"),
    }

    /** Answers from now on as that helper did. */
    fun answerAs(built: Built) {
        knowsTheLists = built >= Built.Lists
        knowsShuffle = built >= Built.Shuffles
        knowsPlayNext = built >= Built.Next
        home = if (built >= Built.Home) Home.Given else Home.Unknown
        knowsRepeat = built >= Built.Newer
        commit = if (built >= Built.Newer) COMMIT else null
        knowsArtists = built >= Built.Artists
        knowsCovers = built >= Built.Covers
        knowsStar = built >= Built.Star
        knowsAdding = built >= Built.Adds
        knowsUpdates = built >= Built.Updates
        knowsStations = built >= Built.Stations
        saysMusicWentOn = built >= Built.OnAlready
        knowsUpNext = built >= Built.UpNext
        saysWhatGoesBy = built >= Built.GoesBy
        goesStraight = built >= Built.Straight
        opensMusic = built >= Built.Opens
        knowsEditions = built >= Built.Editions
        namesEveryCover = built >= Built.EveryLine
        passesTheLevelOn = built >= Built.Levels
        passesTheMatchOn = built >= Built.Matches
        goesPast = built >= Built.GoesPast
        passesTheMasterOn = built >= Built.Masters
        tellsOfStations = built >= Built.TellsOfStations
        knowsLyrics = built >= Built.Lyrics
        // It has none of the answers that the one before it kept.
        ask { forgetWhatWasLookedUp() }
    }

    private fun forgetWhatWasLookedUp() {
        kept.clear()
        namedByWords.clear()
        foundByWords.clear()
        namedByNumber.clear()
        foundByNumber.clear()
        sung.clear()
        wordsLeftAloneUntil = 0L
    }

    /** Where a helper that has Up Next takes it from. */
    enum class UpNext {
        /** Music's own list. */
        Music,

        /** The helper's account of what it had Music line up: what a person at the Mac changed, and what Music picks by itself, is not in it. */
        Account,

        /** Nowhere: Music did not say, and the helper says so. */
        Refused,

        /** Nowhere yet: Music does not know the helper as one of its remotes. A passcode typed in Music mends it. */
        Unpaired,
    }

    @Volatile
    var upNext = UpNext.Music

    /**
     * How long Music goes on giving the list it had after a track was put next, in milliseconds.
     * The Hi-Fi Mac's session read from Music's log on Dec 25, 2026 that Music has the track in its
     * order some 600 ms after the press, and that the answer to `playNext` can come before that.
     */
    @Volatile
    var listLags = 0L

    /** The passcode that is to be typed in the made-up Music, and until when it counts, by the clock. */
    private class ForMusic(val digits: String, val until: Long) {
        var wrong = 0
    }

    private var forMusic: ForMusic? = null

    /** True when Music took the helper by the passcode made last. */
    private var musicTookIt = false

    /** How long such a passcode counts, in milliseconds: five minutes, as the helper has it. */
    @Volatile
    var passcodeLasts = 300_000L

    /** The track that was put next last, and until when Music's list is without it, by the clock. */
    private var notListed: Pair<World.Song, Long>? = null

    /** What the check for updates finds, or why it finds nothing. */
    enum class Updates {
        /** The helper that answers is the newest released, and no app is released. */
        None,

        /** A helper with a later version is released, and no app. */
        Helper,

        /** An app is released, later than any the app's builds say they are, and no newer helper. */
        App,

        /** Both. */
        Both,

        /** The check is turned off at the Mac. Nothing is looked at. */
        Off,

        /** The place the releases are published at does not answer. */
        Down,

        /** That place was asked too often, and says when to ask again. */
        Limited,
    }

    @Volatile
    var updates = Updates.None

    /** The app that is released, where one is: its version and its commit. */
    @Volatile
    var releasedApp = LATER_APP to LATER_APP_COMMIT

    /** When the releases were last looked at. What was found then answers until a handset asks to look now. */
    private var lookedAt: java.time.Instant? = null

    /**
     * How long Music takes to make a mark after the helper has answered `favorite`, in
     * milliseconds. Nothing for a track of the library. For a track of the catalog that is not in
     * the library, Music first adds the track: on Dec 24, 2026 the state said the mark four and a
     * half seconds after the helper's answer. The state says the old mark until then.
     */
    @Volatile
    var starTakes = 0L

    /**
     * How long Apple's search service takes to find the cover of one album by its words, in
     * milliseconds. The helper looks for one after the other. A test sets it shorter.
     */
    @Volatile
    var coverTakes = COVER_TAKES

    /** When the last of the covers asked for by their words has been looked for. */
    private var coversLooked = 0L

    /**
     * How long Music takes to have a track of Apple Music in the library after it was asked to
     * put it there, in milliseconds. `addToPlaylist` waits for it, since Music adds no track to a
     * playlist from outside the library, and gives up after [LIBRARY_WITHIN].
     */
    @Volatile
    var libraryTakes = LIBRARY_TAKES

    /** How long the helper waits for Music to have the track in the library. A test sets it shorter. */
    @Volatile
    var libraryWithin = LIBRARY_WITHIN

    /**
     * How long Music takes to have a track in a playlist after it was told to add it, in
     * milliseconds. It had one there at once each time it was looked at. The helper looks for the
     * track for [playlistWithin] before it says that it is there.
     */
    @Volatile
    var playlistTakes = 0L

    /** How long the helper looks for a track in the playlist that Music was told to add it to. A test sets it shorter. */
    @Volatile
    var playlistWithin = PLAYLIST_WITHIN

    /**
     * What the helper says of a track to put next while macOS keeps it from Music's window, where
     * that is done: [WINDOW_SHUT] or [WINDOW_WITHHELD]. Null while it may use the window.
     */
    @Volatile
    var windowRefusal: String? = null

    /**
     * The most requests one connection may send in two seconds, as the helper has it. A test that
     * asks faster than a handset does sets it higher.
     */
    @Volatile
    var mostRequests = MOST_REQUESTS

    /** The most connections at once, as the helper has it since 0.3.11. It had eight before. A test sets it lower. */
    @Volatile
    var mostConnections = MOST_CONNECTIONS

    /**
     * The commit this helper says it was built from, in its answer to `hello`. Null to answer as a
     * helper whose build does not say: one made before the evening of Dec 23, 2026, as the one on
     * the Hi-Fi Mac then was, or one that the build script did not make. It is said at `hello` and
     * at no other time, so a handset that is connected keeps what it was told until it connects
     * again.
     */
    @Volatile
    var commit: String? = COMMIT

    /**
     * How `home` is answered. The helper has the request since Dec 23, 2026, and the codes and the
     * words here are its own. A helper begins with Home turned off at the Mac. The stand-in begins
     * with it given, as it begins with Music allowed, so that there is something to see.
     */
    enum class Home {
        /** Home is given as the helper gives it: the lines it plays, which are albums of the catalog. */
        Given,

        /** Home is given with the lines the helper does not play as well, which have no reference: as by a helper set to name them. */
        Named,

        /** As a helper built before Home: `home` is a request it does not know. */
        Unknown,

        /** Home is not turned on at the Mac, as every helper begins. */
        Off,

        /** Home is turned on, and macOS has not let the helper use Apple Music. */
        NotAllowed,

        /** Apple does not know the helper: the one who released it has not registered it with Apple for Apple Music. */
        NotKnownToApple,

        /** Apple Music does not answer the helper. */
        NoAnswer,

        /** Apple Music has nothing for Home that the helper plays. */
        Empty,
    }

    @Volatile
    var home = Home.Given

    /**
     * How long what was read of the library, or of a playlist, answers before Music is asked again,
     * in milliseconds, and the same for a request that asks for a fresh reading. The helper's
     * figures are a minute and five seconds.
     */
    @Volatile
    var listsKeptFor = 60_000L

    @Volatile
    var freshAfter = 5_000L

    private val world = World(clock)
    private val thread = Executors.newSingleThreadScheduledExecutor { work ->
        Thread(work, "ratecue-remote-standin").apply { isDaemon = true }
    }

    /** What listens at the port. A helper that is put there anew has another. */
    @Volatile
    private var server = MockWebServer()
    private var everyInterface = false

    /** When a helper that was put there anew began to listen, in the time of [tick]. */
    @Volatile
    private var anewSince: Long? = null
    private val clients = LinkedHashMap<WebSocket, Client>()
    private val handsets = ArrayList(handsets)
    private var window: Window? = null
    private var lastSaid: JsonObject? = null
    private val random = SecureRandom()

    /** The play sequence under way, if there is one. A new choice or a transport command ends it. */
    private var sequence: Run? = null

    /** When each search that went out to the service was made, for the helper's limit of 20 a minute. */
    private val searched = ArrayDeque<Long>()

    /** Until when every search is told to wait, when a person at the stand-in has asked for that. */
    private var limitedUntil = 0L

    /** The answers kept for five minutes, as the helper keeps them, by what was asked. */
    private val kept = LinkedHashMap<String, kotlin.Pair<Long, JsonElement>>()

    /** The listener's library, as Music has it now. A person at the stand-in may add to it. */
    private var library: List<Shelf.Owned> = Shelf.library

    /** What was last read of the library, with when: the helper lists from memory, and not from Music each time. */
    private var readLibrary: kotlin.Pair<Long, Index>? = null

    /** The playlists last read, each with when. The helper keeps the eight last asked for. */
    private val readPlaylists = LinkedHashMap<String, kotlin.Pair<Long, Shelf.Playlist>>()

    /** The covers named by an artist and an album, for the lines of Up Next given since this helper was started. */
    private val namedByWords = HashMap<String, kotlin.Pair<String, String>>()

    /** Those of them that the search service was asked for: true where it has the album, and false where it does not. */
    private val foundByWords = HashMap<String, Boolean>()

    /** The covers named by the numbers that albums of the library have in Apple's store, each with the artist and the album. */
    private val namedByNumber = HashMap<Int, kotlin.Pair<String, String>>()

    /** Those of them that the search service was asked for. */
    private val foundByNumber = HashSet<Int>()

    /** The port, once started. */
    val port: Int get() = server.port

    /**
     * Starts listening and returns the port. Port 0 lets the system choose one. Unless
     * `everyInterface`, only this computer can connect.
     */
    fun start(port: Int = 0, everyInterface: Boolean = false): Int {
        this.everyInterface = everyInterface
        listen(port)
        thread.scheduleWithFixedDelay({ guarded { if (old == 0 && clients.values.any { it.handset != null }) announce() } }, 500, 500, TimeUnit.MILLISECONDS)
        return server.port
    }

    private fun listen(port: Int) {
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
    }

    /** Tells every handset the helper is going, and stops listening. */
    fun stop() {
        try {
            sayGoodbye()
        } catch (_: Exception) {
            // The thread has gone already: there is nobody left to tell.
        }
        thread.shutdownNow()
        server.close()
    }

    private fun sayGoodbye() {
        ask {
            val bye = buildJsonObject {
                put("type", "bye")
                put("reason", "stopping")
            }.toString()
            for (client in clients.values) if (client.handset != null) client.socket.send(bye)
            for (client in clients.values) client.socket.close(1001, null)
        }
        Thread.sleep(150)
    }

    /**
     * Has the helper put on the Mac anew, as an update does it: it says goodbye, for so many
     * milliseconds nobody listens, and then one is there at the same port, with the same
     * certificate and the same remotes. On the Hi-Fi Mac that took one or two seconds. Music and
     * RateCue go on meanwhile. What the one before had looked up, and what it was in the middle of,
     * is gone with it. This comes back once the new one listens.
     *
     * One that `falls` says no goodbye, and its connections are gone with it. That is how a helper
     * goes that falls over, and one that macOS ends in the middle of a choice: told to stop, a real
     * one finishes the choice first, and macOS waits five seconds for it.
     */
    fun replace(away: Long = AWAY, falls: Boolean = false) {
        val port = port
        if (!falls) sayGoodbye()
        server.close()
        ask {
            for (client in clients.values.toList()) left(client.socket)
            knowNothing()
            log("The helper has ${if (falls) "fallen" else "stopped"}. A new one is there in $away ms.")
        }
        Thread.sleep(away)
        server = MockWebServer()
        anewSince = tick()
        listen(port)
        ask { log("The new helper listens.") }
    }

    /** Forgets what a helper has in its mind alone: what it looked up, what it was asked, and what it was in the middle of. */
    private fun knowNothing() {
        forgetWhatWasLookedUp()
        waitForWords.clear()
        searched.clear()
        limitedUntil = 0L
        readLibrary = null
        readPlaylists.clear()
        lookedAt = null
        window = null
        forMusic = null
        stationOn = null
        sequence = null
        isOpening = false
        standsStill = false
        wentOn = false
        lastSaid = null
    }

    /**
     * Closes every connection and says nothing of why, as a remote has it when the home network
     * goes for a moment. The helper stays, and goes on with what it was asked for.
     */
    fun cut() = ask {
        log("Every connection is cut. What was asked for goes on.")
        for (client in clients.values) drop(client, after = 0)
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

    /**
     * Has one look at Music come to nothing, as one of the helper's now and then does: the state
     * comes without its track, and with it again after so many milliseconds.
     */
    fun failOneLook(lasts: Long) {
        change { musicAnswers = false }
        later(lasts) {
            world.musicAnswers = true
            announce()
        }
    }

    /**
     * Has Music come to the next track by itself and not play it, as after an error at Apple's end.
     * With `twice` Music does not play the one after it either. False where no track comes next.
     */
    fun haltMusic(twice: Boolean = false): Boolean = change {
        standsStill = halt()
        goingPastHelps = !twice
        if (standsStill && goesOnByItself) later(goingPastTakes) {
            if (world.halted) goPast()
            wentOn = world.player == World.Player.Playing
            announce()
            later(wentOnLasts) {
                wentOn = false
                announce()
            }
        }
        standsStill
    }

    /** Goes past a track that Music came to and does not play, and has the next one played. Null when that was sent. */
    private fun goPast(): World.Refusal? {
        // Music does not start with its volume at 0, and is left where it is.
        if (world.volume == 0) return world.transport("play", null)
        standsStill = false
        if (goingPastHelps) {
            world.transport("next", null)?.let { return it }
            // A Music that has no track any more is sent nothing.
            standsStill = world.song == null
            log("Music did not play a track, and went on: ${if (standsStill) "none comes after it" else "it plays the next one"}.")
            return if (standsStill) null else world.transport("play", null)
        }
        goingPastHelps = true
        later(goingPastTakes) {
            if (world.halted) {
                standsStill = world.halt()
                log("Music did not play a track, and does not play the next one either.")
            }
            announce()
        }
        return null
    }

    /** The helper's words for a Music that does not play its next track, and whether that is over. Found elsewhere, there is nothing more to say of it. */
    private fun standstill(): Pair<String, Boolean>? {
        val words = when {
            !standsStill -> null
            world.halted -> DOES_NOT_PLAY
            world.player == World.Player.Stopped && world.song == null -> HAS_STOPPED
            else -> null
        }
        standsStill = words != null
        return if (words != null) words to false else (WENT_ON to true).takeIf { wentOn }
    }

    /**
     * Has the made-up library hold 720 tracks more, for lists longer than a page, or only what it
     * began with. With `inAll` the large one has that many tracks, all told.
     */
    fun largeLibrary(large: Boolean, inAll: Int = Shelf.library.size + Shelf.LARGE): Int = ask {
        library = if (large) Shelf.library + Shelf.large(inAll - Shelf.library.size) else Shelf.library
        log("The library has ${library.size} tracks now. A list read before is as it was until Music is asked again.")
        library.size
    }

    /** Adds one made-up track to the library, as a listener does in Music, and gives back its title. */
    fun addToLibrary(): String = ask {
        val number = library.count { it.album == "Just Added" } + 1
        val added = Shelf.Owned(
            (0x5A3C_91E0_0000_9000 + number).toString(16).uppercase().padStart(16, '0'), "New Arrival No. $number", "The Harbor Trio",
            "Just Added", 200.0 + number, 44_100, 16, trackNumber = number, year = 2026,
        )
        library = library + added
        log("\"${added.title}\" was added to the library. A list read before is as it was until Music is asked again.")
        added.title
    }

    /** Has every search of the catalog told to wait, for so many seconds from now, as the helper tells one that is over its limit. */
    fun limitSearches(seconds: Int) = ask {
        limitedUntil = tick() + seconds * 1_000L
    }

    /** Opens a pairing, replacing one that was open, as `ratecue-remote-helper pair` does. */
    fun openPairing(): Pairing = ask {
        val code = (random.nextInt(1_000_000)).toString().padStart(6, '0')
        val secret = hex(ByteArray(16).also(random::nextBytes))
        window = Window(code, secret, tick())
        log("A pairing was opened, for ${PAIRING_LASTS / 1000} seconds.")
        Pairing(TypedCode(code, fingerprint).digits, code, secret, fingerprint.checkNumber)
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
        log("The remote $id was removed.")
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
        if (clients.size >= mostConnections || strangers >= MOST_STRANGERS) {
            log("A connection was turned away for want of room: ${clients.size} are open, and $strangers of them have not said hello.")
            socket.close(1000, null)
            return
        }
        val client = Client(socket)
        clients[socket] = client
        // A connection that has not said a good hello within five seconds is closed.
        thread.schedule({ guarded { if (client.handset == null && clients[socket] === client) drop(client, after = 0) } }, HELLO_WITHIN, TimeUnit.MILLISECONDS)
    }

    private fun left(socket: WebSocket) {
        val client = clients.remove(socket) ?: return
        client.handset?.let { log("The remote \"${it.name}\" left. ${clients.values.count { one -> one.handset != null }} connected.") }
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
        // Forty requests in two seconds at most from one connection, as the helper has it. One that sends more is told so and closed.
        val now = System.nanoTime() / 1_000_000
        while (client.came.isNotEmpty() && now - client.came.first() >= 2_000) client.came.removeFirst()
        client.came.addLast(now)
        if (client.came.size > mostRequests) {
            log("A remote sent more than $mostRequests requests in two seconds, and its connection is closed.")
            fail(client, id, "badRequest", "More than $mostRequests requests in two seconds.")
            drop(client, after = 0)
            return
        }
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
        if (!readsItsList) {
            log("A remote was not let in: the list of remotes cannot be read.")
            refuse(client, id, "handsetsUnavailable", LIST_NOT_READ)
            return
        }
        val hash = sha256(token)
        val handset = handsets.firstOrNull { MessageDigest.isEqual(it.tokenHash.toByteArray(), hash.toByteArray()) }
        if (handset == null) {
            refuse(client, id, "unauthorized", "The helper does not know this remote.")
            return
        }
        if (protocol != Wire.VERSION) {
            refuse(client, id, "unsupportedProtocol", "The helper speaks protocol ${Wire.VERSION}.") {
                put("protocols", buildJsonArray { add(JsonPrimitive(Wire.VERSION)) })
            }
            return
        }
        client.handset = handset
        val back = anewSince?.let { tick() - it }?.takeIf { it < 60_000 }?.let { " It is back $it ms after the new helper." }.orEmpty()
        log("The remote \"${handset.name}\" said hello (${fields.text("app").orEmpty().take(40)}). ${clients.values.count { it.handset != null }} connected.$back")
        val state = state()
        lastSaid = state
        reply(client, id) {
            put("helper", VERSION)
            commit?.let { put("commit", it) }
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
        val open = window?.takeIf { it.isOpen(now) && readsItsList }
        val matches = open != null && (same(offered, open.secret) or same(offered, open.code))
        if (open == null || !matches) {
            if (open != null) {
                open.wrongTries += 1
                if (!open.isOpen(now)) log("The pairing was ended by wrong tries.")
            }
            log("A pairing was refused.")
            refuse(client, id, "unauthorized", "No pairing is open for this.")
            return
        }
        open.used = true
        if (handsets.size >= MOST_HANDSETS) {
            refuse(client, id, "tooManyHandsets", "The helper has $MOST_HANDSETS remotes paired already. Remove one at the Mac.")
            return
        }
        if (!writesItsList) {
            log("A remote was not paired: the list of remotes could not be written.")
            refuse(client, id, "handsetsUnavailable", LIST_NOT_WRITTEN)
            return
        }
        val token = hex(ByteArray(32).also(random::nextBytes))
        val hash = sha256(token)
        val cleaned = fields.text("name").orEmpty().filter { it != '\n' && it != '\r' }.trim().take(60)
        val handset = Handset(hash.substring(0, 8), cleaned.ifEmpty { "A remote" }, hash, clock())
        handsets.add(handset)
        handsetsChanged(handsets.toList())
        log("Paired the remote \"${handset.name}\" (${handset.id}).")
        reply(client, id) {
            put("token", token)
            put("helper", name)
            put("handset", handset.id)
        }
    }

    private fun handle(client: Client, id: Int, type: String, fields: JsonObject) {
        when (type) {
            "state" -> reply(client, id) { put("state", state()) }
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
                // A transport command ends a play sequence that is under way, as a new choice does.
                replace()
                // Where Music stands at a track that it does not play, a play is for the music to go on, and so is a skip.
                val isForAnother = goesPast && world.halted && action in listOf("play", "playpause", "next")
                val refusal = if (isForAnother) goPast() else world.transport(action, position)
                // Said in the log, with the volume below, so that the log has everything a handset
                // asked that changes what Music does. A trial then shows what the app sent, and
                // that it sent nothing: when a track ends by itself, for one.
                log("A remote asked for $action${position?.let { " to $it s" }.orEmpty()}${refusal?.let { ", and was refused: ${it.code}" }.orEmpty()}.")
                if (refusal != null) fail(client, id, refusal.code, refusal.message) else reply(client, id)
                announceLater()
            }
            "musicVolume" -> {
                val percent = fields.whole("percent")
                if (percent == null) {
                    fail(client, id, "badRequest", "musicVolume needs a percent.")
                    return
                }
                val refusal = world.setVolume(percent)
                log("A remote asked for Music's volume at $percent${refusal?.let { ", and was refused: ${it.code}" }.orEmpty()}.")
                if (refusal != null) fail(client, id, refusal.code, refusal.message) else reply(client, id)
                announceLater()
            }
            "artwork" -> {
                val size = fields.whole("size")
                val index = world.index
                val ref = fields.text("ref")
                if (ref == null || size == null || size < 1) {
                    fail(client, id, "badRequest", "artwork needs a ref and a size.")
                } else if (ref.startsWith(COVER)) {
                    // The cover of a line of a list, by the name the line gave. Music is asked nothing, and nothing need play.
                    val number = ref.removePrefix(COVER).toIntOrNull()
                    val album = number?.let(Shelf::album)
                    if (namesEveryCover && album == null && number != null && isNumbered(number)) {
                        coverByNumber(client, id, number, size)
                    } else if (!knowsCovers || !hostGivesCovers || album == null || album.albumId in Shelf.noCoverAtTheHost + Shelf.noCoverNamed) {
                        log("A remote asked for the cover $ref, and there is none to give.")
                        fail(client, id, "badRequest", "There is no picture for that.")
                    } else {
                        val side = size.coerceIn(32, Wire.LARGEST_ARTWORK)
                        log("A remote asked for the cover of \"${album.title}\" at $side pixels.")
                        val picture = Pictures.albumCover(album.albumId, album.title, album.artist, side)
                        reply(client, id) {
                            put("mime", "image/jpeg")
                            put("data", Base64.getEncoder().encodeToString(picture))
                        }
                    }
                } else if (namesEveryCover && ref.startsWith(WORDS)) {
                    // A helper that was started again reads Music's list once more to know whose the name is.
                    if (ref !in namedByWords) world.upNext().forEach { nameByWords(it.song.artist, it.song.album) }
                    if (ref in namedByWords) coverByWords(client, id, ref, size) else fail(client, id, "badRequest", "There is no picture for that.")
                } else if (index == null || fields.text("ref") != world.artworkRef() || !world.hasPictures) {
                    fail(client, id, "badRequest", "There is no picture for that.")
                } else {
                    // Music's picture for the track, which for one put next may be that of what played then.
                    val (place, song) = world.pictured() ?: (index to world.songs[index])
                    if (song !== world.songs[index]) log("A remote asked for the picture of \"${world.songs[index].title}\", and Music gave the one of \"${song.title}\".")
                    val side = minOf(size, Wire.LARGEST_ARTWORK)
                    log("A remote asked for the picture of the track that plays at $side pixels.")
                    val picture = Pictures.cover(place, song.title, song.album, side)
                    reply(client, id) {
                        put("mime", "image/jpeg")
                        put("data", Base64.getEncoder().encodeToString(picture))
                    }
                }
            }
            // What the person at the Mac does. A handset that asks is told so, and stays connected.
            "pairingOpen", "pairingState", "handsets", "forget" -> fail(client, id, "unauthorized", "That is done at the Mac.")
            "search" -> search(client, id, fields)
            "artist" -> if (knowsArtists) artist(client, id, fields) else fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
            "album" -> {
                val album = chosen(fields["album"]) as? Chosen.OfTheCatalog
                if (album == null) {
                    fail(client, id, "badRequest", "album needs the reference of a catalog album.")
                    return
                }
                later(lag) {
                    when (val found = lookUp(album.albumId)) {
                        is Looked.Found -> reply(client, id) { put("album", listing(found.album)) }
                        is Looked.Refused -> fail(client, id, found.refusal.code, found.refusal.message) { found.retryAfter?.let { put("retryAfter", it) } }
                    }
                }
            }
            // Home is Apple Music's to give, and not Music's: it is answered with Music closed too.
            "home" -> {
                // What is kept at the Mac takes nothing of Apple. It is given whatever Apple says, with why Apple's part is missing beside it.
                val own = ownSection()
                fun without(code: String, message: String, note: String = message) {
                    if (own == null) return fail(client, id, code, message)
                    log("Home was asked for: the station kept at the Mac alone, and a note of why Apple Music's part is missing.")
                    reply(client, id) {
                        put("home", buildJsonObject {
                            put("note", note)
                            put("sections", buildJsonArray { add(own) })
                        })
                    }
                }
                when (home) {
                    Home.Unknown -> fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    // What is not allowed is answered at once, and Apple is not asked.
                    Home.Off ->
                        without("homeNotAllowed", "Apple Music's Home is off at the Mac. A search needs none of it.")
                    Home.NotAllowed ->
                        without("homeNotAllowed", "macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music.")
                    Home.NotKnownToApple ->
                        // In the helper's code and words since the release of the evening of Dec 23, 2026. The ones before it answered homeUnavailable.
                        // The note has words of its own since Dec 25, 2026: the refusal's say that there is no Home at all.
                        later(lag) {
                            without(
                                "homeNotAllowed",
                                "Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac.",
                                note = "Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac.",
                            )
                        }
                    Home.NoAnswer -> later(lag) { without("homeUnavailable", "Apple Music did not answer.") }
                    Home.Given, Home.Named, Home.Empty -> {
                        val sections = when (home) {
                            Home.Empty -> emptyList()
                            Home.Named -> Shelf.home
                            // The lines the helper plays, and no section that is left with none.
                            else -> Shelf.home.mapNotNull { picked ->
                                picked.picks.filter { it.album != null || (knowsStations && it.station != null) }.takeIf { it.isNotEmpty() }
                                    ?.let { Shelf.Picked(picked.title, picked.reason, it) }
                            }
                        }
                        val kept = if (own == null) "" else " The station kept at the Mac comes before them."
                        log("Home was asked for: ${sections.size} sections, ${sections.sumOf { it.picks.size }} lines.$kept")
                        later(lag) {
                            reply(client, id) {
                                put("home", buildJsonObject {
                                    put("sections", buildJsonArray {
                                        own?.let { add(it) }
                                        for (one in sections) add(section(one))
                                    })
                                })
                            }
                        }
                    }
                }
            }
            "playlists" -> {
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                } else {
                    reply(client, id) { put("playlists", buildJsonArray { for (one in world.playlists()) add(line(one)) }) }
                }
            }
            "library", "playlist" -> when {
                // A helper built before these two requests does not know them, and says so in these words.
                !knowsTheLists -> fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                type == "library" -> library(client, id, fields)
                else -> playlist(client, id, fields)
            }
            "play" -> {
                val item = chosen(fields["item"])
                if (item == null) {
                    fail(client, id, "badRequest", "play needs an item from a result.")
                    return
                }
                if (item is Chosen.PartOfTheLibrary) {
                    fail(client, id, "badRequest", "An artist, an album, a genre or a composer of the library is listed and not played. play needs one of its tracks.")
                    return
                }
                // The reply says only that the choice was accepted. What becomes of it follows in events.
                replace()
                val running = Run(client, id)
                sequence = running
                reply(client, id)
                play(running, item)
            }
            "playNext" -> if (knowsPlayNext) playNext(client, id, fields) else fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
            "upNext" -> if (knowsUpNext) upNext(client, id) else fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
            "musicPairing" -> if (knowsUpNext) musicPairing(client, id, fields) else fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
            "openMusic" -> openMusic(client, id)
            "shuffle" -> {
                if (!knowsShuffle) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                val on = (fields["on"] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
                if (on == null) {
                    fail(client, id, "badRequest", "shuffle needs on, true or false.")
                    return
                }
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                    return
                }
                // The setting and nothing else: what plays goes on. The helper has the request wait its turn
                // behind a play sequence under way. Here it is set at once, and the sequence goes on.
                val said = if (on) "on" else "off"
                if (world.sendShuffle(on)) {
                    log("Music's shuffle was turned $said.")
                    done(client, id)
                } else {
                    log("Music let a shuffle $said go by, with a station or an album of Apple Music on.")
                    // It says "off" there, so an "off" is as it was asked for.
                    if (on == world.saysItShuffles) done(client, id) else wentBy(client, id, "Music leaves its shuffle ${if (on) "off" else "on"}")
                }
            }
            "repeat" -> {
                if (!knowsRepeat) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                val mode = (fields["mode"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.takeIf { it in setOf("off", "one", "all") }
                if (mode == null) {
                    fail(client, id, "badRequest", "repeat needs a mode: off, one or all.")
                    return
                }
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                    return
                }
                // The setting and nothing else, as for shuffle: what plays goes on.
                if (world.sendRepeat(mode)) {
                    log("Music's repeat was set to $mode.")
                    done(client, id)
                } else {
                    log("Music let a repeat of $mode go by.")
                    if (mode == world.repeat) done(client, id) else wentBy(client, id, "Music leaves its repeat as it is")
                }
            }
            "favorite" -> {
                if (!knowsStar) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                // The track is named by the artwork the state gave with it. The name of a list's cover is not one.
                val ref = (fields["ref"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.takeIf { it.startsWith(TRACK) }
                val on = (fields["on"] as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
                if (ref == null || on == null) {
                    fail(client, id, "badRequest", "favorite needs ref, the playing track's name from the state, and on, true or false.")
                    return
                }
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                    return
                }
                world.settle()
                val playing = world.artworkRef()
                when {
                    playing == null -> fail(client, id, "wrongTrack", "Music has no track to mark. Nothing was changed.")
                    // A tap that arrives after Music has gone on marks nothing.
                    playing != ref -> fail(client, id, "wrongTrack", "Music has gone on to another track. Nothing was marked.")
                    else -> {
                        // The mark and nothing else: what plays goes on. The star is filled from the state that follows.
                        // The answer comes at once. A Music that takes its time has the mark made when that time has gone.
                        val takes = starTakes
                        val marked = world.song
                        if (takes == 0L) world.mark(on)
                        log(if (on) "A remote marked the track that plays as a favorite." else "A remote took the star off the track that plays.")
                        reply(client, id)
                        thread.schedule(
                            {
                                guarded {
                                    if (takes > 0L) world.mark(on, marked)
                                    announce()
                                }
                            },
                            maxOf(lag, takes), TimeUnit.MILLISECONDS,
                        )
                    }
                }
            }
            "lyrics" -> {
                if (!knowsLyrics) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                val ref = (fields["ref"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.takeIf { it.startsWith(TRACK) }
                if (ref == null) {
                    fail(client, id, "badRequest", "lyrics needs ref, the playing track's name from the state.")
                    return
                }
                // The listener's word on who may be told of the track. What cannot be read as such is not guessed at.
                val named = (fields["ask"] ?: JsonArray(emptyList())) as? JsonArray
                val may = named?.mapNotNull { one -> (one as? JsonPrimitive)?.takeIf { it.isString }?.content }
                if (may == null || may.size != named.size) {
                    fail(client, id, "badRequest", "lyrics takes ask, a list of the services that may be asked.")
                    return
                }
                lyrics(client, id, ref, LRCLIB in may)
            }
            "addToPlaylist" -> {
                if (!knowsAdding) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                // The track is named as for the star, and the playlist by the reference its line gave.
                val ref = (fields["ref"] as? JsonPrimitive)?.takeIf { it.isString }?.content?.takeIf { it.startsWith(TRACK) }
                val asked = chosen(fields["playlist"]) as? Chosen.Playlist
                if (ref == null || asked == null) {
                    fail(client, id, "badRequest", "addToPlaylist needs ref, the playing track's name from the state, and playlist, a playlist's reference.")
                    return
                }
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                    return
                }
                world.settle()
                val playing = world.artworkRef()
                val playlist = world.playlist(asked.persistentId)
                when {
                    playing == null -> fail(client, id, "wrongTrack", "Music has no track to add. Nothing was changed.")
                    // A choice that arrives after Music has gone on adds nothing.
                    playing != ref -> fail(client, id, "wrongTrack", "Music has gone on to another track. Nothing was added.")
                    playlist == null -> fail(client, id, "notAdded", "Music no longer has that playlist. Nothing was added.")
                    !playlist.takesTracks -> fail(client, id, "notAdded", "Music fills that playlist by a rule of its own, and it takes no track. Nothing was added.")
                    // Music's own window asks whether a second copy is wanted. A handset has nobody to ask.
                    world.has(playlist) -> fail(client, id, "notAdded", "The track is in that playlist already. Nothing was added.")
                    !world.addsTracks -> fail(client, id, "notAdded", "Music did not add the track to the playlist. It gave its error -1728.")
                    else -> {
                        val song = world.song
                        val shows = playlistTakes
                        val looks = playlistWithin
                        fun take(toLibrary: Boolean) {
                            val has = world.add(playlist, song)
                            // What was read of the playlist is let go, so that the next `playlist` for it has the track. No event follows.
                            readPlaylists.remove(playlist.persistentId)
                            log(
                                "A remote added the track that plays to the playlist \"${playlist.title}\", which has $has tracks now." +
                                    if (toLibrary) " Music put the track in the library first." else "",
                            )
                            if (shows <= looks) reply(client, id) { if (toLibrary) put("addedToLibrary", true) }
                        }
                        fun add(toLibrary: Boolean) {
                            // A Music that is later than the helper looks has the track there after all, and the helper has said by then that it could not see it.
                            if (shows > looks) {
                                later(looks) {
                                    log("A remote had Music add a track to a playlist, which does not show it.")
                                    fail(client, id, "notConfirmed", ADD_NOT_SEEN + if (toLibrary) " Music was asked to put the track in the library, and that was not undone." else "")
                                }
                            }
                            if (shows > 0L) later(shows) { take(toLibrary) } else take(toLibrary)
                        }
                        val takes = libraryTakes
                        val within = libraryWithin
                        when {
                            song == null || world.inLibrary(song) -> add(toLibrary = false)
                            // Music adds no track to a playlist from outside the library. The helper asks the track into the
                            // library, waits for Music to have it there, and answers when the playlist has it. What plays goes on.
                            takes <= within -> {
                                log("A remote asked for a track from outside the library. Music was asked to put it in the library first.")
                                later(takes) {
                                    world.takeIn(song)
                                    add(toLibrary = true)
                                }
                            }
                            else -> {
                                log("A remote asked for a track from outside the library. Music was asked to put it in the library first, and takes its time.")
                                later(takes) { world.takeIn(song) }
                                later(within) {
                                    fail(
                                        client, id, "notAdded",
                                        "Music was asked to put the track in the library, and it was not there after 12 seconds. " +
                                            "Nothing was added to the playlist. Asking again adds it once Music has it.",
                                    )
                                }
                            }
                        }
                    }
                }
            }
            "updates" -> {
                if (!knowsUpdates) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                val given = fields["fresh"]
                val fresh = (given as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
                if (given != null && fresh == null) {
                    fail(client, id, "badRequest", "updates takes fresh, true or false.")
                    return
                }
                when (val found = updates) {
                    Updates.Off -> fail(client, id, "updatesOff", "The check for updates is turned off at the Mac.")
                    Updates.Down -> later(lag) { fail(client, id, "updatesUnavailable", "The place the releases are published did not answer.") }
                    Updates.Limited -> fail(
                        client, id, "updatesUnavailable",
                        "The releases were asked for too often from this network. They can be looked for again within the hour.",
                    ) { put("retryAfter", 1200) }
                    else -> {
                        // What was found answers every asking, until a handset asks to look now. The time is written to the millisecond, as the helper writes it.
                        val looked = lookedAt?.takeUnless { fresh == true }
                            ?: java.time.Instant.now().truncatedTo(java.time.temporal.ChronoUnit.MILLIS).also {
                                lookedAt = it
                                log("Looked at the releases, for a remote.")
                            }
                        val newer = found == Updates.Helper || found == Updates.Both
                        val app = found == Updates.App || found == Updates.Both
                        reply(client, id) {
                            put("updates", buildJsonObject {
                                put("lookedAt", looked.toString())
                                put("helper", buildJsonObject {
                                    put("version", VERSION)
                                    commit?.let { put("commit", it) }
                                    put("newer", newer)
                                    put("newest", buildJsonObject {
                                        put("version", if (newer) NEWER_VERSION else VERSION)
                                        if (newer) put("build", 220)
                                        (if (newer) "bbbbbbb" else commit)?.let { put("commit", it) }
                                        put("published", PUBLISHED)
                                    })
                                })
                                put("app", buildJsonObject {
                                    if (app) {
                                        put("newest", buildJsonObject {
                                            val (version, commit) = releasedApp
                                            put("version", version)
                                            put("build", 12)
                                            put("commit", commit)
                                            put("published", PUBLISHED)
                                        })
                                    }
                                })
                            })
                        }
                    }
                }
            }
            "playShuffled" -> {
                if (!knowsShuffle) {
                    fail(client, id, "badRequest", "The helper does not know the request \"$type\".")
                    return
                }
                // A playlist is what is shuffled. Anything else is refused when the request is read, and Music is sent nothing.
                val playlist = chosen(fields["item"]) as? Chosen.Playlist
                if (playlist == null) {
                    fail(client, id, "badRequest", "playShuffled needs the reference of a playlist.")
                    return
                }
                // Accepted and then followed in events, as a play is, and it takes the place of a sequence under way as a play does.
                replace()
                val running = Run(client, id)
                sequence = running
                reply(client, id)
                val mixed = world.playlist(playlist.persistentId)?.tracks?.let(::shuffled)
                if (!mixed.isNullOrEmpty()) log("Play $id: shuffled, in the order ${mixed.joinToString { "\"${it.title}\"" }}.")
                direct(running, mixed, shuffled = true)
            }
            else -> fail(client, id, "badRequest", "The helper does not know the request \"${type.take(40)}\".")
        }
    }

    /**
     * Has one track play after the one Music has, with what was lined up going on after it. The
     * answer is the whole of it: the track was taken, or why it was not. Nothing that plays is
     * stopped, and a play sequence under way is not ended.
     *
     * This Music is made up, and has a place to put a track. The helper has the real Music do it
     * in Music's window: it has Music show the track and chooses Play Next from the menu of its
     * row, which takes seconds and a permission of its own at the Mac. None of that is acted out
     * here, and the answer comes at once.
     */
    private fun playNext(client: Client, id: Int, fields: JsonObject) {
        val item = chosen(fields["item"])
        val oneTrack = when (item) {
            is Chosen.OfTheCatalog -> item.trackId != null
            is Chosen.OfTheLibrary, is Chosen.PlaylistTrack -> true
            else -> false
        }
        if (!oneTrack) {
            fail(client, id, "badRequest", "playNext needs one track: a song from a result, or a track of an album or of a playlist.")
            return
        }
        world.unasked()?.let { return fail(client, id, it.code, it.message) }
        // A track put there between two skips of a play sequence would be skipped to. The sequence is left to end first.
        if (sequence != null) {
            fail(client, id, "playFailed", "Music is still starting what was chosen. Ask again when it plays.")
            return
        }
        val song = when (item) {
            is Chosen.OfTheCatalog -> {
                val album = when (val found = lookUp(item.albumId)) {
                    is Looked.Found -> found.album
                    is Looked.Refused -> return fail(client, id, found.refusal.code, found.refusal.message) { found.retryAfter?.let { put("retryAfter", it) } }
                }
                val track = album.tracks.firstOrNull { it.trackId == item.trackId }
                    ?: return fail(client, id, "badRequest", "That track is not on that album.")
                if (!track.streamable) return fail(client, id, "notStreamable", "Apple Music does not stream \"${track.title}\".")
                World.Song(track.title, album.artist, album.title, track.duration, track.rateHz, track.bitDepth, track.atmos)
            }
            // A playlist's track is taken as the track alone: the playlist is not what is put next.
            else -> {
                val persistentId = (item as? Chosen.OfTheLibrary)?.persistentId ?: (item as Chosen.PlaylistTrack).trackId
                val owned = library.firstOrNull { it.persistentId == persistentId }
                    ?: return fail(client, id, "playFailed", "Music no longer has what was chosen.")
                // Refused before Music's window is changed. The helper put two such tracks next on Dec 23, and Music put nothing next.
                if (owned.passedOver == Shelf.NO_FILE) return fail(client, id, "playFailed", NO_FILE_FOR_IT)
                World.lined(listOf(owned)).single()
            }
        }
        windowRefusal?.let { return fail(client, id, "musicRefused", it) }
        if (!world.putNext(song)) {
            fail(client, id, "playFailed", "Nothing is playing to put it after.")
            return
        }
        log("Play next: \"${song.title}\" after \"${world.song?.title}\".")
        notListed = if (listLags > 0) song to clock() + listLags else null
        reply(client, id)
        // The track after this one is another now, and so is what RateCue says of the next.
        announceLater()
    }

    /**
     * What comes after the track that plays, 50 lines at most. The names are those the app's side
     * proposed on Dec 25, 2026, and the development Mac's session took them that day. What is
     * refused, and in which words, is as that session has it in the helper.
     */
    private fun upNext(client: Client, id: Int) {
        world.unasked()?.let { return fail(client, id, it.code, it.message) }
        if (upNext == UpNext.Refused) {
            log("A remote asked for Up Next, and was told that Music did not say.")
            fail(client, id, "upNextUnavailable", "Music did not say what plays next.")
            return
        }
        if (upNext == UpNext.Unpaired) {
            log("A remote asked for Up Next, and was told that Music does not know the helper yet.")
            fail(client, id, "musicNotPaired", "Music at the Mac does not know the helper as a remote yet, so it does not say what plays next. The helper's setup at the Mac adds it.")
            return
        }
        val late = notListed?.takeIf { clock() < it.second }?.first
        val all = world.upNext().filter { it.song !== late }
        val account = upNext == UpNext.Account
        val coming = if (account) all.filter { it.part != World.Coming.Part.Autoplay } else all
        log("A remote asked for Up Next: ${coming.size} after \"${world.song?.title ?: "nothing"}\"" + coming.firstOrNull()?.let { ", the first is \"${it.song.title}\"." }.orEmpty().ifEmpty { "." })
        reply(client, id) {
            putJsonObject("upNext") {
                put("from", if (account) "helper" else "music")
                put("more", coming.size > MOST_UP_NEXT)
                put(
                    "tracks",
                    buildJsonArray {
                        for (one in coming.take(MOST_UP_NEXT)) {
                            add(
                                buildJsonObject {
                                    put("title", one.song.title)
                                    if (one.song.artist.isNotEmpty()) put("artist", one.song.artist)
                                    if (one.song.album.isNotEmpty()) put("album", one.song.album)
                                    put("duration", one.song.duration)
                                    if (one.part == World.Coming.Part.PutNext) put("putNext", true)
                                    if (one.part == World.Coming.Part.Autoplay) put("autoplay", true)
                                    coverOf(one.song)?.let { put("artwork", it) }
                                },
                            )
                        }
                    },
                )
            }
        }
    }

    /**
     * The name of a line's cover in Up Next. An album of Apple Music that this helper has looked up,
     * which is every one on the shelf, has it by its number. Any other has it by its words, as the
     * tracks of a station do. A track of the library has it by its album's number in Apple's store,
     * and none where the album has no such number.
     */
    private fun coverOf(song: World.Song): String? {
        if (song.fromCatalog) {
            val known = Shelf.catalog.firstOrNull { it.title == song.album && it.artist == song.artist }
            return known?.let(::cover) ?: nameByWords(song.artist, song.album)
        }
        if (!knowsCovers || !namesEveryCover) return null
        val number = Shelf.numberInTheStore(song.artist, song.album) ?: return null
        namedByNumber[number] = song.artist to song.album
        return "$COVER$number"
    }

    /** True for a number that a line of Up Next named. A helper that was started again reads Music's list once more. */
    private fun isNumbered(number: Int): Boolean {
        if (number !in namedByNumber) world.upNext().forEach { coverOf(it.song) }
        return number in namedByNumber
    }

    /**
     * Gives a cover that was named by its album's number. The first time the search service is asked
     * for the album, and in the same question for all the others that were named and not asked for,
     * so that a long playlist takes one search of the twelve that covers may take in a minute.
     */
    private fun coverByNumber(client: Client, id: Int, number: Int, size: Int) {
        val (artist, album) = namedByNumber.getValue(number)
        var took = 0L
        if (number !in foundByNumber) {
            admit(leaving = LEFT_TO_TYPING)?.let { return putOff(client, id, artist, album, it) }
            val together = (listOf(number) + namedByNumber.keys.filter { it !in foundByNumber && it != number }).take(ALBUMS_AT_ONCE)
            foundByNumber.addAll(together)
            coversLooked = maxOf(coversLooked, tick()) + coverTakes
            log("Looked for the covers of ${together.size} albums by their numbers at the search service, in one question. ${searched.size} of the $MOST_SEARCHES searches a minute are used.")
        }
        if (coversLooked > tick()) took = coversLooked - tick()
        later(took) { giveCover(client, id, number, artist, album, size, isThere = true) }
    }

    /** A cover that would take a search too many is told to wait, which does not say that there is none. */
    private fun putOff(client: Client, id: Int, artist: String, album: String, limited: Looked.Refused) {
        log("A remote asked for the cover of \"$album\" by $artist, and was told to wait ${limited.retryAfter ?: 0} seconds, or that the service does not answer.")
        fail(client, id, limited.refusal.code, limited.refusal.message) { limited.retryAfter?.let { put("retryAfter", it) } }
    }

    private fun giveCover(client: Client, id: Int, number: Int, artist: String, album: String, size: Int, isThere: Boolean) {
        if (!isThere || !hostGivesCovers) {
            log("A remote asked for the cover of \"$album\" by $artist, and there is none to give.")
            return fail(client, id, "badRequest", "There is no picture for that.")
        }
        val picture = Pictures.albumCover(number, album, artist, size.coerceIn(32, Wire.LARGEST_ARTWORK))
        reply(client, id) {
            put("mime", "image/jpeg")
            put("data", Base64.getEncoder().encodeToString(picture))
        }
    }

    /**
     * The name of a cover by the artist and the album of its line: one for all lines of an album,
     * and the same from a helper that was started again. None from a helper built before it, and
     * none for a line without the one or the other.
     */
    private fun nameByWords(artist: String, album: String): String? {
        if (!knowsCovers || !namesEveryCover || artist.isBlank() || album.isBlank()) return null
        val words = listOf(artist, album).joinToString("\n") { it.trim().lowercase() }
        val name = WORDS + MessageDigest.getInstance("SHA-256").digest(words.toByteArray()).joinToString("") { "%02x".format(it) }.take(16)
        namedByWords[name] = artist to album
        return name
    }

    /**
     * Gives a cover that was named by its line's words. The first time the search service is
     * asked for the album, and eight of a minute's searches are left to whoever types: a cover
     * beyond that is told to wait, which does not say that there is none.
     */
    private fun coverByWords(client: Client, id: Int, name: String, size: Int) {
        val (artist, album) = namedByWords.getValue(name)
        var took = 0L
        if (name !in foundByWords) {
            admit(leaving = LEFT_TO_TYPING)?.let { return putOff(client, id, artist, album, it) }
            foundByWords[name] = album !in Shelf.inNoCatalog
            coversLooked = maxOf(coversLooked, tick()) + coverTakes
            took = coversLooked - tick()
            log("Looked for the cover of \"$album\" by $artist at the search service. ${searched.size} of the $MOST_SEARCHES searches a minute are used.")
        }
        later(took) { giveCover(client, id, name.hashCode(), artist, album, size, isThere = foundByWords[name] == true) }
    }

    /**
     * The passcode by which Music takes the helper for one of its remotes: made and waited for
     * with `open` true, given up with `open` false, and told of without it.
     */
    private fun musicPairing(client: Client, id: Int, fields: JsonObject) {
        val given = fields["open"]
        val open = (given as? JsonPrimitive)?.takeIf { !it.isString }?.booleanOrNull
        if (given != null && open == null) return fail(client, id, "badRequest", "musicPairing takes open, true or false.")
        if (forMusic?.let { clock() >= it.until } == true) {
            forMusic = null
            log("Nobody typed the passcode in Music in time.")
        }
        if (open == true && forMusic == null) {
            val made = ForMusic(random.nextInt(10_000).toString().padStart(4, '0'), clock() + passcodeLasts)
            forMusic = made
            musicTookIt = false
            log("Music lists \"$REMOTE\" below Devices, and waits for its passcode. To type it there: passcode ${made.digits}")
        }
        if (open == false && forMusic != null) {
            forMusic = null
            log("A remote gave the passcode for Music up.")
        }
        reply(client, id) {
            putJsonObject("musicPairing") {
                put("open", forMusic != null)
                put("added", musicTookIt)
                forMusic?.let {
                    put("passcode", it.digits)
                    put("name", REMOTE)
                    put("seconds", (it.until - clock() + 999) / 1_000)
                }
            }
        }
    }

    /** Types these digits in the made-up Music, below Devices. True when Music has the helper for one of its remotes by them. */
    fun typePasscode(digits: String): Boolean = ask {
        val waiting = forMusic?.takeIf { clock() < it.until }
        when {
            waiting == null -> log("Music lists no remote that waits for a passcode.")
            waiting.digits == digits -> {
                forMusic = null
                musicTookIt = true
                upNext = UpNext.Music
                log("Music has taken the helper for one of its remotes.")
            }
            else -> {
                waiting.wrong += 1
                if (waiting.wrong >= MOST_WRONG_TRIES) forMusic = null
                log("That is not the passcode." + if (forMusic == null) " It was wrong too often, and the helper waits no more." else "")
            }
        }
        waiting != null && musicTookIt
    }

    // MARK: Searching and listing

    private fun search(client: Client, id: Int, fields: JsonObject) {
        val text = fields.text("text")
        if (text == null || text.isBlank() || text.length > 200) {
            fail(client, id, "badRequest", "search needs some text, of 200 characters at most.")
            return
        }
        val scope = fields.text("scope") ?: "catalog"
        val kind = fields.text("kind") ?: "songs"
        val kinds = if (knowsArtists) setOf("songs", "albums", "artists") else setOf("songs", "albums")
        if (scope !in setOf("catalog", "library") || kind !in kinds) {
            // The words of a helper built before Dec 24, 2026, which are the ones the protocol gives. What the helper says since is not written there.
            fail(client, id, "badRequest", "search needs a scope of catalog or library and a kind of songs or albums.")
            return
        }
        if (scope == "library" && kind != "songs" && !knowsArtists) {
            fail(client, id, "badRequest", "The library is searched for songs.")
            return
        }
        val limit = (fields.whole("limit") ?: 25).coerceIn(1, 50)
        if (scope == "library" && knowsArtists) {
            // Answered from the index the lists are made from, and songs too since Dec 25, 2026. Music is asked only when what was read of it is too old.
            val index = readLibrary?.takeIf { answers(it.first, fresh = false) }?.second ?: run {
                val refusal = world.unasked()
                if (refusal != null) {
                    fail(client, id, refusal.code, refusal.message)
                    return
                }
                log("Read the library from Music: ${library.size} tracks.")
                Index(library).also { readLibrary = tick() to it }
            }
            val found = if (kind == "songs") index.songs(text, limit).map(::line) else index.found(kind, text, limit).orEmpty()
            log("Searched the library's $kind for \"${text.take(40)}\": ${found.size} found.")
            later(lag) { reply(client, id) { put("results", buildJsonArray { for (one in found) add(one) }) } }
            return
        }
        if (scope == "library") {
            // An older helper has Music search its library, and Music has to be there to be asked.
            val refusal = world.unasked()
            if (refusal != null) {
                fail(client, id, refusal.code, refusal.message)
            } else {
                val found = Shelf.owned(text, limit, library)
                log("Searched the library for \"${text.take(40)}\": ${found.size} found.")
                later(lag) { reply(client, id) { put("results", buildJsonArray { for (one in found) add(line(one)) }) } }
            }
            return
        }
        // How many seconds later the same search may have the originals, where it is made before their lists are there.
        val late = when {
            !knowsEditions || kind == "artists" -> 0
            !findsOriginals -> LISTS_LATE
            else -> maxOf(0L, (originalsFrom - tick() + 999) / 1_000).toInt()
        }
        if (late > 0) log("A search of the catalog for \"${text.take(40)}\" goes without the originals, which it may have in $late seconds.")
        val originals = knowsEditions && kind != "artists" && late == 0
        val key = "$kind|$limit|$knowsEditions|$originals|${text.lowercase()}"
        val results = recent(key) ?: run {
            val refusal = admit()
            if (refusal != null) {
                log("A search of the catalog was told to wait ${refusal.retryAfter ?: 0} seconds, or that the service does not answer.")
                later(lag) { fail(client, id, refusal.refusal.code, refusal.refusal.message) { refusal.retryAfter?.let { put("retryAfter", it) } } }
                return
            }
            val found = buildJsonArray {
                when (kind) {
                    "songs" -> for ((album, track) in Shelf.songs(text, limit, originals)) add(line(album, track))
                    "albums" -> for (album in Shelf.albums(text, limit, originals)) add(line(album))
                    else -> for (artist in Shelf.artists(text, limit)) add(line(artist))
                }
            }
            keep(key, found)
            log("Searched the catalog for $kind matching \"${text.take(40)}\": ${found.size} found. ${searched.size} of the $MOST_SEARCHES searches a minute are used.")
            found
        }
        later(lag) {
            reply(client, id) {
                put("results", results)
                if (originals) put("originals", true)
                if (late > 0) put("retryAfter", late)
            }
        }
    }

    /** An artist of the catalog's albums, as the helper has them from Apple's search service. An artist is listed and not played. */
    private fun artist(client: Client, id: Int, fields: JsonObject) {
        val reference = fields["artist"] as? JsonObject
        val artistId = reference?.takeIf { it.text("source") == "catalogArtist" }?.whole("artistId")?.takeIf { it > 0 }
        if (artistId == null) {
            fail(client, id, "badRequest", "artist needs the reference of an artist of Apple Music.")
            return
        }
        val key = "artist|$artistId"
        val listing = recent(key) ?: run {
            val refusal = admit()
            if (refusal != null) {
                later(lag) { fail(client, id, refusal.refusal.code, refusal.refusal.message) { refusal.retryAfter?.let { put("retryAfter", it) } } }
                return
            }
            val artist = Shelf.artist(artistId)
            if (artist == null) {
                later(lag) { fail(client, id, "badRequest", "Apple Music has no such artist.") }
                return
            }
            val albums = Shelf.albumsBy(artist)
            log("Listed an artist of the catalog: ${albums.size} albums.")
            buildJsonObject {
                put("title", artist.name)
                put("item", reference)
                put("albums", buildJsonArray { for (album in albums) add(line(album)) })
            }.also { keep(key, it) }
        }
        later(lag) { reply(client, id) { put("artist", listing) } }
    }

    // MARK: The library's lists

    /** Which lines of a list a request asks for: 100 from the first unless it says otherwise, and 200 at most. */
    private fun lines(fields: JsonObject): kotlin.Pair<Int, Int> =
        maxOf(fields.whole("offset") ?: 0, 0) to (fields.whole("limit") ?: 100).coerceIn(1, LONGEST_PAGE)

    private fun fresh(fields: JsonObject): Boolean = (fields["fresh"] as? JsonPrimitive)?.takeIf { !it.isString }?.content == "true"

    /**
     * True when what was read at `readAt` answers a request now, as the helper has it: for a
     * minute, or for five seconds when a fresh reading is asked for, and however old it is while
     * Music cannot be asked, which is while it is not answering and while a play sequence has it.
     */
    private fun answers(readAt: Long, fresh: Boolean): Boolean {
        val unanswering = world.musicRunning && world.musicAllowed && !world.musicAnswers
        return tick() - readAt <= (if (fresh) freshAfter else listsKeptFor) || unanswering || sequence != null
    }

    private fun library(client: Client, id: Int, fields: JsonObject) {
        val list = fields.text("list")?.takeIf { it in Index.LISTS }
        if (list == null) {
            fail(client, id, "badRequest", "library needs a list: artists, albums, songs, genres or composers.")
            return
        }
        var scope = Index.Scope()
        val within = fields["within"]
        if (within != null && within !is kotlinx.serialization.json.JsonNull) {
            scope = (chosen(within) as? Chosen.PartOfTheLibrary)?.scope ?: run {
                fail(client, id, "badRequest", "library takes, for within, the reference of an artist, an album, a genre or a composer from a list of the library.")
                return
            }
        }
        val (offset, limit) = lines(fields)
        val have = readLibrary?.takeIf { answers(it.first, fresh(fields)) }?.second
        val index = have ?: run {
            val refusal = world.unasked()
            if (refusal != null) {
                fail(client, id, refusal.code, refusal.message)
                return
            }
            log("Read the library from Music: ${library.size} tracks.")
            Index(library).also { readLibrary = tick() to it }
        }
        // A helper built before Dec 24, 2026 says where no letter begins.
        val told = index.page(list, scope, offset, limit) ?: return
        val page = if (knowsArtists) told else JsonObject(told - "letters")
        later(lag) { reply(client, id) { put("library", page) } }
    }

    private fun playlist(client: Client, id: Int, fields: JsonObject) {
        val asked = chosen(fields["playlist"]) as? Chosen.Playlist
        if (asked == null) {
            fail(client, id, "badRequest", "playlist needs the reference of a playlist.")
            return
        }
        val (offset, limit) = lines(fields)
        val have = readPlaylists[asked.persistentId]?.takeIf { answers(it.first, fresh(fields)) }?.second
        val playlist = have ?: run {
            val refusal = world.unasked()
            if (refusal != null) {
                fail(client, id, refusal.code, refusal.message)
                return
            }
            val read = world.playlist(asked.persistentId)
            if (read == null) {
                fail(client, id, "badRequest", "Music has no playlist for that reference.")
                return
            }
            readPlaylists.remove(read.persistentId)
            readPlaylists[read.persistentId] = tick() to read
            while (readPlaylists.size > PLAYLISTS_KEPT) readPlaylists.remove(readPlaylists.keys.first())
            log("Read the playlist \"${read.title}\" from Music: ${read.tracks.size} tracks.")
            read
        }
        // An offset past the end gives no tracks, and the offset of the end.
        val start = offset.coerceIn(0, playlist.tracks.size)
        val end = (start + limit).coerceAtMost(playlist.tracks.size)
        later(lag) {
            reply(client, id) {
                put("playlist", buildJsonObject {
                    put("title", playlist.title)
                    put("item", buildJsonObject {
                        put("source", "playlist")
                        put("playlistId", playlist.persistentId)
                    })
                    put("total", playlist.tracks.size)
                    put("offset", start)
                    // Each track's reference says its place in the playlist, counted from 1, so that the playlist can be played from it.
                    put("tracks", buildJsonArray { for (at in start until end) add(line(playlist, at)) })
                })
            }
        }
    }

    private fun line(playlist: Shelf.Playlist, at: Int) = buildJsonObject {
        val track = playlist.tracks[at]
        put("kind", "song")
        put("title", track.title)
        put("artist", track.artist)
        put("album", track.album)
        put("duration", track.duration)
        track.passedOver?.let { put("passedOver", it) }
        put("item", buildJsonObject {
            put("source", "playlistTrack")
            put("playlistId", playlist.persistentId)
            put("libraryId", track.persistentId)
            put("index", at + 1)
        })
    }

    private sealed class Looked {
        class Found(val album: Shelf.Album) : Looked()
        class Refused(val refusal: World.Refusal, val retryAfter: Int? = null) : Looked()
    }

    /** Looks an album up, as the helper does at Apple's search service for a listing and before it plays one. */
    private fun lookUp(albumId: Int): Looked {
        val key = "album|$albumId"
        val album = Shelf.album(albumId)
        if (recent(key) != null && album != null) return Looked.Found(album)
        admit()?.let { return it }
        // An album the service does not have is an answer the helper cannot use.
        if (album == null) return Looked.Refused(World.Refusal("searchUnavailable", "Apple's search service did not answer."))
        keep(key, JsonPrimitive(albumId))
        return Looked.Found(album)
    }

    /** Null when a search may go out to the service now, and it is then counted. Otherwise why not. With `leaving`, so many of the minute's are not to be used. */
    private fun admit(leaving: Int = 0): Looked.Refused? {
        if (!searchAnswers) return Looked.Refused(World.Refusal("searchUnavailable", "Apple's search service did not answer."))
        val now = tick()
        val limited = World.Refusal("searchLimited", "Too many searches in a short time.")
        if (now < limitedUntil) return Looked.Refused(limited, maxOf(1, ceil((limitedUntil - now) / 1000.0).toInt()))
        while (searched.isNotEmpty() && now - searched.first() >= SEARCHES_WITHIN) searched.removeFirst()
        val most = MOST_SEARCHES - leaving
        if (searched.size < most) {
            searched.addLast(now)
            return null
        }
        // There is room again when so many of the oldest are a minute old that fewer than that are left.
        return Looked.Refused(limited, maxOf(1, ceil((SEARCHES_WITHIN - (now - searched.elementAt(searched.size - most))) / 1000.0).toInt()))
    }

    private fun recent(key: String): JsonElement? {
        val now = tick()
        kept.values.removeAll { now - it.first >= ANSWERS_KEPT_FOR }
        return kept[key]?.second
    }

    private fun keep(key: String, answer: JsonElement) {
        kept.remove(key)
        kept[key] = tick() to answer
        while (kept.size > MOST_ANSWERS_KEPT) kept.remove(kept.keys.first())
    }

    /** Reads a reference as the helper does. Null for one it would not take. */
    private fun chosen(reference: JsonElement?): Chosen? {
        val fields = reference as? JsonObject ?: return null
        return when (fields.text("source")) {
            "catalog" -> {
                val albumId = fields.whole("albumId")?.takeIf { it > 0 } ?: return null
                val trackId = fields.whole("trackId")
                if (fields["trackId"] != null && (trackId ?: 0) <= 0) return null
                Chosen.OfTheCatalog(albumId, trackId)
            }
            "library" -> fields.text("libraryId")?.takeIf(::isPersistentId)?.let { Chosen.OfTheLibrary(it) }
            "playlist" -> fields.text("playlistId")?.takeIf(::isPersistentId)?.let { Chosen.Playlist(it) }
            "playlistTrack" -> {
                val playlistId = fields.text("playlistId")?.takeIf(::isPersistentId) ?: return null
                val trackId = fields.text("libraryId")?.takeIf(::isPersistentId) ?: return null
                val index = fields.whole("index")?.takeIf { it in 1..1_000_000 } ?: return null
                Chosen.PlaylistTrack(playlistId, trackId, index)
            }
            "librarySet" -> Index.Scope.read(fields)?.let { Chosen.PartOfTheLibrary(it) }
            // Only a station that Home gave: a handset hands a reference back, and builds none. A helper built before stations knows none.
            "station" -> fields.text("stationId")?.takeIf { knowsStations && it in Shelf.stations }?.let { Chosen.Station(it) }
            else -> null
        }
    }

    private fun line(album: Shelf.Album, track: Shelf.Track) = buildJsonObject {
        put("kind", "song")
        put("title", track.title)
        put("artist", album.artist)
        put("album", album.title)
        put("trackNumber", track.number)
        put("discNumber", track.disc)
        put("duration", track.duration)
        if (!track.streamable) put("streamable", false)
        track.edition?.takeIf { knowsEditions }?.let { put("edition", it) }
        // A track has its album's name for the cover, so that an album's screen asks for one picture.
        cover(album)?.let { put("artwork", it) }
        put("item", buildJsonObject {
            put("source", "catalog")
            put("albumId", album.albumId)
            put("trackId", track.trackId)
        })
    }

    /**
     * The name of an album's cover, which `artwork` gives by that name. None from a helper built
     * before the covers, and none for the album the stand-in says the search service gave no cover
     * for.
     */
    private fun cover(album: Shelf.Album): String? = if (knowsCovers && album.albumId !in Shelf.noCoverNamed) "$COVER${album.albumId}" else null

    private fun line(artist: Shelf.Artist) = buildJsonObject {
        put("kind", "artist")
        put("title", artist.name)
        put("artist", "")
        put("genre", artist.genre)
        put("item", buildJsonObject {
            put("source", "catalogArtist")
            put("artistId", artist.artistId)
        })
    }

    private fun line(album: Shelf.Album) = buildJsonObject {
        put("kind", "album")
        put("title", album.title)
        put("artist", album.artist)
        put("trackCount", Shelf.counted(album))
        album.edition?.takeIf { knowsEditions }?.let { put("edition", it) }
        cover(album)?.let { put("artwork", it) }
        put("item", reference(album))
    }

    private fun line(owned: Shelf.Owned) = buildJsonObject {
        put("kind", "song")
        put("title", owned.title)
        put("artist", owned.artist)
        put("album", owned.album)
        put("duration", owned.duration)
        owned.passedOver?.let { put("passedOver", it) }
        put("item", buildJsonObject {
            put("source", "library")
            put("libraryId", owned.persistentId)
        })
    }

    private fun line(playlist: Shelf.Playlist) = buildJsonObject {
        put("kind", "playlist")
        put("title", playlist.title)
        put("artist", "")
        put("trackCount", playlist.tracks.size)
        // Only where it is so, and only from a helper that has Add to playlist.
        if (knowsAdding && playlist.takesTracks) put("takesTracks", true)
        put("item", buildJsonObject {
            put("source", "playlist")
            put("playlistId", playlist.persistentId)
        })
    }

    private fun reference(album: Shelf.Album) = buildJsonObject {
        put("source", "catalog")
        put("albumId", album.albumId)
    }

    /**
     * The section the helper makes itself, of the station kept at the Mac, under the helper's own
     * title for it and marked `kept`. Null when none is kept, and for a helper built before stations.
     */
    private fun ownSection(): JsonObject? {
        if (!knowsStations || !stationsKept) return null
        return buildJsonObject {
            put("title", "Your stations")
            put("kept", true)
            put("items", buildJsonArray {
                add(buildJsonObject {
                    put("kind", "station")
                    put("title", Shelf.KEPT_STATION_TITLE)
                    put("item", reference(Shelf.KEPT_STATION))
                })
            })
        }
    }

    private fun reference(station: String) = buildJsonObject {
        put("source", "station")
        put("stationId", station)
    }

    /**
     * One section of Home. An album of the catalog has the reference a search gives it, and so is
     * opened and played as one found by a search. A station has one that `play` takes, since
     * Dec 25, 2026. A playlist of Apple Music's has none, and neither has an album of the
     * listener's own library: the helper plays neither.
     */
    private fun section(picked: Shelf.Picked) = buildJsonObject {
        put("title", picked.title)
        picked.reason?.let { put("reason", it) }
        put("items", buildJsonArray {
            for (pick in picked.picks) {
                add(buildJsonObject {
                    put("kind", pick.kind)
                    put("title", pick.title)
                    if (pick.by.isNotEmpty()) put("artist", pick.by)
                    (pick.album?.let(Shelf::counted) ?: pick.trackCount)?.let { put("trackCount", it) }
                    pick.album?.let { put("item", reference(it)) }
                    pick.station?.takeIf { knowsStations }?.let { put("item", reference(it)) }
                })
            }
        })
    }

    private fun listing(album: Shelf.Album) = buildJsonObject {
        put("title", album.title)
        put("artist", album.artist)
        album.edition?.takeIf { knowsEditions }?.let { put("edition", it) }
        cover(album)?.let { put("artwork", it) }
        put("item", reference(album))
        put("tracks", buildJsonArray { for (track in album.tracks) add(line(album, track)) })
    }

    // MARK: The play sequence

    /** Ends a play sequence that is under way. Whoever asked for it is told at once that another choice took its place. */
    private fun replace() {
        sequence?.let { end(it, World.Refusal("replaced", "Another choice took this one's place.")) }
    }

    /**
     * Begins the sequence for what was chosen, in the helper's order: the album is looked up, Music
     * is looked at, and then come the stages, each said in an event as it begins.
     */
    private fun play(running: Run, item: Chosen) {
        when (item) {
            is Chosen.OfTheCatalog -> {
                val album = when (val found = lookUp(item.albumId)) {
                    is Looked.Found -> found.album
                    is Looked.Refused -> return end(running, found.refusal)
                }
                step(running, lag) {
                    world.unfit()?.let { return@step end(running, it) }
                    val skips = if (item.trackId == null) 0 else album.tracks.indexOfFirst { it.trackId == item.trackId }
                    if (skips < 0) return@step end(running, World.Refusal("badRequest", "That track is not on that album."))
                    if (item.trackId != null && !album.tracks[skips].streamable) {
                        return@step end(running, World.Refusal("notStreamable", "Apple Music does not stream \"${album.tracks[skips].title}\"."))
                    }
                    // Every play keeps its order: a track is reached by going on in the album's, which a shuffled Music does not keep.
                    // The helper goes by what Music says, so a shuffle that is on behind a station stays on.
                    if (world.saysItShuffles) world.sendShuffle(false)
                    endRepeatOfOne()
                    // An album's second track is one command away either way, and is skipped to.
                    open(running, album, skips, again = false, straight = skips >= STRAIGHT_FROM && hasTheWay)
                }
            }
            // What the library no longer has is handed on as nothing, and is said before Music is touched.
            is Chosen.OfTheLibrary -> direct(running, library.filter { it.persistentId == item.persistentId }.take(1).ifEmpty { null }, oneTrack = true)
            is Chosen.Playlist -> direct(running, world.playlist(item.persistentId)?.tracks)
            is Chosen.PlaylistTrack -> {
                // From the place the reference names when the track is still there, and otherwise from the first place it is at.
                val tracks = world.playlist(item.playlistId)?.tracks
                val there = tracks?.getOrNull(item.index - 1)?.persistentId == item.trackId
                val from = if (there) item.index - 1 else tracks?.indexOfFirst { it.persistentId == item.trackId } ?: -1
                // A track that has left its playlist is one Music no longer has there.
                direct(running, tracks?.takeIf { from >= 0 }, from, oneTrack = true)
            }
            // Refused before it was accepted, when the request was read.
            is Chosen.PartOfTheLibrary -> end(running, World.Refusal("badRequest", "An artist, an album, a genre or a composer of the library is listed and not played."))
            is Chosen.Station -> station(running, item.id)
        }
    }

    /**
     * A station, as the helper starts one since Dec 25, 2026: Music is handed the station's link,
     * with neither a stop nor a play after it. Nothing is looked up, so there is no `opening`:
     * the stages are `starting`, and then `playing` or `failed`.
     *
     * Music starts nothing anew for the link of the station that is on already, and does not say
     * which station is on. So the helper waits for a change, leaves Music with what it plays, and
     * ends the sequence as failed, in the words below. This Music is on a station while it plays
     * what was lined up for that station.
     *
     * Music's shuffle is left as it is, since a station has no order to keep, and a repeat of one
     * track is ended, as for every choice. What a station plays here is an album of the catalog
     * from its top. Not acted out: the link handed over once more to a Music that stands silent,
     * and the stop of a Music paused on a track.
     */
    private fun station(running: Run, id: String) = step(running, lag) {
        world.unfit()?.let { return@step end(running, it) }
        val plays = Shelf.stations[id] ?: return@step end(running, World.Refusal("badRequest", "play needs an item from a result."))
        log("A station was chosen.")
        say(running, "starting")
        endRepeatOfOne()
        if (stationOn == id && world.player == World.Player.Playing && world.song != null) {
            step(running, stationWait) {
                end(running, World.Refusal(if (saysMusicWentOn) "musicWentOn" else "playFailed", STATION_IS_ON), leftOn = world.song, namedInTheWords = false)
            }
            return@step
        }
        world.handOver(World.lined(plays), station = true)
        world.transport("play", null)
        stationOn = id
        announce()
        step(running, pace) {
            if (world.song == null) end(running, World.Refusal("playFailed", "Music did not start playing.")) else played(running)
        }
    }

    /**
     * A track or a playlist of the library is played directly: stop, the one play command, and a
     * wait for the position to move. `lined` is null for what Music no longer has, and `from` is
     * the place in it to begin at, counted from 0.
     *
     * Music is asked what there is to play before it is stopped, as the helper asks it since
     * Dec 22. With nothing to play the failure is the only event, Music is sent no command, and
     * what was playing goes on.
     *
     * Music's shuffle is set after that question and before the stop: on for a playlist asked for
     * `shuffled`, and off for every other choice. With nothing to play it is left as it was. Music
     * may have let it go by with a station on, and then the helper sets it once the playlist has
     * begun, and begins it again. Here it is set at once, whatever is on: what comes of it is the same.
     *
     * `oneTrack` is true when the choice named a track, which is then the one at `from`. A track
     * Music has no file for is not sent to Music: the failure is the only event, and what was
     * playing goes on. Music goes past a track that is not ticked and one it has no file for when
     * it plays a list, so neither is lined up. One that is not ticked and was chosen is sent like
     * any other, alone, and this Music is taken to play it. That was not tried at a Mac.
     *
     * A playlist chosen at its first track is played whole. One chosen further down is played
     * whole too where the helper has a way to go straight to the track, and so goes on after it.
     * Its first track is then on for a moment. With no such way the track plays by itself, and
     * Music stops after it, which is what Music's command for one track of a playlist does. That
     * is so as well for a further place of the track the playlist begins with: Music says the
     * same of both places, so the helper could not tell whether it had gone on.
     */
    private fun direct(running: Run, lined: List<Shelf.Owned>?, from: Int = 0, shuffled: Boolean = false, oneTrack: Boolean = false) = step(running, lag) {
        world.unfit()?.let { return@step end(running, it) }
        if (lined == null) return@step end(running, World.Refusal("playFailed", "Music no longer has what was chosen."))
        if (lined.isEmpty()) return@step end(running, World.Refusal("playFailed", "That playlist has no tracks to play."))
        if (oneTrack && lined[from].passedOver == Shelf.NO_FILE) return@step end(running, World.Refusal("playFailed", NO_FILE_FOR_IT))
        val heard = lined.filter { it.passedOver == null }
        // A playlist of nothing but tracks Music goes past: Music is told to play and starts nothing.
        if (heard.isEmpty() && !oneTrack) return@step end(running, World.Refusal("playFailed", "Music did not start playing."))
        world.shuffle = shuffled
        endRepeatOfOne()
        say(running, "starting")
        stationOn = null
        if (!oneTrack) return@step begin(running, heard) { played(running) }

        val chosen = lined[from]
        // The places are counted without the tracks that Music goes past.
        val before = lined.take(from).filter { it.passedOver == null }
        val goesOn = chosen.passedOver == null && (from == 0 || (hasTheWay && before.firstOrNull()?.persistentId != chosen.persistentId))
        if (!goesOn) return@step begin(running, listOf(chosen)) { played(running) }
        begin(running, heard) {
            if (before.isEmpty()) played(running)
            else goStraight(running, before.size) { begin(running, listOf(chosen)) { played(running) } }
        }
    }

    /** Hands Music tracks of the library, has it play, and goes on with `then` once it does. */
    private fun begin(running: Run, tracks: List<Shelf.Owned>, then: () -> Unit) {
        world.handOver(World.lined(tracks))
        world.transport("play", null)
        announce()
        step(running, pace) {
            if (world.song == null) end(running, World.Refusal("playFailed", "Music did not start playing.")) else then()
        }
    }

    /**
     * Has Music go straight to the track `places` further on than the one it has just begun, as
     * the helper does since Dec 26, 2026. When Music came to another track that one is stopped at
     * once, and `otherwise` is the way that is left. Not acted out: a Music that stays where it
     * is, which the helper tells once more.
     */
    private fun goStraight(running: Run, places: Int, otherwise: () -> Unit) {
        val reached = world.goOn(places)
        log("Music was told to go straight to a track $places places on, and ${if (reached) "did" else "went to another"}.")
        announce()
        step(running, pace) {
            if (reached) return@step played(running)
            world.stop()
            announce()
            otherwise()
        }
    }

    /**
     * A playlist's tracks in an order made up for one playing, as Music is taken to line them up
     * with its shuffle on. That was not seen in Music: the plan has it for a trial at a Mac. Every
     * other play here lines its tracks up in their own order, as the helper has it, which turns
     * Music's shuffle off before it plays what a `play` chose.
     *
     * The order made here is never the playlist's own where it has two tracks that differ, so
     * that a trial shows the difference. Music's may be the playlist's own by chance.
     */
    private fun shuffled(tracks: List<Shelf.Owned>): List<Shelf.Owned> {
        val mixed = tracks.shuffled(random)
        return if (mixed == tracks && tracks.distinct().size > 1) tracks.drop(1) + tracks.first() else mixed
    }

    /**
     * The album's page, stop, play. When Music starts another album the link is handed over once
     * more, as the helper does. The chosen track is then gone to in one step where `straight` is
     * true, and otherwise skipped to. An album whose track was not come to in that step is begun
     * again and skipped through, so `opening` and `starting` are said a second time.
     */
    private fun open(running: Run, album: Shelf.Album, skips: Int, again: Boolean, straight: Boolean) {
        say(running, "opening")
        step(running, if (again) pace * 3 else pace) {
            stationOn = null
            world.handOver(World.lined(album))
            say(running, "starting")
            world.transport("play", null)
            announce()
            step(running, pace) {
                val started = world.song
                when {
                    started == null -> end(running, World.Refusal("playFailed", "Music did not start playing."))
                    started.album == album.title && straight -> goStraight(running, skips) { open(running, album, skips, again = false, straight = false) }
                    started.album == album.title -> skip(running, skips, done = 0)
                    !again -> {
                        // The album before is stopped at once, and not left to play through the wait.
                        world.stop()
                        announce()
                        open(running, album, skips, again = true, straight = straight)
                    }
                    else -> end(running, World.Refusal("wrongTrack", "Music started another album than the one chosen."), leftOn = started)
                }
            }
        }
    }

    /** One skip at a time, until the chosen track is the current one. */
    private fun skip(running: Run, skips: Int, done: Int) {
        if (done == skips) {
            // Music says it is playing before any sound. The position moving is what says the track is heard.
            step(running, pace) { played(running) }
            return
        }
        say(running, "skipping") {
            put("track", done + 2)
            put("of", skips + 1)
        }
        world.transport("next", null)
        announce()
        step(running, pace) { skip(running, skips, done + 1) }
    }

    private fun played(running: Run) {
        sequence = null
        say(running, "playing")
        announce()
    }

    /**
     * Ends a sequence that did not play, with the reason, and with what Music is left on when that
     * is something else. `namedInTheWords` is false where the helper's words do not name it.
     */
    private fun end(running: Run, refusal: World.Refusal, leftOn: World.Song? = null, namedInTheWords: Boolean = true) {
        if (sequence === running) sequence = null
        val left = leftOn?.takeIf { namedInTheWords }?.let { " Music is on \"${it.title}\" from \"${it.album}\"." }.orEmpty()
        say(running, "failed") {
            put("reason", refusal.code)
            put("message", refusal.message + left)
            if (leftOn != null) {
                put("playingInstead", buildJsonObject {
                    put("title", leftOn.title)
                    put("album", leftOn.album)
                })
            }
        }
        announce()
    }

    /** A `play` event, to the handset that asked and to no other. */
    private fun say(running: Run, stage: String, more: JsonObjectBuilder.() -> Unit = {}) {
        if (clients[running.client.socket] !== running.client) return
        val event = buildJsonObject {
            put("type", "play")
            put("request", running.request)
            put("stage", stage)
            more()
        }
        running.client.socket.send(event.toString())
        val about = listOfNotNull(event.whole("track")?.let { "track $it of ${event.whole("of")}" }, event.text("reason")).joinToString(", ")
        log("Play ${running.request}: $stage${if (about.isEmpty()) "" else ", $about"}.")
    }

    /** The next step of a sequence, unless the turn has moved on by then. */
    private fun step(running: Run, after: Long, action: () -> Unit) = later(after) {
        if (sequence === running) action()
    }

    /**
     * A choice ends a repeat of one track, as the helper has it since Dec 23, 2026: whoever chooses
     * an album or a playlist does not mean its first track without end. It is done where the
     * shuffle is set, once there is known to be something to play. A repeat of everything is left
     * as the listener has it.
     */
    private fun endRepeatOfOne() {
        if (!knowsRepeat || world.repeat != "one") return
        world.repeat = "off"
        log("Music's repeat was at one, and was turned off before the choice plays.")
    }

    /** The state as this helper sends it. One built before Shuffle does not say how Music's shuffle stands, nor one built before Dec 23, 2026 how its repeat does. */
    private fun state(): JsonObject {
        val state = world.state(
            shuffleSaid = knowsShuffle, repeatSaid = knowsRepeat, starSaid = knowsStar,
            opens = opensMusic, levelSaid = passesTheLevelOn, matchSaid = passesTheMatchOn, masterSaid = passesTheMasterOn,
            station = tellsOfStations && stationOn != null,
        )
        val (text, over) = standstill()?.takeIf { goesPast } ?: return state
        return JsonObject(
            state + ("standstill" to buildJsonObject {
                put("text", text)
                put("over", over)
            }),
        )
    }

    /**
     * Opens Music behind what is in front, and plays nothing. The answer says that macOS was
     * asked. The state says when Music is there, a moment later and then once it answers.
     */
    private fun openMusic(client: Client, id: Int) {
        when {
            !opensMusic -> fail(client, id, "badRequest", "The helper does not know the request \"openMusic\".")
            world.musicRunning -> {
                log("A remote asked for Music to be opened. It is open already.")
                reply(client, id)
            }
            !macOpensMusic -> {
                log("A remote asked for Music to be opened, and macOS did not open it.")
                fail(client, id, "musicNotOpened", "macOS did not open Music. It has to be opened at the Mac.")
            }
            else -> {
                log("A remote asked for Music to be opened. ${if (isOpening) "It is being opened already." else "macOS was asked."}")
                reply(client, id)
                if (isOpening) return
                isOpening = true
                later(openingTakes) {
                    isOpening = false
                    world.musicRunning = true
                    val silent = startingTakes
                    if (silent > 0) world.musicAnswers = false
                    announce()
                    if (silent > 0) later(silent) {
                        world.musicAnswers = true
                        announce()
                    }
                }
            }
        }
    }

    /** The commands after which Music still reports its old state. A look that comes by itself says nothing meanwhile. */
    private var old = 0

    /** Answers a setting of Music's that is as it was asked for. The state follows. */
    private fun done(client: Client, id: Int) {
        reply(client, id)
        announceLater()
    }

    /**
     * Answers a setting that Music let go by. The helper asks Music for a second how it stands,
     * with every other command waiting behind that, and refuses it in words. Here nothing waits.
     */
    private fun wentBy(client: Client, id: Int, words: String) {
        if (!saysWhatGoesBy) return done(client, id)
        later(settingWait) { fail(client, id, "playFailed", "$words while ${if (world.song == null) "nothing plays" else "this plays"}.") }
    }

    /** Sends the changed state once [lag] has gone by. */
    private fun announceLater() {
        old += 1
        later(lag) {
            old -= 1
            announce()
        }
    }

    /** Sends the state to every handset when a listener would see a difference. */
    /**
     * Answers with the words of the track that Music is on. Music is asked for nothing, so they come
     * while it stands still, and while a play sequence is under way. What was looked up before goes
     * to every remote, and the service is asked for one alone whose listener said that it may be.
     */
    private fun lyrics(client: Client, id: Int, ref: String, may: Boolean) {
        if (words == Words.Nobody) {
            fail(client, id, "lyricsUnavailable", "This helper has no way to look lyrics up.")
            return
        }
        fun hasGoneBy(): Boolean {
            world.settle()
            return world.artworkRef() != ref
        }
        val song = if (hasGoneBy()) null else world.song
        if (song == null) {
            fail(client, id, "wrongTrack", "Music has gone on to another track.")
            return
        }
        val key = listOf(song.title, song.artist, song.album, song.duration)
        val had = sung[key]
        when {
            had != null -> reply(client, id) { put("lyrics", had) }
            !may -> fail(
                client, id, "lyricsNotAllowed",
                "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it.",
            )
            tick() < wordsLeftAloneUntil -> notNow(client, id)
            key in waitForWords -> waitForWords.getValue(key).add(client to id)
            else -> {
                waitForWords[key] = arrayListOf(client to id)
                lookups += 1
                val has = words
                later(wordsTake) {
                    val waited = waitForWords.remove(key).orEmpty()
                    when {
                        has == Words.Down -> {
                            wordsLeftAloneUntil = tick() + leftAloneFor * 1_000L
                            log("The words of a track could not be had. Whoever has them is left alone for $leftAloneFor seconds.")
                            for ((who, asked) in waited) notNow(who, asked)
                        }
                        hasGoneBy() -> for ((who, asked) in waited) fail(who, asked, "wrongTrack", "Music has gone on to another track.")
                        else -> {
                            val found = written(has, song.duration)
                            sung[key] = found
                            log("The words of a track were looked up, for a remote that said they may be. Lines: ${(found["lines"] as JsonArray).size}.")
                            for ((who, asked) in waited) reply(who, asked) { put("lyrics", found) }
                        }
                    }
                }
            }
        }
    }

    /** That the service is left alone, and for how many seconds more. */
    private fun notNow(client: Client, id: Int) = fail(client, id, "lyricsUnavailable", "The lyrics could not be looked up just now.") {
        put("retryAfter", ((wordsLeftAloneUntil - tick() + 999) / 1_000).coerceAtLeast(1))
    }

    /** The words as the reply to `lyrics` has them. Where none are known nobody is named beside them. */
    private fun written(has: Words, duration: Double): JsonObject = buildJsonObject {
        val lines = when (has) {
            Words.Timed -> MadeUpWords.timed(duration)
            Words.Plain -> MadeUpWords.plain()
            else -> emptyList()
        }
        put("from", LRCLIB)
        if (lines.isNotEmpty() || has == Words.Unsung) put("credit", CREDIT)
        put("lines", buildJsonArray {
            for (line in lines) {
                add(buildJsonObject {
                    line.at?.let { put("at", it) }
                    put("text", line.text)
                })
            }
        })
        if (has == Words.Unsung) put("instrumental", true)
    }

    private fun announce() {
        val state = state()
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

    private fun later(after: Long, action: () -> Unit) {
        try {
            thread.schedule({ guarded(action) }, after, TimeUnit.MILLISECONDS)
        } catch (_: RejectedExecutionException) {
            // Stopped: nobody is left to answer.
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
        /** The one service that a remote may say yes to. The stand-in asks nobody: the words are made up, in [MadeUpWords]. */
        const val LRCLIB = "lrclib"

        /** How long nobody listens while the helper is put on the Mac anew, in milliseconds. */
        const val AWAY = 1_300L

        /** What stands beside the words: that they are made up. */
        const val CREDIT = "Made-up lyrics, from the stand-in"

        /** How long the made-up service takes to answer, in milliseconds. */
        const val WORDS_TAKE = 300L

        /** The helper's words for a track Music has no file for, to a `play` and to a `playNext` alike. */
        const val NO_FILE_FOR_IT = "Music has no file for that track, and does not play it. Nothing was sent to Music."

        /** The helper's version is `0.2.0`. The stand-in says what it is, wherever that version is shown. */
        const val VERSION = "0.2.0 stand-in"

        /** A made-up commit, in the form the helper's build gives one: the first seven characters of its name. */
        const val COMMIT = "0a1b2c3"
        const val DEFAULT_PORT = 47_826
        const val PAIRING_LASTS = 120_000L
        const val MOST_WRONG_TRIES = 5
        const val MOST_HANDSETS = 16

        /** The most requests one connection may send in two seconds. */
        const val MOST_REQUESTS = 40

        /** The helper's words where it cannot read its list of the paired remotes: to a remote that says hello, and at the Mac to whoever opens a pairing. */
        const val LIST_NOT_READ = "The helper cannot read its list of remotes on the Mac. It lets none in until it can, and tries each time one asks."
        const val NO_PAIRING = "The helper cannot read its list of remotes on the Mac. No remote can be paired until it can."

        /** The helper's words to a remote that it did not pair, since it could not write the list with that one on it. */
        const val LIST_NOT_WRITTEN = "The helper could not write its list of remotes on the Mac. No remote was paired."

        /** The helper's words for a track that Music came to and does not play, and for a Music that has let go of it. */
        const val DOES_NOT_PLAY = "Music came to this track and does not play it. Play goes on to the next one."
        const val HAS_STOPPED = "Music did not play its next track, and has stopped. Choose something to play."

        /** Made-up words for a Music that went on after such a track by itself. A helper that does that would have its own. */
        const val WENT_ON = "Music came to a track and did not play it, and went on to the next one."

        /** The helper's words for a station that was on already. */
        const val STATION_IS_ON = "Music goes on with what it was playing. It does that when the station chosen is on already."

        /** How many tracks of an album come before the chosen one, at the least, where the helper goes straight to it. */
        const val STRAIGHT_FROM = 2

        /** What the name of an album's cover begins with. The album's number follows. */
        const val COVER = "cover-"

        /** What the name of a cover begins with that is known by an artist and an album alone. */
        const val WORDS = "words-"

        /** How many of a minute's searches the covers leave to whoever types. */
        const val LEFT_TO_TYPING = 8

        /** How long the service takes to find a cover by its words, in milliseconds: the middle of nineteen askings on Dec 26, 2026. */
        const val COVER_TAKES = 500L

        /** How many albums one question has at most, where they are asked for by their numbers. */
        const val ALBUMS_AT_ONCE = 100

        /** How many seconds later a search may have the originals whose lists did not come in time. The protocol's figure. */
        const val LISTS_LATE = 3

        /** What Music lists the helper as, below Devices in its sidebar. */
        const val REMOTE = "RateCue Remote"

        /** The most lines `upNext` is answered with. */
        const val MOST_UP_NEXT = 50

        /** What the name of a track's picture begins with, in the state. Music's number for the track follows. */
        const val TRACK = "track-"

        /** How long a slow Music takes to make a mark, in milliseconds: what was seen on Dec 24, 2026. */
        const val STAR_TAKES = 4_500L

        /** How long Music takes to have a track in the library, in milliseconds: between four and six seconds on Dec 24, 2026. */
        const val LIBRARY_TAKES = 5_000L

        /** The same for a Music that is late with it: longer than the helper waits. */
        const val LIBRARY_LATE = 14_000L

        /** How long the helper looks for a track in the playlist that Music was told to add it to, in milliseconds, and a Music that takes longer. */
        const val PLAYLIST_WITHIN = 2_000L
        const val PLAYLIST_LATE = 3_000L

        /** The helper's words where Music was told to add a track and the playlist does not show it. */
        const val ADD_NOT_SEEN = "Music was told to add the track and gave no error, and the playlist does not show it. Look there before adding it again."

        /** The helper's words where macOS has not let it use Music's window, which are its longest for something chosen to play, and where macOS is still asking. */
        const val WINDOW_SHUT = "macOS has not let the helper use Music's window, where a track is put next. It is allowed at the Mac, in Privacy & Security: under System & App Protection Override on macOS 27.3, and under Accessibility before it."
        const val WINDOW_WITHHELD = "macOS is keeping the helper from Music's window, where a track is put next. Its question about RateCue Remote Helper and Music may be waiting on the Mac's screen."

        /** How long the helper waits for Music to have the track in the library before it answers that it was not there. */
        const val LIBRARY_WITHIN = 12_000L

        /** The version of the newer helper that the check for updates finds, where it finds one, and when every made-up release was published. */
        const val NEWER_VERSION = "0.3.4"

        /** The version and the commit of the app it finds, unless another is named. No build of the app says a later version. */
        const val LATER_APP = "9.0.0"
        const val LATER_APP_COMMIT = "1234abc"
        const val PUBLISHED = "2026-12-24T17:00:05.000Z"

        /** One for each handset that can be paired, and four besides. */
        const val MOST_CONNECTIONS = MOST_HANDSETS + 4

        /** The most connections at once that have not said hello. */
        const val MOST_STRANGERS = 8
        const val HELLO_WITHIN = 5_000L

        /** The helper's own limit on what it asks Apple's search service: 20 searches in 60 seconds. */
        const val MOST_SEARCHES = 20
        const val SEARCHES_WITHIN = 60_000L

        /** How many answers the helper keeps, and for how long, so that the same question is not asked twice. */
        const val MOST_ANSWERS_KEPT = 40
        const val ANSWERS_KEPT_FOR = 300_000L

        /** The most lines of a list the helper sends in one answer, and how many playlists it keeps read. */
        const val LONGEST_PAGE = 200
        const val PLAYLISTS_KEPT = 8

        /** Music's lasting identifiers are 16 hexadecimal digits. Nothing else is taken for one. */
        private fun isPersistentId(text: String): Boolean = text.length == 16 && text.all { it in '0'..'9' || it in 'A'..'F' }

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
