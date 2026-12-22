// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class PlayTests {
    private val timer = FakeTimer()
    private var changes = 0
    private val watch = PlayWatch(timer) { changes += 1 }

    private val accepted = Outcome.Done(Incoming.Reply(7, JsonObject(emptyMap()), null))

    /** A choice the helper accepted, under the request `id`. */
    private fun chosen(title: String, id: Int): PlayWatch.Choice {
        val choice = watch.choose(title)
        watch.sent(choice, id)
        watch.answered(choice, accepted)
        return choice
    }

    private fun shown() = assertNotNull(watch.progress)

    @Test
    fun eachStageIsSaidWhileItHappens() {
        chosen("Take Five", 7)
        assertEquals(PlayWatch.Progress("Take Five", "Asking the helper…", failed = false, underWay = true), shown())
        watch.event(PlayEvent(7, PlayStage.Opening))
        assertEquals("Opening the album…", shown().words)
        watch.event(PlayEvent(7, PlayStage.Starting))
        assertEquals("Starting…", shown().words)
        watch.event(PlayEvent(7, PlayStage.Skipping, track = 2, of = 3))
        assertEquals("Skipping to track 2 of 3…", shown().words)
        assertTrue(shown().underWay)
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertEquals(PlayWatch.Progress("Take Five", "Playing.", failed = false, underWay = false), shown())
        // Each of them was told to the screens.
        assertEquals(5, changes)
    }

    @Test
    fun theLastStageIsPutAwayAfterAMoment() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Playing))
        timer.pass(PlayWatch.END_STAYS - 1)
        assertNotNull(watch.progress)
        timer.pass(1)
        assertNull(watch.progress)
    }

    @Test
    fun aFailureIsSaidInTheHelpersWordsAndStaysLonger() {
        chosen("Blue in Green", 7)
        val words = "Music started another album than the one chosen. Music is on \"So What\" from \"Kind of Blue\"."
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.WRONG_TRACK, message = words, playingInstead = PlayEvent.Left("So What", "Kind of Blue")))
        assertEquals(PlayWatch.Progress("Blue in Green", words, failed = true, underWay = false), shown())
        timer.pass(PlayWatch.END_STAYS)
        assertNotNull(watch.progress)
        timer.pass(PlayWatch.FAILURE_STAYS)
        assertNull(watch.progress)
    }

    @Test
    fun aFailureWithNoWordsIsStillSaid() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.PLAY_FAILED))
        assertEquals("Music did not play what was chosen.", shown().words)
        assertTrue(shown().failed)
    }

    @Test
    fun aNewChoiceTakesThePlaceOfOneUnderWay() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Opening))
        chosen("So What", 8)
        assertEquals("So What", shown().title)
        // What the helper still says of the first is dropped: that it was replaced, and anything after.
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.REPLACED, message = "Another choice took this one's place."))
        assertEquals(PlayWatch.Progress("So What", "Asking the helper…", failed = false, underWay = true), shown())
        watch.event(PlayEvent(8, PlayStage.Starting))
        assertEquals("Starting…", shown().words)
    }

    @Test
    fun replacedBySomebodyElseItIsSaidAndIsNoFault() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.REPLACED, message = "Another choice took this one's place."))
        assertEquals(PlayWatch.Progress("Take Five", "Another choice took this one's place.", failed = false, underWay = false), shown())
    }

    @Test
    fun nothingMoreIsHeardOfASequenceThatHasEnded() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Playing))
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.PLAY_FAILED, message = "Late."))
        assertEquals("Playing.", shown().words)
    }

    @Test
    fun aChoiceThatCouldNotBeSentSaysSo() {
        val choice = watch.choose("Take Five")
        // With no connection the session answers before it gives back that there is no id.
        watch.answered(choice, Outcome.Lost(connected = false))
        watch.sent(choice, null)
        assertEquals(PlayWatch.Progress("Take Five", Says.PLAY_NOT_CONNECTED, failed = true, underWay = false), shown())
    }

    @Test
    fun aChoiceTheHelperRefusesIsSaidInItsWords() {
        val choice = watch.choose("Take Five")
        watch.sent(choice, 7)
        watch.answered(choice, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "play needs an item.")))
        assertEquals(PlayWatch.Progress("Take Five", "play needs an item.", failed = true, underWay = false), shown())
        // And nothing that comes after it under that id is taken up.
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertTrue(shown().failed)
    }

    @Test
    fun aChoiceSentBeforeTheConnectionWentIsNotSaidToHaveBeenUnasked() {
        val choice = watch.choose("Take Five")
        watch.sent(choice, 7)
        // The session ends every request that waits when the connection goes.
        watch.answered(choice, Outcome.Lost(connected = false))
        assertEquals(PlayWatch.Progress("Take Five", Says.PLAY_LOST, failed = true, underWay = false), shown())
    }

    @Test
    fun aChoiceWithNoAnswerSaysSo() {
        val choice = watch.choose("Take Five")
        watch.sent(choice, 7)
        watch.answered(choice, Outcome.Lost(connected = true))
        assertEquals(Says.PLAY_NO_ANSWER, shown().words)
    }

    @Test
    fun aSequenceThatSaysNothingForTooLongIsToldSo() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Opening))
        timer.pass(PlayWatch.QUIET_FOR - 1)
        assertTrue(shown().underWay)
        timer.pass(1)
        assertEquals(PlayWatch.Progress("Take Five", Says.PLAY_NO_END, failed = true, underWay = false), shown())
        timer.pass(PlayWatch.FAILURE_STAYS)
        assertNull(watch.progress)
    }

    @Test
    fun eachStageGivesTheSequenceItsTimeAgain() {
        chosen("Take Five", 7)
        repeat(6) {
            timer.pass(PlayWatch.QUIET_FOR - 1_000)
            watch.event(PlayEvent(7, PlayStage.Skipping, track = it + 1, of = 7))
        }
        assertTrue(shown().underWay)
    }

    @Test
    fun withTheConnectionLostASequenceUnderWayIsToldSo() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(7, PlayStage.Starting))
        watch.lost()
        assertEquals(PlayWatch.Progress("Take Five", Says.PLAY_LOST, failed = true, underWay = false), shown())
        // One that had ended keeps what it said.
        chosen("So What", 8)
        watch.event(PlayEvent(8, PlayStage.Playing))
        watch.lost()
        assertEquals("Playing.", shown().words)
    }

    @Test
    fun whatIsShownCanBePutAwayOnceItHasEnded() {
        chosen("Take Five", 7)
        watch.dismiss()
        assertNotNull(watch.progress, "A sequence under way is not put away.")
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.NOT_STREAMABLE, message = "Apple Music does not stream \"Take Five\"."))
        watch.dismiss()
        assertNull(watch.progress)
        // With nothing shown, nothing happens.
        val before = changes
        watch.dismiss()
        watch.lost()
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertEquals(before, changes)
    }

    @Test
    fun aSkipWithPartOfItsNumbersIsStillSaid() {
        assertEquals("Skipping to track 3…", Says.stage(PlayEvent(1, PlayStage.Skipping, of = 3)))
        assertEquals("Skipping to the track…", Says.stage(PlayEvent(1, PlayStage.Skipping)))
    }
}
