// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.standin

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonObjectBuilder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * A made-up Mac for the app to talk to: Music with an album lined up, and RateCue's report of what
 * plays. Nothing here plays audio or knows a real format. It exists so that the app can be built
 * and tested where there is no Mac, and so that every state the screen has to show can be called up.
 *
 * What Music can be handed to play is on the [Shelf].
 *
 * The state is put together as the helper puts it together, in `StateBuilder` of `RemoteCore`.
 * It is used from one thread.
 */
class World(private val clock: () -> Long = System::currentTimeMillis) {
    enum class Player(val wire: String) { Stopped("stopped"), Playing("playing"), Paused("paused") }

    /** How sure RateCue says it is, in RateCue's own levels and words. */
    enum class Report(val level: String, val words: String) {
        Verified("verified", "Verified source format"),
        DecoderConfirmed("decoderConfirmed", "Confirmed by Music's decoder"),
        DecoderReported("decoderReported", "Music's decoder report, unconfirmed"),
        Estimated("estimated", "Music-reported rate, unverified");

        val confirmed: Boolean get() = this == Verified || this == DecoderConfirmed
    }

    /** One track as Music has it lined up. `bitDepth` is null for a lossy stream, and `atmos` names such a stream as Dolby Atmos. */
    class Song(
        val title: String,
        val artist: String,
        val album: String,
        val duration: Double,
        val rateHz: Int,
        val bitDepth: Int?,
        val atmos: Boolean = false,
        /** False for a track of the listener's library. */
        val fromCatalog: Boolean = true,
    ) {
        val lossy: Boolean get() = bitDepth == null
    }

    /** How a track was mastered, in the numbers of Music's log: how loud it is and its loudest passage in LUFS, and how high its peaks go in decibels from full scale. */
    class Master(val loudness: Double, val truePeak: Double? = null, val loudestPassage: Double? = null) {
        /** What Music turns such a track to where it evens out how loud the tracks are, in percent. */
        val evened: Int get() = (100 * 10.0.pow((EVENED_TO - loudness) / 20)).roundToInt()
    }

    /** Why Music would not do as asked: an error of the protocol, and words for the screen. */
    class Refusal(val code: String, val message: String)

    /** What Music has lined up: the album, the playlist or the one track it was last handed. It starts with an album. */
    var songs: List<Song> = lined(Shelf.first)
        private set

    /**
     * Music's own number for the first of [songs], by which a track's picture is asked for. On the
     * Hi-Fi Mac each track Music played from the catalog had a higher number than the one before.
     * Here whatever Music is handed is numbered anew.
     */
    private var firstNumber = 13_974


    /** False when Music has no picture for what it plays, which the Hi-Fi Mac's Music was seen to say of some tracks. */
    var hasPictures = true

    /**
     * True when a track put next has the picture of what played as it was put in, and keeps it.
     * Music gave the helper such pictures for tracks of the catalog in the trials, and the helper
     * hands them on for a track whose album it has not looked up, as after it was started again.
     */
    var carriesPictures = false

    /** The tracks put next while [carriesPictures] was set, each with what played then and its place. */
    private val carried = java.util.IdentityHashMap<Song, Pair<Int, Song>>()

    /** The tracks that were put next, each by itself: the same song may be lined up twice. */
    private val wasPutNext = java.util.Collections.newSetFromMap(java.util.IdentityHashMap<Song, Boolean>())

    /**
     * True when Music goes on by itself after the last of [songs], as its Autoplay has it: with an
     * album of its own picking. While everything repeats nothing is picked, for there is no last track.
     */
    var autoplay = false
    private val picked = lined(Shelf.catalog[2])

    /**
     * True when Music goes on with what it had and not with what it is handed. In the trials on the
     * Hi-Fi Mac a link had twice in twenty not taken when play was sent, and Music started the
     * album its page still showed.
     */
    var keepsWhatItHad = false

    /**
     * True when Music goes to another track than the one it is told to go straight to. The real
     * one was not seen to do so. The helper looks, and has other ways then.
     */
    var strays = false

    var musicRunning = true

    /** False when macOS has refused the helper control of Music. */
    var musicAllowed = true

    /** False when Music's scripting fails or times out. */
    var musicAnswers = true
    var player = Player.Paused
        private set

    /** The current track, as an index into [songs]. Null when Music has none. */
    var index: Int? = 2
        private set
    private var position = 12.5
    private var positionAt = clock()
    var volume = 100

    /**
     * Music's own shuffle, a setting for its library that stays as it was last set. The helper
     * turns it on for a playlist asked for shuffled and off before it plays any other choice, the
     * `shuffle` request sets it, and so does a person at the Mac. Setting it lines nothing up anew
     * here: what Music has lined up stays in the order it was handed in.
     */
    var shuffle = false

    /** True while what Music was last handed is a station or an album of Apple Music, and not of the library. Its stop changes nothing of that. */
    private var isOnAppleMusic = true

    /**
     * What Music says of its shuffle. With a station or an album of Apple Music it says "off",
     * whatever the setting is, as the Hi-Fi Mac's Music did on Dec 25, 2026.
     */
    val saysItShuffles: Boolean get() = shuffle && !isOnAppleMusic

    /**
     * The shuffle as the helper sends it. False when Music let it go by, as that Mac's did while a
     * station played. That it does so with an album of Apple Music too was not tried, and is
     * taken from what it says of the setting then.
     */
    fun sendShuffle(on: Boolean): Boolean {
        if (isOnAppleMusic) return false
        shuffle = on
        return true
    }

    /**
     * Music's own repeat: `off`, `one` or `all`. A setting that stays as it was last set, by the
     * `repeat` request or by a person at the Mac. At `one` a track that ends begins again, and a
     * skip still goes on to the next. At `all` what is lined up begins again after its last track.
     * Since Dec 23, 2026 the helper turns a repeat of one off before it plays what a handset chose.
     */
    var repeat = "off"

    /** False for a Music that lets a repeat go by, as it does a shuffle. The real one was not seen to do so, and the helper has words for it. */
    var takesRepeat = true

    /** The repeat as the helper sends it. False when Music let it go by. */
    fun sendRepeat(mode: String): Boolean {
        if (!takesRepeat) return false
        settle()
        repeat = mode
        return true
    }

    /** True when the helper's own setting allows a volume other than 100. */
    var sliderAllowed = false

    /** True while what Music was last handed is a station. */
    private var isStation = false

    /** What Music turns every track to, in percent, whatever it plays. Null while it goes by the rule of [level]. */
    var levelOfAll: Int? = null

    /** False for a RateCue up to 0.10.2, whose status does not have [level]. */
    var saysLevel = true

    /**
     * What Music turns the track to by itself, in percent, and 100 where it leaves the track
     * alone. It evens out how loud the tracks of a station are, each by how loud it was mastered,
     * and leaves those of an album and of a playlist alone. A track put next in a station is left
     * alone too, and so is the one before it from that moment on. That is how the Hi-Fi Mac's
     * Music had it on Dec 26, 2026, with Sound Check off in its settings. Null with no track, and
     * where RateCue does not say.
     */
    val level: Int?
        get() {
            val place = index?.takeIf { saysLevel } ?: return null
            levelOfAll?.let { return it }
            val isLeftAlone = !isStation || songs.subList(place, minOf(place + 2, songs.size)).any { it in wasPutNext }
            return if (isLeftAlone) 100 else mastering(songs[place]).evened
        }

    /** How every track was mastered, whatever Music plays. Null while each of them has a master of its own. */
    var masterOfAll: Master? = null

    /** False for a RateCue up to 0.11.3, whose status does not have [master]. */
    var saysMaster = true

    /**
     * How the track was mastered. Music's log has it for the tracks of an album too, which Music
     * leaves alone. Null with no track, and where RateCue does not say.
     */
    val master: Master? get() = index?.takeIf { saysMaster }?.let { mastering(songs[it]) }

    /** Where a level was set for every track, the master is one that Music would turn to it, with peaks that go to full scale. */
    private fun mastering(song: Song): Master {
        masterOfAll?.let { return it }
        val level = levelOfAll ?: return MASTERS[Math.floorMod(song.title.hashCode(), MASTERS.size)]
        fun tenth(number: Double) = (number * 10).roundToInt() / 10.0
        val loudness = tenth(EVENED_TO - 20 * log10(level / 100.0))
        return Master(loudness, truePeak = 0.5, loudestPassage = tenth(loudness + 3.6))
    }

    var rateCueRunning = true
    var report = Report.DecoderConfirmed

    /** True while RateCue is set to change the device's format itself. */
    var switchesDevice = true

    /** True while the device stays at the format it has, whatever RateCue sets it to, as one does that does not offer the rate. */
    var deviceStays = false

    /**
     * RateCue's option to set the device to 24 bits for a track whose level Music changes, so that
     * the changed samples keep their detail. It is off unless the listener turns it on.
     */
    var makesRoom = false

    /** False for a RateCue up to 0.11.0, whose status does not say whether the device has the track's format. */
    var saysMatch = true
    var otherRateSwitcher = false
    var logHelperRunning = true
    private var deviceRateHz = 44_100
    private var deviceBitDepth = 24

    /**
     * The one bit depth the device offers, whatever the track has: a DAC with 16 bits alone, or one
     * with 24 and no fewer. Null for one that offers every track's depth. RateCue has nothing to
     * change on such a device once it is at the track's rate. From its 0.11.5 its words say what the
     * device has then, where up to 0.11.4 they said that it matches the track's format.
     */
    var deviceOffers: Int? = null

    /** False for a device that does not say which bit depth it has. */
    var deviceSaysDepth = true

    /** The bit depth the device says it has. */
    private val deviceDepth: Int? get() = if (deviceSaysDepth) deviceOffers ?: deviceBitDepth else null

    val song: Song? get() = index?.let(songs::get)

    /** Music "paused" with nothing loaded, where stop and play do nothing. Seen twice in the M1 trials. */
    val stuck: Boolean get() = player == Player.Paused && index == null

    /** The track Music came to by itself and does not play. */
    private var unplayed: Song? = null

    /** True while Music stands at the beginning of a track it came to by itself and does not play. */
    val halted: Boolean get() = player == Player.Paused && position == 0.0 && unplayed != null && song === unplayed

    /** Brings the position, the track and the device up to the present. */
    fun settle() {
        val now = clock()
        if (player == Player.Playing) {
            var at = position + (now - positionAt) / 1000.0
            var current = index
            while (current != null && at >= songs[current].duration) {
                at -= songs[current].duration
                // The one track again, as Music's repeat at One has it.
                current = if (repeat == "one") current else after(current)
            }
            if (current == null) {
                player = Player.Stopped
                at = 0.0
            }
            index = current
            position = at
        }
        positionAt = now
        val playing = song
        if (rateCueRunning && switchesDevice && !deviceStays && player == Player.Playing && playing != null) {
            deviceRateHz = playing.rateHz
            // For a lossy stream RateCue sets the device's rate and leaves its bit depth alone.
            playing.bitDepth?.let { deviceBitDepth = if (hasRoom) maxOf(it, 24) else it }
        }
    }

    /** True where RateCue wants more bits than the track has, since Music changes the track's level. */
    private val hasRoom: Boolean get() = makesRoom && (level ?: 100) != 100

    /** The place of the track after the one at `place`, when that ends or is skipped. Null when play ends there. */
    private fun after(place: Int): Int? {
        if (place + 1 >= songs.size && autoplay && repeat != "all") songs = songs + picked
        return when {
            place + 1 < songs.size -> place + 1
            repeat == "all" -> 0
            else -> null
        }
    }

    /** One track that comes after the one Music has, and which part of its list it stands in. */
    class Coming(val song: Song, val part: Part) {
        enum class Part { PutNext, Follows, Autoplay }
    }

    /**
     * What Music has after the track that plays, the next one first: what was put next, the rest
     * of what it was handed, and what its Autoplay picked. Empty with no track.
     */
    fun upNext(): List<Coming> {
        settle()
        val current = index ?: return emptyList()
        val rest = songs.drop(current + 1).map { Coming(it, if (it in wasPutNext) Coming.Part.PutNext else Coming.Part.Follows) }
        return if (autoplay && repeat != "all") rest + picked.map { Coming(it, Coming.Part.Autoplay) } else rest
    }

    /** Why Music cannot be asked anything, in the helper's words. Null when it can. */
    fun unasked(): Refusal? = when {
        !musicRunning -> Refusal("musicNotRunning", "Music is not open on the Mac.")
        !musicAllowed -> Refusal("musicRefused", "macOS has not let the helper control Music. Allow it under Privacy & Security, Automation.")
        // The helper knows already that Music is silent, and says at once that it sent nothing.
        !musicAnswers -> Refusal("musicTimeout", "Music is not answering. Nothing was sent to it.")
        else -> null
    }

    /** Why Music would not start what it is handed: the helper looks before it begins a play sequence. Null when it would. */
    fun unfit(): Refusal? {
        unasked()?.let { return it }
        settle()
        return when {
            volume == 0 -> Refusal("musicVolumeZero", "Music's own volume is at 0, and Music does not start playing there. Set it to 100%.")
            stuck -> Refusal(
                "musicNotResponding",
                "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself brought it back.",
            )
            else -> null
        }
    }

    /**
     * Hands Music something else to play and stops it, as a play sequence does before it sends
     * play. Music keeps what it had while [keepsWhatItHad] is set. `station` is true for the
     * tracks of a station.
     */
    fun handOver(lined: List<Song>, station: Boolean = false) {
        stop()
        if (!keepsWhatItHad) {
            firstNumber += songs.size + 11
            carried.clear()
            wasPutNext.clear()
            songs = lined
            isOnAppleMusic = lined.firstOrNull()?.fromCatalog == true
            isStation = station
        }
    }

    /**
     * Goes straight to the track `places` further on in what is lined up, as Music does for one
     * of its remotes, and says whether it came to that one. What follows the track stays lined
     * up behind it. While [strays] is set Music goes to the track beside it.
     */
    fun goOn(places: Int): Boolean {
        settle()
        val meant = (index ?: return false) + places
        val reached = if (!strays) meant else if (meant + 1 < songs.size) meant + 1 else meant - 1
        if (reached in songs.indices) {
            index = reached
            position = 0.0
        }
        settle()
        return index == meant
    }

    /**
     * Puts a track after the one Music has, as Music's own Play Next does: what was lined up goes
     * on after it, and nothing that plays is touched. False when Music has no track to put it after.
     */
    fun putNext(song: Song): Boolean {
        settle()
        val current = index ?: return false
        if (carriesPictures) carried[song] = current to songs[current]
        wasPutNext.add(song)
        songs = songs.subList(0, current + 1) + song + songs.subList(current + 1, songs.size)
        return true
    }

    /** Stops Music. Stopped, it has no current track, and play begins with the first of [songs]. */
    fun stop() {
        settle()
        player = Player.Stopped
        index = null
        position = 0.0
        unplayed = null
    }

    /**
     * Has Music come to the next track by itself and not play it: it stands at the track's
     * beginning, paused. The one on the Hi-Fi Mac did so on Dec 27, 2026, after Apple's store had
     * answered it with an error. False where no track comes next.
     */
    fun halt(): Boolean {
        settle()
        index = after(index ?: return false) ?: return false
        position = 0.0
        player = Player.Paused
        unplayed = song
        return true
    }

    /** One of Music's transport commands. Null when Music did as asked. */
    fun transport(action: String, to: Double?): Refusal? {
        unasked()?.let { return it }
        settle()
        val starts = action == "play" || (action == "playpause" && player != Player.Playing)
        if (starts && volume == 0) {
            return Refusal("musicVolumeZero", "Music's own volume is at 0, and Music does not start playing there. Set it to 100%.")
        }
        if (starts && stuck) {
            return Refusal(
                "musicNotResponding",
                "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself brought it back.",
            )
        }
        when (action) {
            "play" -> play()
            "pause" -> if (player == Player.Playing) player = Player.Paused
            "playpause" -> if (player == Player.Playing) player = Player.Paused else play()
            "next" -> {
                val current = index ?: return null
                position = 0.0
                // A skip goes on to the next track with the repeat at One too, as the owner heard on Dec 22.
                index = after(current)
                if (index == null) player = Player.Stopped
            }
            "back" -> {
                val current = index ?: return null
                if (position <= 3.0 && current > 0) index = current - 1
                position = 0.0
            }
            "previous" -> {
                val current = index ?: return null
                if (current > 0) index = current - 1
                position = 0.0
            }
            "seek" -> {
                val current = song ?: return null
                position = (to ?: 0.0).coerceIn(0.0, current.duration)
            }
            else -> return Refusal("badRequest", "transport has no action \"${action.take(40)}\".")
        }
        settle()
        return null
    }

    private fun play() {
        // Music does not start an empty playlist.
        if (songs.isEmpty()) return
        // Told to play the track it had an error with, the one on the Hi-Fi Mac stopped and let go of it.
        if (halted) return stop()
        if (index == null) {
            index = 0
            position = 0.0
        }
        player = Player.Playing
    }

    /** Sets Music's own volume. Only 100 is accepted unless the slider is allowed. */
    fun setVolume(percent: Int): Refusal? {
        if (percent !in 0..100) return Refusal("badRequest", "musicVolume needs a percent from 0 to 100.")
        if (percent != 100 && !sliderAllowed) {
            return Refusal("volumeLocked", "Music's volume is set to 100% only, unless the volume slider is turned on in the helper's settings.")
        }
        if (!musicRunning) return Refusal("musicNotRunning", "Music is not open.")
        volume = percent
        return null
    }

    /** Leaves Music "paused" with nothing loaded. */
    fun stick() {
        settle()
        index = null
        position = 0.0
        player = Player.Paused
    }

    fun quitMusic() {
        settle()
        musicRunning = false
        player = Player.Stopped
        index = null
        position = 0.0
    }

    /**
     * The tracks the listener has marked as favorites, with Music's star, each by its title, its
     * artist and its album. The `favorite` request marks the one that plays or takes its mark off,
     * as a person at the Mac can. It is the one thing a handset changes in this library.
     */
    private val starred = hashSetOf("Three to Get Ready\nThe Dave Brubeck Quartet\nTime Out")

    /** False when Music does not say whether a track is a favorite. The state then leaves it out. */
    var saysFavorites = true

    private fun starOf(song: Song) = song.title + "\n" + song.artist + "\n" + song.album

    /** Whether the track that plays is a favorite. Null with no track. */
    val favorite: Boolean? get() = song?.let { starOf(it) in starred }

    /** Marks a track as a favorite, or takes the mark off: the one that plays, unless another is given. */
    fun mark(on: Boolean, of: Song? = song) {
        val playing = of ?: return
        if (on) starred.add(starOf(playing)) else starred.remove(starOf(playing))
        // Music puts a starred track in the library by itself, and leaves it there when the star goes.
        if (on) takenIn.add(starOf(playing))
    }

    /**
     * The tracks of Apple Music that Music has put in the library since the stand-in began, each
     * by its title, its artist and its album: one that was starred, and one that was asked into
     * the library so that a playlist could have it.
     */
    private val takenIn = HashSet<String>()

    /**
     * Whether the library has a track, by its title, its artist and its album. Music adds no
     * track to a playlist from outside the library: on Dec 24, 2026 it refused one with an error.
     */
    fun inLibrary(song: Song): Boolean =
        !song.fromCatalog || starOf(song) in takenIn ||
            Shelf.library.any { it.title == song.title && it.artist == song.artist && it.album == song.album }

    /** Puts a track of Apple Music in the library, as Music does when it is asked to. */
    fun takeIn(song: Song) {
        takenIn.add(starOf(song))
    }

    /**
     * The tracks that were added to the listener's playlists, by the playlist's identifier, after
     * the tracks each began with. `addToPlaylist` adds the track that plays, as a person at the
     * Mac can. It is the second thing a handset changes in this library.
     */
    private val added = HashMap<String, MutableList<Shelf.Owned>>()

    /** False when Music will not add a track to a playlist, and gives an error for it. */
    var addsTracks = true

    private fun asItIsNow(playlist: Shelf.Playlist): Shelf.Playlist =
        added[playlist.persistentId]?.let { Shelf.Playlist(playlist.persistentId, playlist.title, playlist.tracks + it, playlist.takesTracks) } ?: playlist

    /** The listener's playlists as Music has them now, each with what was added to it. */
    fun playlists(): List<Shelf.Playlist> = Shelf.playlists.map(::asItIsNow)

    /** One of them. Null for a playlist Music does not have. */
    fun playlist(persistentId: String): Shelf.Playlist? = Shelf.playlist(persistentId)?.let(::asItIsNow)

    /** Whether the playlist has a track, the one that plays unless another is given. It is told by its title, its artist and its album. */
    fun has(playlist: Shelf.Playlist, of: Song? = song): Boolean {
        val playing = of ?: return false
        return playlist.tracks.any { it.title == playing.title && it.artist == playing.artist && it.album == playing.album }
    }

    /** Adds a track to the end of the playlist, the one that plays unless another is given, and gives how many tracks the playlist then has. */
    fun add(to: Shelf.Playlist, of: Song? = song): Int {
        val playing = of ?: return to.tracks.size
        val into = added.getOrPut(to.persistentId) { mutableListOf() }
        // An identifier of the library's kind, 16 hexadecimal digits, that no track of the shelf has.
        val id = "ADDED" + (added.values.sumOf { it.size } + 1).toString(16).uppercase().padStart(11, '0')
        into.add(Shelf.Owned(id, playing.title, playing.artist, playing.album, playing.duration, playing.rateHz, playing.bitDepth))
        return to.tracks.size + 1
    }

    /**
     * Whose picture Music gives for the track that plays, and that track's place: its own, or
     * those of what played as it was put next. Null with no track.
     */
    fun pictured(): Pair<Int, Song>? {
        val at = index ?: return null
        val playing = songs[at]
        return carried[playing] ?: (at to playing)
    }

    /** What to ask `artwork` for: it changes when the track does. */
    fun artworkRef(): String? = index?.let { "track-${firstNumber + it}" }

    /**
     * The whole state, as the helper sends it. `shuffleSaid` is false for a helper built before the
     * state said how Music's shuffle stands, and `repeatSaid` for one built before it said how
     * Music's repeat stands, and `starSaid` for one built before it said whether the track is a
     * favorite. `opens` is false for one built before it opened Music for a handset,
     * `levelSaid` for one built before it passed on what Music turns the track to, `matchSaid`
     * for one built before it passed on whether the device has the track's format, and
     * `masterSaid` for one built before it passed on how the track was mastered. `station` is true
     * where the helper knows that a station plays, and says so.
     */
    fun state(
        shuffleSaid: Boolean = true,
        repeatSaid: Boolean = true,
        starSaid: Boolean = true,
        opens: Boolean = true,
        levelSaid: Boolean = true,
        matchSaid: Boolean = true,
        masterSaid: Boolean = true,
        station: Boolean = false,
    ): JsonObject {
        settle()
        val readable = musicRunning && musicAllowed && musicAnswers
        val notices = ArrayList<String>()
        if (musicRunning && musicAllowed && !musicAnswers) notices.add("musicNotAnswering")
        val playing = if (readable) song else null
        val shownPlayer = if (readable) player else Player.Stopped

        return buildJsonObject {
            put("at", stamp(clock()))
            putJsonObject("music") {
                put("running", musicRunning)
                put("allowed", musicAllowed)
                put("player", shownPlayer.wire)
                if (readable) put("volume", volume)
                // It is RateCue's, and goes with the track.
                if (playing != null && rateCueRunning && levelSaid) level?.let { put("soundCheckLevel", it) }
                if (playing != null && station) put("station", true)
                if (readable && shuffleSaid) put("shuffle", saysItShuffles)
                if (readable && repeatSaid) put("repeat", repeat)
                if (opens && !musicRunning) put("canOpen", true)
            }
            if (playing != null) {
                putJsonObject("track") {
                    put("title", playing.title)
                    put("artist", playing.artist)
                    put("album", playing.album)
                    put("duration", playing.duration)
                    put("position", position)
                    put("positionAt", stamp(positionAt))
                    put("from", if (playing.fromCatalog) "catalog" else "library")
                    put("artwork", artworkRef())
                    if (starSaid && saysFavorites) put("favorite", starOf(playing) in starred)
                }
            }
            // RateCue's as well, and it goes with the track.
            if (playing != null && rateCueRunning && masterSaid) master?.let {
                putJsonObject("master") {
                    put("loudness", it.loudness)
                    it.truePeak?.let { peak -> put("truePeak", peak) }
                    it.loudestPassage?.let { passage -> put("loudestPassage", passage) }
                }
            }
            putJsonObject("format") {
                put("available", rateCueRunning)
                if (rateCueRunning) format(this, if (shownPlayer == Player.Playing) playing else null)
            }
            if (rateCueRunning) {
                // RateCue's menu gives the next track's format only while Music plays, and so does the remote.
                val next = if (shownPlayer == Player.Playing) index?.let { songs.getOrNull(it + 1) } else null
                // A stream that is neither lossless nor Dolby Atmos is left out, as RateCue leaves it out.
                if (next != null && playing != null && (!next.lossy || next.atmos)) {
                    putJsonObject("next") {
                        put("stage", if (playing.duration - position <= PREBUFFERED_BEFORE_THE_END) "prebuffered" else "queued")
                        put("dolbyAtmos", next.atmos)
                        if (!next.atmos) {
                            put("rateHz", next.rateHz)
                            next.bitDepth?.let { put("bitDepth", it) }
                        }
                    }
                }
                putJsonObject("device") {
                    put("rateHz", deviceRateHz)
                    put("switching", switchesDevice)
                    deviceDepth?.let { put("bitDepth", it) }
                    if (matchSaid && saysMatch && shownPlayer == Player.Playing && playing != null) {
                        match(playing)?.let { (word, words) ->
                            put("match", word)
                            put("matchText", words)
                        }
                    }
                }
                if (switchesDevice && otherRateSwitcher) notices.add("otherRateSwitcher")
                if (!logHelperRunning) notices.add("logHelperNotRunning")
            } else {
                notices.add("ratecueNotRunning")
            }
            if (readable) {
                if (volume == 0) notices.add("musicVolumeZero") else if (volume < 100) notices.add("musicVolumeBelowFull")
                if (stuck) notices.add("musicNotResponding")
            }
            put("notices", buildJsonArray { for (notice in notices.sorted()) add(JsonPrimitive(notice)) })
        }
    }

    /** RateCue has a format only while a track plays. Its text is written as the helper writes it. */
    private fun format(fields: JsonObjectBuilder, playing: Song?) {
        if (playing == null) {
            fields.put("lossy", false)
            fields.put("dolbyAtmos", false)
            fields.put("confirmed", false)
            fields.put("level", "unknown")
            fields.put("certainty", "Unknown source format")
            return
        }
        val said = said(playing)
        // A rate that only Music reported comes with no bit depth.
        val bitDepth = if (said == Report.Estimated) null else playing.bitDepth
        fields.put("lossy", playing.lossy)
        fields.put("dolbyAtmos", playing.atmos)
        fields.put("confirmed", said.confirmed)
        fields.put("text", (if (said.confirmed) "" else "≈") + text(playing, bitDepth))
        fields.put("rateHz", playing.rateHz)
        bitDepth?.let { fields.put("bitDepth", it) }
        fields.put("level", said.level)
        fields.put("certainty", said.words)
    }

    /** How sure RateCue is of a track. A lossy stream is known from Music's decoder and from nowhere surer. */
    private fun said(playing: Song): Report = when {
        playing.lossy && report == Report.Verified -> Report.DecoderConfirmed
        playing.lossy && report == Report.Estimated -> Report.DecoderReported
        else -> report
    }

    private fun text(playing: Song, bitDepth: Int?): String =
        "${rate(playing.rateHz)} / " + (if (playing.atmos) "Dolby Atmos" else if (playing.lossy) "lossy" else bitDepth?.let { "$it-bit" } ?: "—")

    private fun rate(hertz: Int): String {
        val kilohertz = hertz / 1000.0
        return (if (kilohertz == Math.rint(kilohertz)) kilohertz.toInt().toString() else kilohertz.toString()) + " kHz"
    }

    /**
     * What RateCue says of the device beside the track, its word and its menu's words for it.
     * Null while the track's format is not confirmed: its menu then says that, and not this.
     */
    private fun match(playing: Song): Pair<String, String>? {
        if (!said(playing).confirmed) return null
        val depth = deviceDepth
        val track = playing.bitDepth
        val isAt = "Device is at ${rate(deviceRateHz)}" + depth?.let { " / $it-bit" }.orEmpty()
        val trackIs = "track is " + text(playing, track)
        return when {
            deviceRateHz != playing.rateHz -> "differs" to "$isAt; $trackIs"
            // Of a lossy stream the rate alone is compared.
            track == null || track == depth -> "matches" to "Device matches the track format"
            // RateCue has nothing to change on a device that does not say its depth, or that offers no other. The words say what it has.
            depth == null -> "matches" to "Device has the track's sample rate; its bit depth is not known"
            deviceOffers != null -> "matches" to "Device has the track's sample rate, with $depth bits for the track's $track"
            hasRoom && depth == 24 -> "onPurpose" to "$isAt, with room for Music's changes of level; $trackIs"
            else -> "differs" to "$isAt; $trackIs"
        }
    }

    companion object {
        /** How long before a track's end Music is taken to have buffered the next one. */
        const val PREBUFFERED_BEFORE_THE_END = 30.0

        /** How loud Music has every track of a station, in LUFS. */
        private const val EVENED_TO = -16.0

        /**
         * How the made-up tracks were mastered. In a station Music turns them to 58, 129, 71, 36, 100
         * and 84%: numbers from the Hi-Fi Mac's log of Dec 26, 2026, and a track that is as loud as it
         * should be. The fourth is of the loudness war, and the second and the fifth are dynamic.
         */
        private val MASTERS = listOf(
            Master(-11.3, -0.4, -7.9), Master(-18.2, -1.2, -12.1), Master(-13.0, -0.2, -9.6),
            Master(-7.1, 0.6, -5.2), Master(-16.0, -0.9, -10.6), Master(-14.5, -0.6, -8.7),
        )

        private val form = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

        /** ISO 8601 in UTC with milliseconds, as the protocol writes a time. */
        fun stamp(millis: Long): String = form.format(Instant.ofEpochMilli(millis))

        /** An album of the catalog as Music lines it up: every track of it, in order. */
        fun lined(album: Shelf.Album): List<Song> =
            album.tracks.map { Song(it.title, album.artist, album.title, it.duration, it.rateHz, it.bitDepth, it.atmos) }

        /** Tracks of the library as Music lines them up, or with `fromCatalog` the same as if they were Apple Music's. */
        fun lined(tracks: List<Shelf.Owned>, fromCatalog: Boolean = false): List<Song> =
            tracks.map { Song(it.title, it.artist, it.album, it.duration, it.rateHz, it.bitDepth, fromCatalog = fromCatalog) }
    }
}
