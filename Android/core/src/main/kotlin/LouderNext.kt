// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.log10
import kotlin.math.roundToInt

/**
 * What the listener is asked before a song is put next, since that can make the music louder at
 * once.
 *
 * Music turns tracks of a station down by itself. A song put next is none of the station's, and
 * Music leaves it alone, and from that moment on the track that is playing too. Music's log has four
 * such rises, of 4.7, 2.7, 3.0 and 1.2 dB. By arithmetic a track that Music has at 32% would come out
 * 9.9 dB louder, for which an amplifier gives about ten times the power, and so the owner asked on
 * Dec 27, 2026 that a remote says it first.
 *
 * How much louder it gets is worked out of the level alone. Where there is none, as in a track's
 * first moments or with RateCue closed, it is asked without a number while the helper knows that a
 * station plays, and not at all otherwise: an album and a playlist get no louder.
 *
 * The apps for Apple's devices and the helper's command-line remote ask the same, and the tests of
 * all of them read `Protocol/rules/louder-next.json`.
 */
object LouderNext {
    /** From this rise on it is asked, in decibels. */
    private const val FROM = 1.0

    /** The way on that sends nothing. It stands first, and is the one that is ready to be chosen. */
    const val CANCEL = "Cancel"

    /** The way on that puts the song next. */
    const val GO_ON = "Put it next"

    /** What is asked, and how much louder the music gets, in whole decibels. Null where nobody knows how much. */
    data class Asked(val title: String, val words: String, val decibels: Int?)

    private const val WILL = "This will make the music louder"
    private const val MAY = "This may make the music louder"
    private const val FIRST = "Turn your amplifier down first."

    private val unknown = Asked(
        MAY,
        "Music can turn a station's tracks down, and putting a song next ends that at once. How much louder this one would get is not known here. $FIRST",
        decibels = null,
    )

    /** What is asked before a song is put next while this is so. Null where the song goes to the helper at once. */
    fun asks(state: RemoteState): Asked? {
        val music = state.music
        // There is no track to put it after then, and the helper says so.
        if (!music.running || music.player == Player.Stopped) return null
        val level = music.soundCheckLevel?.takeIf { it > 0 } ?: return unknown.takeIf { music.station == true }
        val rise = 20 * log10(100.0 / level)
        if (rise < FROM) return null
        val decibels = rise.roundToInt()
        // Nothing is heard in a pause, and nobody has seen yet how loud the track then goes on.
        return if (music.player == Player.Paused) {
            Asked(MAY, "Music has this track at $level%. Putting a song next may make it about $decibels dB louder once it goes on. $FIRST", decibels)
        } else {
            Asked(WILL, "Music is playing this track at $level%. Putting a song next makes it about $decibels dB louder at once. $FIRST", decibels)
        }
    }

    /**
     * What is asked once more when the listener chose to go on after `said`, since another track may
     * play by then: where the music would get louder than they were told, where they were not told
     * how much and it is known now, and where it is not known any more. Null where the song goes to
     * the helper now.
     */
    fun asksAgain(said: Asked, state: RemoteState): Asked? {
        val now = asks(state) ?: return null
        val told = said.decibels ?: return now.takeIf { it.decibels != null }
        return now.takeIf { it.decibels == null || it.decibels > told }
    }
}
