// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject

enum class Player {
    Stopped, Playing, Paused,

    /** Fast forwarding, rewinding, or a state this build does not know. */
    Other
}

/**
 * Music's repeat, a setting of Music's own that stays as it was last set: nothing again, the one
 * track again and again, or everything that plays again from its top.
 */
enum class MusicRepeat(val wire: String) {
    Off("off"), One("one"), All("all");

    /** The setting a tap on its mark asks for: from nothing to everything, to the one track, and to nothing again. */
    val next: MusicRepeat
        get() = when (this) {
            Off -> All
            All -> One
            One -> Off
        }

    companion object {
        /** Null for no word, and for a word this build does not know. */
        fun read(word: String?): MusicRepeat? = entries.firstOrNull { it.wire == word }
    }
}

/**
 * Whether the device has the playing track's format, as RateCue says it. The two may differ with
 * nothing wrong, as while RateCue holds the device ready for a better stream of the track. So
 * nothing here compares the one with the other.
 */
enum class DeviceMatch(val wire: String) {
    Matches("matches"),

    /** The device has another format, and RateCue does not mean it to. */
    Differs("differs"),

    /** The device has another format because RateCue holds it there or leaves it so. */
    OnPurpose("onPurpose");

    companion object {
        /** Null for no word, and for a word this build does not know. */
        fun read(word: String?): DeviceMatch? = entries.firstOrNull { it.wire == word }
    }
}

/** What the helper asks the handset to say in words. A notice this build does not know is kept and not shown. */
object Notices {
    const val RATECUE_NOT_RUNNING = "ratecueNotRunning"
    const val MUSIC_VOLUME_BELOW_FULL = "musicVolumeBelowFull"
    const val MUSIC_VOLUME_ZERO = "musicVolumeZero"

    /** Music is "paused" with nothing loaded, and does not act on play. */
    const val MUSIC_NOT_RESPONDING = "musicNotResponding"

    /** Music did not answer the helper's question, or answered in a way the helper could not use. */
    const val MUSIC_NOT_ANSWERING = "musicNotAnswering"

    /**
     * Music shows an alert of its own on the Mac's screen. It plays nothing while one stands, and
     * the helper sends it nothing that plays. A helper has the notice once it looks for an alert,
     * which the development Mac's pull request 52 of Dec 24, 2026 adds.
     */
    const val MUSIC_SHOWS_ALERT = "musicShowsAlert"
    const val OTHER_RATE_SWITCHER = "otherRateSwitcher"
    const val LOG_HELPER_NOT_RUNNING = "logHelperNotRunning"
}

/**
 * Everything a handset shows, as one value. The helper sends it whole whenever it changes.
 *
 * The format in it is RateCue's, as the helper read it from RateCue's status. Nothing here works
 * one out.
 */
data class RemoteState(
    /** When the helper made this state, by the helper's clock. */
    val atMillis: Long?,
    val music: Music,
    /** Null when Music has no current track. */
    val track: Track?,
    val format: Format,
    /** What Music has prepared to play next, when RateCue has it. */
    val next: Upcoming?,
    /** The device's format, when RateCue has a device chosen. */
    val device: Device?,
    val notices: List<String>,
    /**
     * That Music came to a track and did not play it, for as long as the helper says so. Null at
     * every other time, and from a helper up to 0.3.16, which does nothing about it.
     */
    val standstill: Standstill? = null,
    /** How the playing track was mastered. Null from a helper up to 0.3.17 and a RateCue up to 0.11.3, and where RateCue does not say. */
    val master: Master? = null,
) {
    data class Music(
        val running: Boolean,
        /** False when macOS has refused the helper control of Music. */
        val allowed: Boolean,
        val player: Player,
        val volume: Int?,
        /**
         * What Music's Sound Check turns the track to, in percent, as RateCue reads it in Music's
         * log: 58 where every sample is multiplied by 0.58, 129 where a quiet track is turned up,
         * and 100 where the samples are left alone. [volume] does not show it. Null with no track,
         * from a helper up to 0.3.13, and where RateCue does not say, as up to its 0.10.2.
         */
        val soundCheckLevel: Int? = null,
        /**
         * True while a station plays that a remote had the helper begin. Null where the helper does
         * not know of one, as with a station that was begun at the Mac, and from a helper built
         * before it said so. Null is not that none plays.
         */
        val station: Boolean? = null,
        /**
         * Music's own shuffle, on or off: a setting that stays as it was last set. Null when Music
         * was not read, and from a helper built before the state said it. Null is not off.
         */
        val shuffle: Boolean? = null,
        /**
         * Music's own repeat. At [MusicRepeat.One] a track that ends begins again, whatever was
         * chosen. Null when Music was not read, and from a helper built before Dec 23, 2026, whose
         * state does not say it. Null is not off.
         */
        val repeat: MusicRepeat? = null,
        /**
         * True when the helper opens Music if it is asked to, with [Request.OpenMusic]. It says so
         * while Music is not open. False for a helper built before the request, whose state has
         * nothing of it: the app then has its words alone, and no button.
         */
        val canOpen: Boolean = false,
    )

    data class Track(
        val title: String,
        val artist: String,
        val album: String,
        val duration: Double?,
        val position: Double?,
        /** When `position` was read, by the helper's clock. */
        val positionAtMillis: Long?,
        val fromCatalog: Boolean,
        /** What to ask `artwork` for. It changes when the track does. */
        val artwork: String?,
        /**
         * Whether the listener has marked the track as a favorite, with Music's star. Null when
         * Music did not say, and from a helper built before Dec 24, 2026, whose state does not
         * have it: the app then shows no star.
         */
        val favorite: Boolean? = null,
    )

    data class Format(
        /** False when RateCue is not running or its status is stale. There is then no format. */
        val available: Boolean,
        /** The format in RateCue's form, such as `96 kHz / 24-bit`, with `≈` before an estimate. */
        val text: String?,
        val rateHz: Int?,
        val bitDepth: Int?,
        val lossy: Boolean,
        val dolbyAtmos: Boolean,
        /** RateCue's `certaintyLevel`, such as `decoderConfirmed`. */
        val level: String?,
        /** True for the levels RateCue shows as confirmed. */
        val confirmed: Boolean,
        /** RateCue's `certainty`, in its own words. */
        val certainty: String?,
    )

    data class Upcoming(
        /** RateCue's stage: `prebuffered` or `queued`. */
        val stage: String,
        /** Null for a Dolby Atmos item. */
        val rateHz: Int?,
        val bitDepth: Int?,
        val dolbyAtmos: Boolean,
    )

    data class Device(
        val rateHz: Int,
        val bitDepth: Int?,
        /** True while RateCue is set to switch the device to each track's format. */
        val switching: Boolean,
        /**
         * Null where RateCue does not say, as with an estimate and with nothing playing, from a
         * RateCue up to 0.11.0, and from a helper up to 0.3.14. Null is not a match.
         */
        val match: DeviceMatch? = null,
        /** RateCue's words for it, those of the Status line in its menu, such as `Device matches the track format`. */
        val matchText: String? = null,
    )

    /**
     * Music went on to a track by itself, and stands at its beginning without playing it. So it
     * fell silent on the Hi-Fi Mac on Dec 27, 2026, after Apple's store had answered it with an
     * error. The helper goes past such a track, and so does a play from a remote.
     */
    data class Standstill(
        /** The helper's words for it, which are shown as they come and for as long as they come. */
        val text: String,
        /** True once Music plays again. The words then say that it went on, and the helper takes them back by itself. */
        val over: Boolean,
    )

    /** How a track was mastered, as Music's log has it and RateCue reads it there. [Loudness] has what is said of it. */
    data class Master(
        /** How loud the whole of it is, in LUFS. It is below zero, and the nearer to that the louder. */
        val loudness: Double,
        /** The highest that its peaks go, in decibels from full scale, which a loud master's go past. */
        val truePeak: Double?,
        /** How loud its loudest three seconds are, in LUFS. */
        val loudestPassage: Double?,
    )

    fun says(notice: String): Boolean = notice in notices

    /** How the playing track was mastered. Null while Music does not play, as [turnedTo] is, and for the same reason. */
    val mastered: Master? get() = master?.takeIf { music.player == Player.Playing }

    /**
     * What Music turns the playing track down or up to by itself, in percent. Null where it leaves
     * the track alone and where nobody says. Null too while Music does not play: RateCue gives no
     * format then, and this stands beside the format.
     */
    val turnedTo: Int? get() = music.soundCheckLevel?.takeIf { it != 100 && music.player == Player.Playing }

    companion object {
        private val noFormat = Format(false, null, null, null, false, false, null, false, null)

        /** Reads the `state` of an event or a reply. Null when it is not one. */
        fun read(fields: JsonObject): RemoteState? {
            val music = fields.part("music") ?: return null
            return RemoteState(
                atMillis = Stamp.millis(fields.text("at")),
                music = Music(
                    running = music.flag("running") ?: false,
                    allowed = music.flag("allowed") ?: true,
                    player = when (music.text("player")) {
                        "stopped" -> Player.Stopped
                        "playing" -> Player.Playing
                        "paused" -> Player.Paused
                        else -> Player.Other
                    },
                    volume = music.whole("volume"),
                    soundCheckLevel = music.whole("soundCheckLevel"),
                    station = music.flag("station"),
                    shuffle = music.flag("shuffle"),
                    repeat = MusicRepeat.read(music.text("repeat")),
                    canOpen = music.flag("canOpen") ?: false,
                ),
                track = fields.part("track")?.let(::track),
                format = fields.part("format")?.let(::format) ?: noFormat,
                next = fields.part("next")?.let(::upcoming),
                device = fields.part("device")?.let(::device),
                notices = fields.list("notices").orEmpty().mapNotNull { it.asText },
                standstill = fields.part("standstill")?.let(::standstill),
                master = fields.part("master")?.let(::master),
            )
        }

        private fun track(fields: JsonObject) = Track(
            title = fields.text("title").orEmpty(),
            artist = fields.text("artist").orEmpty(),
            album = fields.text("album").orEmpty(),
            duration = fields.number("duration")?.takeIf { it > 0 },
            position = fields.number("position")?.takeIf { it >= 0 },
            positionAtMillis = Stamp.millis(fields.text("positionAt")),
            fromCatalog = fields.text("from") == "catalog",
            artwork = fields.text("artwork")?.takeIf { it.isNotEmpty() },
            favorite = fields.flag("favorite"),
        )

        private fun format(fields: JsonObject): Format {
            if (fields.flag("available") != true) return noFormat
            return Format(
                available = true,
                text = fields.text("text")?.takeIf { it.isNotEmpty() },
                rateHz = fields.whole("rateHz"),
                bitDepth = fields.whole("bitDepth"),
                lossy = fields.flag("lossy") ?: false,
                dolbyAtmos = fields.flag("dolbyAtmos") ?: false,
                level = fields.text("level"),
                confirmed = fields.flag("confirmed") ?: false,
                certainty = fields.text("certainty")?.takeIf { it.isNotEmpty() },
            )
        }

        private fun upcoming(fields: JsonObject): Upcoming? {
            val stage = fields.text("stage") ?: return null
            return Upcoming(stage, fields.whole("rateHz"), fields.whole("bitDepth"), fields.flag("dolbyAtmos") ?: false)
        }

        private fun device(fields: JsonObject): Device? {
            val rateHz = fields.whole("rateHz") ?: return null
            return Device(
                rateHz = rateHz,
                bitDepth = fields.whole("bitDepth"),
                switching = fields.flag("switching") ?: false,
                match = DeviceMatch.read(fields.text("match")),
                matchText = fields.text("matchText")?.takeIf { it.isNotBlank() },
            )
        }

        /** Null for a loudness that no track has. */
        private fun master(fields: JsonObject): Master? =
            fields.number("loudness")?.takeIf { it > -70 && it < 0 }?.let { Master(it, fields.number("truePeak"), fields.number("loudestPassage")) }

        /** Null where there are no words to show. */
        private fun standstill(fields: JsonObject): Standstill? =
            fields.text("text")?.takeIf { it.isNotBlank() }?.let { Standstill(it, over = fields.flag("over") ?: false) }
    }
}
