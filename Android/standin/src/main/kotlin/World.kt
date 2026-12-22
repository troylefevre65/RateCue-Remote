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

/**
 * A made-up Mac for the app to talk to: Music with one album in it, and RateCue's report of what
 * plays. Nothing here plays audio or knows a real format. It exists so that the app can be built
 * and tested where there is no Mac, and so that every state the screen has to show can be called up.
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

    /** `bitDepth` is null for a lossy stream, and `atmos` names such a stream as Dolby Atmos. */
    class Song(val title: String, val duration: Double, val rateHz: Int, val bitDepth: Int?, val atmos: Boolean = false) {
        val lossy: Boolean get() = bitDepth == null
    }

    /** Why Music would not do as asked: an error of the protocol, and words for the screen. */
    class Refusal(val code: String, val message: String)

    val artist = "The Dave Brubeck Quartet"
    val album = "Time Out"

    /**
     * The album's tracks. The formats are made up, one of each kind, so that every form the
     * screen has to show comes by when the album is played through.
     */
    val songs = listOf(
        Song("Blue Rondo à la Turk", 404.0, 192_000, 24),
        Song("Strange Meadow Lark", 442.0, 96_000, 24),
        Song("Take Five", 328.832, 96_000, 24),
        Song("Three to Get Ready", 324.0, 44_100, 16),
        Song("Kathy's Waltz", 288.0, 48_000, 24),
        Song("Everybody's Jumpin'", 263.0, 44_100, null),
        Song("Pick Up Sticks", 256.0, 48_000, null, atmos = true),
    )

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

    /** True when the helper's own setting allows a volume other than 100. */
    var sliderAllowed = false

    var rateCueRunning = true
    var report = Report.DecoderConfirmed

    /** True while RateCue is set to change the device's format itself. */
    var switchesDevice = true
    var otherRateSwitcher = false
    var logHelperRunning = true
    private var deviceRateHz = 44_100
    private var deviceBitDepth = 24

    val song: Song? get() = index?.let(songs::get)

    /** Music "paused" with nothing loaded, where stop and play do nothing. Seen twice in the M1 trials. */
    val stuck: Boolean get() = player == Player.Paused && index == null

    /** Brings the position, the track and the device up to the present. */
    fun settle() {
        val now = clock()
        if (player == Player.Playing) {
            var at = position + (now - positionAt) / 1000.0
            var current = index
            while (current != null && at >= songs[current].duration) {
                at -= songs[current].duration
                current = if (current + 1 < songs.size) current + 1 else null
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
        if (rateCueRunning && switchesDevice && player == Player.Playing && playing != null) {
            deviceRateHz = playing.rateHz
            // For a lossy stream RateCue sets the device's rate and leaves its bit depth alone.
            playing.bitDepth?.let { deviceBitDepth = it }
        }
    }

    /** One of Music's transport commands. Null when Music did as asked. */
    fun transport(action: String, to: Double?): Refusal? {
        if (!musicRunning) return Refusal("musicNotRunning", "Music is not open.")
        if (!musicAllowed) return Refusal("musicRefused", "macOS has not let the helper control Music.")
        if (!musicAnswers) return Refusal("musicTimeout", "Music did not answer in time.")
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
                if (current + 1 < songs.size) {
                    index = current + 1
                } else {
                    index = null
                    player = Player.Stopped
                }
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

    /** What to ask `artwork` for: it changes when the track does. */
    fun artworkRef(): String? = index?.let { "track-${13_974 + it}" }

    /** The whole state, as the helper sends it. */
    fun state(): JsonObject {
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
            }
            if (playing != null) {
                putJsonObject("track") {
                    put("title", playing.title)
                    put("artist", artist)
                    put("album", album)
                    put("duration", playing.duration)
                    put("position", position)
                    put("positionAt", stamp(positionAt))
                    put("from", "catalog")
                    put("artwork", artworkRef())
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
                    put("bitDepth", deviceBitDepth)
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
        // A lossy stream is known from Music's decoder and from nowhere surer. A rate that only
        // Music reported comes with no bit depth.
        val said = when {
            playing.lossy && report == Report.Verified -> Report.DecoderConfirmed
            playing.lossy && report == Report.Estimated -> Report.DecoderReported
            else -> report
        }
        val bitDepth = if (said == Report.Estimated) null else playing.bitDepth
        val kilohertz = playing.rateHz / 1000.0
        val rate = if (kilohertz == Math.rint(kilohertz)) kilohertz.toInt().toString() else kilohertz.toString()
        val depth = if (playing.atmos) "Dolby Atmos" else if (playing.lossy) "lossy" else bitDepth?.let { "$it-bit" } ?: "—"
        fields.put("lossy", playing.lossy)
        fields.put("dolbyAtmos", playing.atmos)
        fields.put("confirmed", said.confirmed)
        fields.put("text", (if (said.confirmed) "" else "≈") + "$rate kHz / $depth")
        fields.put("rateHz", playing.rateHz)
        bitDepth?.let { fields.put("bitDepth", it) }
        fields.put("level", said.level)
        fields.put("certainty", said.words)
    }

    companion object {
        /** How long before a track's end Music is taken to have buffered the next one. */
        const val PREBUFFERED_BEFORE_THE_END = 30.0

        private val form = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

        /** ISO 8601 in UTC with milliseconds, as the protocol writes a time. */
        fun stamp(millis: Long): String = form.format(Instant.ofEpochMilli(millis))
    }
}
