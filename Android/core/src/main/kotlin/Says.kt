// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * What the app says in words about the state it is in. The specification asks that it always say:
 * looking for the helper, connected, the helper cannot be reached, Music is not running, RateCue
 * is not running.
 *
 * A warning that is RateCue's is given in RateCue's words as far as the protocol carries them.
 * Nothing here says anything about a format: that is [RemoteState.Format.text], which is RateCue's
 * and is shown as it comes.
 */
object Says {
    /** The connection, in a line. `helper` is the helper's name from pairing. */
    fun link(link: Link, helper: String?): String = when (link) {
        Link.Idle -> "Not connected."
        is Link.Looking ->
            if (link.failures == 0) "Looking for the helper…" else "${link.why ?: "The helper cannot be reached."} Looking for it…"
        is Link.Connected -> if (helper.isNullOrBlank()) "Connected." else "Connected to $helper."
        Link.Removed -> "This remote was removed at the Mac. To use it again, pair it again."
        is Link.Unsupported -> {
            val theirs = if (link.helperSpeaks.isEmpty()) "another version of the protocol" else "protocol ${link.helperSpeaks.joinToString(", ")}"
            "The helper speaks $theirs and this app speaks ${Wire.VERSION}. One of the two has to be updated."
        }
    }

    /**
     * Why there is no track to show, when there is none: Music is not open, may not be controlled,
     * does not answer, or simply plays nothing. Null when there is a track.
     */
    fun noTrack(state: RemoteState): String? = when {
        !state.music.running -> "Music is not open on the Mac."
        !state.music.allowed ->
            "macOS has not let the helper control Music. On the Mac, allow it in System Settings, under Privacy & Security, Automation."
        state.track != null -> null
        state.says(Notices.MUSIC_NOT_ANSWERING) -> "Music is not answering the helper."
        state.says(Notices.MUSIC_NOT_RESPONDING) -> "Music is paused with nothing loaded."
        else -> "Nothing is playing."
    }

    /** Why the place of the format is empty, when RateCue's status gave none. Null when it gave one. */
    fun noFormat(state: RemoteState): String? = when {
        !state.format.available -> "RateCue is not running on the Mac, or its status is more than five seconds old. Without it there is no format to show."
        else -> null
    }

    /**
     * What to say where RateCue runs and its status has no format because Music is not playing.
     * Null while Music plays: a format RateCue could not find then is said in RateCue's own words.
     */
    fun idleFormat(state: RemoteState): String? = when {
        !state.format.available || state.format.text != null -> null
        state.music.player == Player.Playing -> null
        else -> "RateCue gives a format while a track plays."
    }

    /** True for a notice that is about Music's own volume, which the app offers to set to 100%. */
    fun isAboutVolume(notice: String): Boolean = notice == Notices.MUSIC_VOLUME_BELOW_FULL || notice == Notices.MUSIC_VOLUME_ZERO

    /**
     * A notice in words. Null for one that is said in another place: RateCue not running is said
     * where the format would be, and Music not answering where the track would be.
     */
    fun notice(notice: String, state: RemoteState): String? = when (notice) {
        Notices.RATECUE_NOT_RUNNING -> null
        Notices.MUSIC_NOT_ANSWERING -> if (state.track == null) null else "Music is not answering the helper."
        Notices.MUSIC_VOLUME_BELOW_FULL -> {
            val percent = state.music.volume
            // RateCue's own warning: below 100% Music makes every sample smaller before it reaches the device.
            if (percent == null) "Music's digital volume is below 100%." else "Music's digital volume is at $percent%."
        }
        Notices.MUSIC_VOLUME_ZERO -> "Music's digital volume is at 0%. Music will not start playing until it is raised."
        Notices.MUSIC_NOT_RESPONDING ->
            "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself, at the Mac, brought it back."
        Notices.OTHER_RATE_SWITCHER -> "Another program that switches the sample rate is running on the Mac, beside RateCue."
        Notices.LOG_HELPER_NOT_RUNNING -> "RateCue's log helper is not running. No records arrive, so formats stay estimates."
        else -> "The helper gives a notice this version of the app does not know: ${notice.take(40)}."
    }

    /** Music's state in a word or two, for the list of what each piece is doing. */
    fun player(state: RemoteState): String = when {
        !state.music.running -> "Not open"
        !state.music.allowed -> "Not allowed to be controlled"
        state.says(Notices.MUSIC_NOT_ANSWERING) -> "Not answering the helper"
        else -> when (state.music.player) {
            Player.Playing -> "Playing"
            Player.Paused -> "Paused"
            Player.Stopped -> "Stopped"
            Player.Other -> "Doing something this app does not know"
        }
    }

    /** What is asked before Music's volume is set to 100%. */
    const val BEFORE_FULL_VOLUME =
        "Music's volume will be set to 100%. Below that, Music makes the sound smaller before it reaches the device. The system may then play louder, so turn the amplifier down first."
}
