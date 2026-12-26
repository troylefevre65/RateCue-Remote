// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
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
    fun whatIsToldOfAChoiceThatWasReplacedIsDropped() {
        val first = watch.choose("Take Five")
        chosen("So What", 8)
        watch.sent(first, 7)
        watch.answered(first, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "play needs an item.")))
        assertEquals(PlayWatch.Progress("So What", "Asking the helper…", failed = false, underWay = true), shown())
        watch.event(PlayEvent(8, PlayStage.Starting))
        assertEquals(PlayWatch.Progress("So What", "Starting…", failed = false, underWay = true), shown())
    }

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
    fun aStationHasNoOpeningAndTheOneThatIsOnAlreadyIsSaidInTheHelpersWordsAfterItsWait() {
        // Nothing is looked up for a station, so the helper says `starting` first, and `playing` when another track sounds.
        chosen("Brubeck and Others", 7)
        watch.event(PlayEvent(7, PlayStage.Starting))
        assertEquals(PlayWatch.Progress("Brubeck and Others", "Starting…", failed = false, underWay = true), shown())
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertEquals(PlayWatch.Progress("Brubeck and Others", "Playing.", failed = false, underWay = false), shown())

        // For the station that is on already Music starts nothing anew. The helper waits 15 seconds for a change before
        // it says so, and the app waits longer than that for a sequence that says nothing.
        chosen("Brubeck and Others", 8)
        watch.event(PlayEvent(8, PlayStage.Starting))
        timer.pass(15_000)
        assertTrue(15_000 < PlayWatch.QUIET_FOR)
        assertEquals("Starting…", shown().words)
        val words = "Music goes on with what it was playing. It does that when the station chosen is on already."
        // Nothing went wrong then, and it is not said as a warning. Its two sentences stay as long as one does.
        watch.event(PlayEvent(8, PlayStage.Failed, reason = Errors.MUSIC_WENT_ON, message = words, playingInstead = PlayEvent.Left("So What", "Kind of Blue")))
        assertEquals(PlayWatch.Progress("Brubeck and Others", words, failed = false, underWay = false), shown())
        timer.pass(PlayWatch.FAILURE_STAYS - 1)
        assertNotNull(watch.progress)
        timer.pass(1)
        assertNull(watch.progress)

        // Helper 0.3.5, the first with stations, gives it the reason of every other failure, and the app can only say it as one.
        chosen("Brubeck and Others", 9)
        watch.event(PlayEvent(9, PlayStage.Starting))
        watch.event(PlayEvent(9, PlayStage.Failed, reason = Errors.PLAY_FAILED, message = words, playingInstead = PlayEvent.Left("So What", "Kind of Blue")))
        assertEquals(PlayWatch.Progress("Brubeck and Others", words, failed = true, underWay = false), shown())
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
    fun playNextIsARequestOfItsOwnAndCarriesTheSongsReferenceUnchanged() {
        val item = ItemReference(JsonObject(mapOf("source" to JsonPrimitive("library"), "libraryId" to JsonPrimitive("D1713CFD2CF13A31"))))
        assertEquals("""{"id":12,"type":"playNext","item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}""", Request.PlayNext(item).text(12))
        // Not a field of play: a helper built before it would pass the field over and play the track at once.
        assertEquals("""{"id":13,"type":"play","item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}""", Request.Play(item).text(13))
    }

    @Test
    fun aTrackToPlayNextIsSaidTakenWhenTheHelperAnswers() {
        val choice = watch.next("Take Five")
        assertEquals(PlayWatch.Progress("Take Five", "Asking the helper…", failed = false, underWay = true), shown())
        watch.sent(choice, 7)
        watch.answered(choice, accepted)
        assertEquals(PlayWatch.Progress("Take Five", "Plays next.", failed = false, underWay = false), shown())
        // It has no stages: an event under its id is not taken up.
        watch.event(PlayEvent(7, PlayStage.Failed, reason = Errors.PLAY_FAILED, message = "Late."))
        assertEquals("Plays next.", shown().words)
        timer.pass(PlayWatch.END_STAYS - 1)
        assertNotNull(watch.progress)
        timer.pass(1)
        assertNull(watch.progress)
    }

    @Test
    fun aHelperBuiltBeforePlayNextIsSaidInTheAppsWords() {
        val choice = watch.next("Take Five")
        watch.sent(choice, 7)
        watch.answered(choice, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "The helper does not know the request \"playNext\".")))
        assertEquals(PlayWatch.Progress("Take Five", Says.NEXT_OLDER_HELPER, failed = true, underWay = false), shown())
        timer.pass(PlayWatch.END_STAYS)
        assertNotNull(watch.progress, "What was not done stays as long as a failure does.")
        timer.pass(PlayWatch.FAILURE_STAYS)
        assertNull(watch.progress)
    }

    @Test
    fun aTrackThatCannotPlayNextIsSaidInTheHelpersWords() {
        val choice = watch.next("Take Five")
        watch.sent(choice, 7)
        watch.answered(choice, Outcome.Refused(RemoteError(Errors.PLAY_FAILED, "Nothing is playing to put it after.")))
        assertEquals(PlayWatch.Progress("Take Five", "Nothing is playing to put it after.", failed = true, underWay = false), shown())
        // A request the helper knows and refuses as a bad one is the helper's to word, too.
        val bad = watch.next("Time Out")
        watch.sent(bad, 8)
        watch.answered(bad, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "playNext needs one track.")))
        assertEquals("playNext needs one track.", shown().words)
    }

    @Test
    fun aTrackToPlayNextWithNoAnswerMayHaveBeenTakenAndIsSaidSo() {
        val unanswered = watch.next("Take Five")
        watch.sent(unanswered, 7)
        watch.answered(unanswered, Outcome.Lost(connected = true))
        assertEquals(PlayWatch.Progress("Take Five", Says.NEXT_NO_ANSWER, failed = true, underWay = false), shown())

        val cut = watch.next("Take Five")
        watch.sent(cut, 8)
        watch.answered(cut, Outcome.Lost(connected = false))
        assertEquals(Says.NEXT_LOST, shown().words)

        // The connection going is told to the watch too, and one still under way then says the same.
        val waiting = watch.next("Take Five")
        watch.sent(waiting, 9)
        watch.lost()
        assertEquals(Says.NEXT_LOST, shown().words)

        // One that could not be sent was never asked for.
        val unsent = watch.next("Take Five")
        watch.answered(unsent, Outcome.Lost(connected = false))
        watch.sent(unsent, null)
        assertEquals(PlayWatch.Progress("Take Five", Says.PLAY_NOT_CONNECTED, failed = true, underWay = false), shown())
    }

    @Test
    fun inOneWatchATrackToPlayNextTakesThePlaceOfAChoiceBeforeIt() {
        chosen("So What", 7)
        watch.event(PlayEvent(7, PlayStage.Opening))
        val choice = watch.next("Take Five")
        watch.sent(choice, 8)
        // What the helper still says of the first is no longer shown here. The app keeps the two in a watch each.
        watch.event(PlayEvent(7, PlayStage.Starting))
        assertEquals(PlayWatch.Progress("Take Five", "Asking the helper…", failed = false, underWay = true), shown())
    }

    @Test
    fun playShuffledIsARequestOfItsOwnAndCarriesThePlaylistsReferenceUnchanged() {
        val item = ItemReference(JsonObject(mapOf("source" to JsonPrimitive("playlist"), "playlistId" to JsonPrimitive("00000000000000AB"))))
        assertEquals("""{"id":14,"type":"playShuffled","item":{"source":"playlist","playlistId":"00000000000000AB"}}""", Request.PlayShuffled(item).text(14))
        // Not a field of play: a helper built before it would pass the field over and play the playlist in its own order.
        assertEquals("""{"id":15,"type":"play","item":{"source":"playlist","playlistId":"00000000000000AB"}}""", Request.Play(item).text(15))
    }

    @Test
    fun aPlaylistAskedForShuffledIsFollowedInItsStagesAndSaidShuffledAtItsEnd() {
        val choice = watch.choose("Evening", shuffled = true)
        assertEquals(PlayWatch.Progress("Evening", "Asking the helper…", failed = false, underWay = true), shown())
        watch.sent(choice, 7)
        // Accepted, as a play is: what becomes of it follows in events.
        watch.answered(choice, accepted)
        assertTrue(shown().underWay)
        watch.event(PlayEvent(7, PlayStage.Starting))
        assertEquals("Starting…", shown().words)
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertEquals(PlayWatch.Progress("Evening", "Playing, shuffled.", failed = false, underWay = false), shown())
        timer.pass(PlayWatch.END_STAYS)
        assertNull(watch.progress)

        // The same playlist played from its top is not said shuffled.
        chosen("Evening", 8)
        watch.event(PlayEvent(8, PlayStage.Playing))
        assertEquals("Playing.", shown().words)
    }

    @Test
    fun aHelperBuiltBeforeShuffleIsSaidInTheAppsWords() {
        val choice = watch.choose("Evening", shuffled = true)
        watch.sent(choice, 7)
        watch.answered(choice, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "The helper does not know the request \"playShuffled\".")))
        assertEquals(PlayWatch.Progress("Evening", Says.SHUFFLE_OLDER_HELPER, failed = true, underWay = false), shown())
        timer.pass(PlayWatch.END_STAYS)
        assertNotNull(watch.progress, "What was not done stays as long as a failure does.")
        timer.pass(PlayWatch.FAILURE_STAYS)
        assertNull(watch.progress)
        // Nothing follows under that id: the helper sent Music nothing.
        watch.event(PlayEvent(7, PlayStage.Playing))
        assertNull(watch.progress)
    }

    @Test
    fun aPlaylistThatCannotBeShuffledIsSaidInTheHelpersWords() {
        // Refused when the request was read.
        val bad = watch.choose("Time Out", shuffled = true)
        watch.sent(bad, 7)
        watch.answered(bad, Outcome.Refused(RemoteError(Errors.BAD_REQUEST, "playShuffled needs the reference of a playlist.")))
        assertEquals(PlayWatch.Progress("Time Out", "playShuffled needs the reference of a playlist.", failed = true, underWay = false), shown())

        // Accepted, and then failed in an event.
        val empty = watch.choose("Not Yet Filled", shuffled = true)
        watch.sent(empty, 8)
        watch.answered(empty, accepted)
        watch.event(PlayEvent(8, PlayStage.Failed, reason = Errors.PLAY_FAILED, message = "That playlist has no tracks to play."))
        assertEquals(PlayWatch.Progress("Not Yet Filled", "That playlist has no tracks to play.", failed = true, underWay = false), shown())

        // No answer, and a sequence that never says how it ended, are said as of any choice to play.
        val unanswered = watch.choose("Evening", shuffled = true)
        watch.sent(unanswered, 9)
        watch.answered(unanswered, Outcome.Lost(connected = true))
        assertEquals(Says.PLAY_NO_ANSWER, shown().words)
        val quiet = watch.choose("Evening", shuffled = true)
        watch.sent(quiet, 10)
        watch.answered(quiet, accepted)
        timer.pass(PlayWatch.QUIET_FOR)
        assertEquals(PlayWatch.Progress("Evening", Says.PLAY_NO_END, failed = true, underWay = false), shown())
    }

    @Test
    fun aSkipWithPartOfItsNumbersIsStillSaid() {
        assertEquals("Skipping to track 3…", Says.stage(PlayEvent(1, PlayStage.Skipping, of = 3)))
        assertEquals("Skipping to the track…", Says.stage(PlayEvent(1, PlayStage.Skipping)))
    }
}
