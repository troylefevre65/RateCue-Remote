// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.math.roundToInt

/**
 * How the library and Now Playing share a tablet's window, by the window's size alone.
 *
 * On a phone each has the screen to itself. A tablet has room for both. They are side by side in
 * a window that is wider than it is high. In one that is higher than it is wide the library is
 * over Now Playing, so that the keyboard comes up over Now Playing and not over what is searched
 * for. A window with too little room for both has one at a time, as a phone has: a small tablet
 * held upright, or one of two apps that share the screen.
 *
 * Sizes are in dp, Android's measure of a hundred and sixtieth of an inch.
 */
class Arrangement private constructor(val kind: Kind, val library: Room, val playing: Room) {
    enum class Kind { OneAtATime, SideBySide, OneOverTheOther }

    /**
     * The room one of the two has. `sideways` is true for a room that is laid out as a phone on its
     * side is: the picture beside the words, and what is chosen by beside the list. That is for a
     * room with little height. One with enough has the one over the other, however wide it is.
     */
    data class Room(val wide: Int, val high: Int, val sideways: Boolean = wide > high && high < LOW)

    companion object {
        /**
         * The shorter side of the smallest screen that is a tablet's. A 7-inch or an 8-inch one's is
         * 600, and 516 once Android's display size is set a step larger. A large phone's is about
         * 450, and comes over this one only with the display size set to the smallest.
         */
        const val TABLET = 510

        /** A room lower than this has little height. */
        private const val LOW = 560

        /** The line over the two, with the state of the connection and the way to Settings. It is taken from the room of the one under it. */
        const val TOP = 48

        // Side by side: the narrowest window for it, and the lowest. A phone on its side is lower.
        private const val BESIDE_WIDE = 840
        private const val BESIDE_HIGH = 480

        // Beside the library, a room lower than this has the picture beside the words when it is wider
        // than high. On a tablet of 7 to 9 inches the picture is half as large again there as over them.
        private const val BESIDE_LOW = 670

        // The library's share of that width. It is as wide as a phone at least, and no wider than its
        // lines need. It is smaller where the picture is beside the words, which is then as large as
        // the width that is left lets it be.
        private const val LIBRARY_SHARE = 0.42
        private const val LIBRARY_SHARE_LOW = 0.38
        private const val LIBRARY_NARROWEST = 360
        private const val LIBRARY_WIDEST = 520

        // One over the other: the narrowest window for it, and the lowest.
        private const val OVER_WIDE = 720
        private const val OVER_HIGH = 900

        // Now Playing's share of that height.
        private const val PLAYING_SHARE = 0.36
        private const val PLAYING_LOWEST = 320
        private const val PLAYING_HIGHEST = 460

        /** True for a screen, or a window, whose shorter side is this long, where it is a tablet's. */
        fun isTablet(shorterSide: Int): Boolean = shorterSide >= TABLET

        /** How a window of this size is shared. */
        fun of(wide: Int, high: Int): Arrangement = when {
            high >= wide && wide >= OVER_WIDE && high >= OVER_HIGH -> {
                val playing = (high * PLAYING_SHARE).roundToInt().coerceIn(PLAYING_LOWEST, PLAYING_HIGHEST)
                Arrangement(Kind.OneOverTheOther, Room(wide, high - playing - TOP), Room(wide, playing))
            }
            wide >= BESIDE_WIDE && high >= BESIDE_HIGH -> {
                val under = high - TOP
                val sideways = under < BESIDE_LOW && wide - libraryWide(wide, LIBRARY_SHARE_LOW) > under
                val library = libraryWide(wide, if (sideways) LIBRARY_SHARE_LOW else LIBRARY_SHARE)
                Arrangement(Kind.SideBySide, Room(library, high), Room(wide - library, under, sideways))
            }
            else -> Room(wide, high).let { Arrangement(Kind.OneAtATime, it, it) }
        }

        private fun libraryWide(wide: Int, share: Double): Int = (wide * share).roundToInt().coerceIn(LIBRARY_NARROWEST, LIBRARY_WIDEST)
    }
}
