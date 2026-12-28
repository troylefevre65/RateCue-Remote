// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

/** The position between the finger that let it go and the state that has it. */
class SeekTests {
    private val watch = SeekWatch()

    @Test
    fun thePlaceWhereItWasLetGoIsShownUntilTheStateHasIt() {
        assertEquals(12.0, watch.shown(12.0, "track-1", 0))
        val turn = watch.letGo(180.0, "track-1", 1_000)
        assertEquals(180.0, watch.shown(12.0, "track-1", 1_000))
        watch.answered(turn, taken = true, now = 1_080)
        // Music goes on with its old position for a moment, and the helper's first look has that.
        assertEquals(180.0, watch.shown(12.5, "track-1", 1_500))
        // The next has the new one, from where the track has played on.
        assertEquals(180.4, watch.shown(180.4, "track-1", 1_520))
        assertEquals(181.0, watch.shown(181.0, "track-1", 2_100))
        // Nothing is held any more, wherever a person at the Mac puts it.
        assertEquals(30.0, watch.shown(30.0, "track-1", 2_200))
    }

    @Test
    fun aRefusalAndALostAnswerShowWhereTheTrackIs() {
        watch.answered(watch.letGo(180.0, "track-1", 0), taken = false, now = 300)
        assertEquals(12.3, watch.shown(12.3, "track-1", 300))
    }

    @Test
    fun anotherTrackIsShownWhereItIs() {
        val turn = watch.letGo(320.0, "track-1", 0)
        assertEquals(0.2, watch.shown(0.2, "track-2", 400))
        // The answer to the asking before it holds nothing up in the new one, nor in the first when it is back.
        watch.answered(turn, taken = true, now = 500)
        assertEquals(0.4, watch.shown(0.4, "track-2", 600))
        assertEquals(12.0, watch.shown(12.0, "track-1", 700))
    }

    /**
     * What Music did at the Hi-Fi Mac on Dec 25, 2026: at the end of a track it begins the next one,
     * and after the last one there is none. The states come within about a second.
     */
    @Test
    fun atTheFarEndTheTrackThatComesIsShownFromItsBeginning() {
        watch.answered(watch.letGo(324.0, "track-1", 0), taken = true, now = 60)
        assertEquals(324.0, watch.shown(13.0, "track-1", 500))
        assertEquals(0.1, watch.shown(0.1, "track-2", 860))
        // After the last one a state has that track at its very end first, and the next has no track.
        watch.answered(watch.letGo(260.0, "track-7", 10_000), taken = true, now = 10_060)
        assertEquals(260.0, watch.shown(260.0, "track-7", 10_900))
        assertNull(watch.shown(null, null, 11_000))
        // The same without the state between them.
        watch.answered(watch.letGo(260.0, "track-7", 20_000), taken = true, now = 20_060)
        assertNull(watch.shown(null, null, 20_900))
    }

    @Test
    fun aMusicThatWentSomewhereElseIsShownThereAfterTwoSeconds() {
        val turn = watch.letGo(180.0, "track-1", 0)
        // Without an answer it is held for as long as the session waits for one.
        assertEquals(180.0, watch.shown(20.0, "track-1", 9_000))
        watch.answered(turn, taken = true, now = 9_000)
        assertEquals(180.0, watch.shown(22.0, "track-1", 9_000 + SeekWatch.WAITS - 1))
        assertEquals(24.0, watch.shown(24.0, "track-1", 9_000 + SeekWatch.WAITS))
    }

    @Test
    fun theSecondOfTwoCounts() {
        val first = watch.letGo(180.0, "track-1", 0)
        val second = watch.letGo(60.0, "track-1", 400)
        // The state has the first by now, and the first is refused or answered: the second is shown all the same.
        assertEquals(60.0, watch.shown(180.2, "track-1", 500))
        watch.answered(first, taken = false, now = 600)
        assertEquals(60.0, watch.shown(180.3, "track-1", 700))
        watch.answered(second, taken = true, now = 800)
        assertEquals(60.0, watch.shown(180.4, "track-1", 900))
        assertEquals(60.6, watch.shown(60.6, "track-1", 1_000))
    }

    @Test
    fun aStateWithoutAPositionEndsNothingBeforeItsTime() {
        val turn = watch.letGo(180.0, "track-1", 0)
        watch.answered(turn, taken = true, now = 100)
        assertEquals(180.0, watch.shown(null, "track-1", 200))
        assertNull(watch.shown(null, "track-1", 100 + SeekWatch.WAITS))
    }

    // MARK: For words that go by with the music

    /** The helper read the state of 17.5 seconds at 500 by its clock, and the line that is chosen begins at 18.6. */
    private fun words(position: Double?, now: Long, track: String? = "track-1", readAt: Long = 500, plays: Boolean = true): Double =
        watch.forWords(position, track, readAt, plays, now)!!

    private fun choose(to: Double, now: Long) = watch.letGo(to, "track-1", now, readAt = 500)

    @Test
    fun forWordsTheStateOfBeforeSaysNothingOfAPlaceCloseBy() {
        val turn = choose(18.6, now = 1_000)
        // On the bar that is about there, and that it goes by the state again takes nothing from the words.
        assertEquals(17.5, watch.shown(17.5, "track-1", 1_000))
        assertEquals(18.6, words(17.5, now = 1_000))
        assertEquals(18.6, words(17.6, now = 1_100))
        watch.answered(turn, taken = true, now = 1_100)
        // From the answer on it goes on with the music.
        assertEquals(19.0, words(18.0, now = 1_500), 1e-9)
        assertEquals(19.2, words(18.2, now = 1_700), 1e-9)
        assertEquals(19.4, words(19.4, now = 1_900, readAt = 1_900), "The helper has read it since.")
        assertEquals(18.5, words(18.5, now = 2_000), "And nothing is held any more.")
    }

    @Test
    fun forWordsAPlaceInAPauseStaysWhereItIs() {
        watch.answered(choose(18.6, now = 0), taken = true, now = 100)
        assertEquals(18.6, words(19.5, now = 900, plays = false))
        assertEquals(18.6, words(18.6, now = 1_000, readAt = 700, plays = false))
    }

    @Test
    fun forWordsAMusicThatWentNowhereIsShownWhereItIsAfterTwoSeconds() {
        watch.answered(choose(18.6, now = 0), taken = true, now = 100)
        assertEquals(18.6 + 1.999, words(19.4, now = 99 + SeekWatch.WAITS), 1e-9)
        assertEquals(19.5, words(19.5, now = 100 + SeekWatch.WAITS))
        assertEquals(19.6, words(19.6, now = 200))
    }

    @Test
    fun forWordsARefusalAndAnotherTrackEndItAtOnce() {
        watch.answered(choose(18.6, now = 0), taken = false, now = 300)
        assertEquals(17.8, words(17.8, now = 300))
        choose(18.6, now = 1_000)
        assertEquals(0.2, words(0.2, now = 1_100, track = "track-2"))
        assertEquals(17.9, words(17.9, now = 1_200))
    }

    @Test
    fun forWordsAPlaceFarOffIsHeldAsOnTheBarWhenAStateStillHasTheOldOne() {
        watch.answered(choose(180.0, now = 0), taken = true, now = 100)
        assertEquals(180.1, words(12.5, now = 200), 1e-9)
        // The helper's first look after the answer can still have the old position.
        assertEquals(180.0, words(12.6, now = 500, readAt = 900))
        assertEquals(180.4, words(180.4, now = 520, readAt = 1_100))
    }
}
