// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The words of a track. Every line here is made up: no song has them. The app for the Apple TV has the same tests. */
class LyricsTests {
    private fun line(at: Double?, text: String) = Lyrics.Line(at, text)

    private fun sheet(vararg lines: Lyrics.Line): LyricsSheet = assertNotNull(LyricsSheet.of(Lyrics(lines.toList())))

    /** The rows in short: the time, and the words or a dash for none. */
    private fun short(sheet: LyricsSheet): List<String> =
        sheet.rows.map { row -> row.text.ifEmpty { "-" }.let { words -> row.at?.let { "$it $words" } ?: words } }

    private fun reply(text: String): Incoming.Reply = assertIs<Incoming.Reply>(Messages.read(text))

    private fun fields(text: String) = Json.parseToJsonElement(text) as JsonObject

    // MARK: What the helper sends

    @Test
    fun theyAreAskedForByTheNameOfTheTracksPicture() {
        assertEquals(fields("""{"id":3,"type":"lyrics","ref":"track-7"}"""), fields(Request.Lyrics("track-7").text(3)))
        // With the listener's yes the service is named, and without it there is no `ask` at all.
        assertEquals(fields("""{"id":3,"type":"lyrics","ref":"track-7","ask":["lrclib"]}"""), fields(Request.Lyrics("track-7", listOf("lrclib")).text(3)))
        assertFalse("ask" in fields(Request.Lyrics("track-7", emptyList()).text(3)))
    }

    @Test
    fun theLinesAreReadWithTheirTimes() {
        val read = reply("""{"id":3,"ok":true,"lyrics":{"lines":[{"at":2.5,"text":" One "},{"text":"Two"},{"at":-1,"text":"Three"},{"at":9},7]}}""").lyrics
        assertEquals(Lyrics(listOf(line(2.5, "One"), line(null, "Two"), line(null, "Three"))), read)
        assertEquals(Lyrics(emptyList()), reply("""{"id":3,"ok":true,"lyrics":{"lines":[]}}""").lyrics)
        assertNull(reply("""{"id":3,"ok":true}""").lyrics)
        assertNull(reply("""{"id":3,"ok":true,"lyrics":{}}""").lyrics)
        val credited = assertNotNull(reply("""{"id":3,"ok":true,"lyrics":{"lines":[{"text":"One"}],"from":"elsewhere","credit":" Lyrics from Elsewhere "}}""").lyrics)
        assertEquals("Lyrics from Elsewhere", LyricsSheet.of(credited)?.credit)
        // Who had them, and that nothing is sung in the track.
        val nothing = reply("""{"id":3,"ok":true,"lyrics":{"from":" lrclib ","credit":"Lyrics from LRCLIB","instrumental":true,"lines":[]}}""").lyrics
        assertEquals(Lyrics(emptyList(), credit = "Lyrics from LRCLIB", from = "lrclib", nothingSung = true), nothing)
        assertEquals(Lyrics(emptyList()), reply("""{"id":3,"ok":true,"lyrics":{"instrumental":"yes","lines":[]}}""").lyrics)
    }

    // MARK: The rows

    @Test
    fun wordsThatLrclibHadSayWhoseTheyAreAndOthersDoNot() {
        fun from(who: String?) = assertNotNull(LyricsSheet.of(Lyrics(listOf(line(null, "One")), from = who)))
        assertTrue(from("lrclib").saysWhoseTheyAre)
        assertFalse(from("elsewhere").saysWhoseTheyAre)
        assertFalse(from(null).saysWhoseTheyAre)
        // The same words from another are another sheet, so that the page is drawn anew.
        assertFalse(from("lrclib") == from("elsewhere"))
    }

    @Test
    fun aStretchWithNoSingingHasARowWhereItIsLong() {
        val sheet = sheet(line(5.0, "One"), line(8.0, ""), line(12.9, "Two"), line(20.0, ""), line(22.0, ""), line(25.0, "Three"), line(30.0, ""))
        assertEquals(listOf("0.0 -", "5.0 One", "12.9 Two", "20.0 -", "25.0 Three", "30.0 -"), short(sheet))
        assertTrue(sheet.isTimed)
        // Sung soon after the start, there is no row before it.
        assertEquals(listOf("4.9 One"), short(sheet(line(4.9, "One"))))
        assertEquals(listOf("4.9 One"), short(sheet(line(0.0, ""), line(4.9, "One"))))
    }

    @Test
    fun theRowsAreInTheOrderOfTheirTimesAndWhatHasNoneIsLeftOut() {
        val sheet = sheet(line(9.0, "Three"), line(null, "A heading"), line(1.0, "One"), line(4.0, "Two"), line(4.0, "Two too"))
        assertEquals(listOf("1.0 One", "4.0 Two", "4.0 Two too", "9.0 Three"), short(sheet))
    }

    @Test
    fun wordsWithoutTimesKeepTheRoomBetweenTheirVerses() {
        val sheet = sheet(line(null, ""), line(null, "One"), line(null, ""), line(null, ""), line(null, "Two"), line(null, ""))
        assertEquals(listOf("One", "-", "Two"), short(sheet))
        assertFalse(sheet.isTimed)
        assertNull(sheet.rowAt(60.0))
        assertNull(sheet.nextAfter(0.0))
    }

    @Test
    fun withNoWordsThereIsNothingToShow() {
        assertNull(LyricsSheet.of(Lyrics(emptyList())))
        assertNull(LyricsSheet.of(Lyrics(listOf(line(null, ""), line(3.0, ""), line(40.0, "")))))
        // A time that stands beside no words does not make the others words with times.
        assertFalse(sheet(line(3.0, ""), line(null, "One")).isTimed)
    }

    @Test
    fun theRowThatIsSungIsTheLastThatWasBegun() {
        val sheet = sheet(line(1.0, "One"), line(4.0, "Two"), line(4.15, "Three"))
        for ((position, row) in listOf(0.0 to null, 0.75 to null, 0.8 to 0, 3.7 to 0, 3.8 to 1, 3.95 to 2, 500.0 to 2)) assertEquals(row, sheet.rowAt(position), "At $position s.")
    }

    @Test
    fun rowsThatAreBegunTogetherAreSungTogether() {
        val sheet = sheet(line(1.0, "One"), line(4.0, "Two"), line(4.0, "Two too"), line(9.0, "Three"))
        fun sung(position: Double) = sheet.rows.indices.filter { sheet.isSung(it, sheet.rowAt(position)) }.map { sheet.rows[it].text }
        assertEquals(emptyList(), sung(0.0))
        assertEquals(listOf("One"), sung(2.0))
        assertEquals(listOf("Two", "Two too"), sung(5.0))
        assertEquals(listOf("Three"), sung(9.0))
        assertEquals(1, sheet.rowAt(5.0), "The first of the two has the place, and the other stands below it.")
        assertFalse(sheet(line(null, "One"), line(null, "Two")).isSung(0, 0), "Without times nobody knows.")
        assertFalse(sheet.isSung(7, 7), "A place that is from another track's words.")
    }

    @Test
    fun itIsKnownWhenTheNextRowComesSoThatNobodyHasToLookMeanwhile() {
        val sheet = sheet(line(1.0, "One"), line(4.0, "Two"), line(4.0, "Two too"), line(9.0, "Three"))
        assertEquals(0.8, sheet.nextAfter(0.0)!!, 1e-9)
        assertEquals(1.8, sheet.nextAfter(2.0)!!, 1e-9)
        assertNull(sheet.nextAfter(9.0))
        // At the very moment it says, the next row is the one that is sung.
        for (position in listOf(0.0, 0.33, 2.0, 3.1, 5.7)) {
            val then = position + sheet.nextAfter(position)!! + 1e-6
            assertTrue(sheet.rowAt(then) != sheet.rowAt(position), "From $position s to $then s.")
        }
    }

    // MARK: When they are asked for

    /** The watch with what it sent, and a clock moved by hand. */
    private class Rig(open: Boolean = true) {
        val timer = FakeTimer()
        val askings = ArrayList<LyricsWatch.Asking>()
        var changes = 0
        val watch = LyricsWatch(timer, askings::add) { changes += 1 }
        val refs: List<String> get() = askings.map { it.ref }
        val asked: List<List<String>> get() = askings.map { it.ask }

        /** With a track, and the page open. */
        init {
            track("track-1")
            watch.isOpen = open
        }

        /** Music is on the track whose picture has this name, or on none, and plays or stands still. */
        fun track(name: String?, title: String = "A Made-up Song", plays: Boolean = true) =
            watch.track(name?.let { PictureWatch.Of(it, title, "The Made-up Quartet", "A Made-up Album") }, plays)

        /** How the last asking ended, or an earlier one. */
        fun answer(outcome: Outcome, place: Int = askings.size - 1) = watch.answered(askings[place], outcome)
    }

    private fun done(lyrics: String) = Outcome.Done(reply("""{"id":1,"ok":true,"lyrics":$lyrics}"""))
    private val words = done("""{"lines":[{"at":1,"text":"One"}]}""")
    private val noWords = done("""{"lines":[]}""")
    private fun refused(code: String, words: String, seconds: Int? = null) = Outcome.Refused(RemoteError(code, words, seconds))
    private val timeout = refused("musicTimeout", "Music did not answer.")
    private val sung = LyricsWatch.Shown.Words(sheet(line(1.0, "One")))
    private fun failed(words: String) = LyricsWatch.Shown.Said(words, failed = true)

    @Test
    fun theyAreAskedForOnceForEachTrackWhileThePageIsOpen() {
        val rig = Rig(open = false)
        assertEquals(emptyList(), rig.refs)
        rig.watch.isOpen = true
        assertEquals(listOf("track-1"), rig.refs)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        assertEquals(1, rig.changes)
        rig.track("track-1")
        rig.track("track-2")
        assertEquals(listOf("track-1", "track-2"), rig.refs)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(noWords)
        assertEquals(LyricsWatch.Shown.None, rig.watch.shown)
        // Going back to a track, and opening the page again, asks nothing. That there are none is kept as well.
        rig.track("track-1")
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        rig.track("track-2")
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        assertEquals(LyricsWatch.Shown.None, rig.watch.shown)
        assertEquals(2, rig.askings.size)
        // With the page closed a new track asks nothing until it is opened.
        rig.watch.isOpen = false
        rig.track("track-3")
        assertEquals(2, rig.askings.size)
        rig.watch.isOpen = true
        assertEquals("track-3", rig.refs.last())
    }

    @Test
    fun withNothingPlayingThereIsNothing() {
        val rig = Rig()
        rig.track(null)
        assertEquals(LyricsWatch.Shown.Nothing, rig.watch.shown)
        assertEquals(1, rig.askings.size)
    }

    @Test
    fun anAnswerThatComesLateIsForItsOwnTrack() {
        val rig = Rig()
        rig.track("track-2")
        rig.answer(words, 0)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(noWords, 1)
        assertEquals(LyricsWatch.Shown.None, rig.watch.shown)
        rig.track("track-1")
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        assertEquals(2, rig.askings.size)
        // One that failed says nothing of the track that plays by then.
        rig.track("track-3")
        rig.track("track-4")
        rig.answer(timeout, 2)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
    }

    @Test
    fun whatFailedIsTriedAgainAFewTimesAndThenLeft() {
        val rig = Rig()
        rig.answer(timeout)
        assertEquals<LyricsWatch.Shown>(failed("Music did not answer."), rig.watch.shown)
        rig.timer.pass(9_999)
        assertEquals(1, rig.askings.size)
        rig.timer.pass(1)
        assertEquals(2, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(failed("Music did not answer."), rig.watch.shown)
        // It may say how long to wait.
        rig.answer(refused("lyricsUnavailable", "Too much was asked.", 30))
        rig.timer.pass(29_999)
        assertEquals(2, rig.askings.size)
        rig.timer.pass(1)
        rig.answer(Outcome.Lost(connected = true))
        assertEquals<LyricsWatch.Shown>(failed("The helper did not answer."), rig.watch.shown)
        rig.timer.pass(600_000)
        assertEquals(3, rig.askings.size)
        assertEquals(0, rig.timer.waiting)
        // Opened again, it is asked anew.
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        assertEquals(4, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
    }

    @Test
    fun aNameThatIsAnotherSongsByNowIsAnotherTrack() {
        val rig = Rig()
        rig.answer(words)
        // Music was closed and opened again, and gives its numbers anew.
        rig.track("track-1", "Another Made-up Song")
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        assertEquals(listOf("track-1", "track-1"), rig.refs)
        rig.answer(noWords)
        assertEquals(LyricsWatch.Shown.None, rig.watch.shown)
        rig.track("track-1")
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        assertEquals(2, rig.askings.size)
    }

    @Test
    fun musicGoingOnAsksOnlyForWhatIsMissing() {
        val rig = Rig()
        rig.answer(words)
        rig.track("track-1", plays = false)
        rig.track("track-1")
        assertEquals(1, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        // A state that has nothing new asks nothing more, and neither does a pause while an answer is on its way.
        rig.track("track-2")
        rig.track("track-2")
        rig.track("track-2", plays = false)
        rig.track("track-2")
        assertEquals(2, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        // The words come in a pause as at any time: the helper asks Music for nothing.
        rig.track("track-2", plays = false)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
    }

    @Test
    fun whatWasLeftAfterAFewTriesIsAskedForOnceMoreAfterAPause() {
        val rig = Rig()
        repeat(3) {
            rig.answer(timeout)
            rig.timer.pass(10_000)
        }
        assertEquals(3, rig.askings.size)
        rig.track("track-1", plays = false)
        assertEquals(3, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(failed("Music did not answer."), rig.watch.shown)
        rig.track("track-1")
        assertEquals(4, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
    }

    @Test
    fun aPageThatWasClosedAsksNoMore() {
        val rig = Rig()
        rig.answer(timeout)
        rig.watch.isOpen = false
        rig.timer.pass(600_000)
        assertEquals(1, rig.askings.size)
    }

    @Test
    fun anAnswerWithNoListIsNoAnswer() {
        val rig = Rig()
        rig.answer(Outcome.Done(reply("""{"id":1,"ok":true}""")))
        assertEquals<LyricsWatch.Shown>(failed("The helper's answer had no list in it."), rig.watch.shown)
    }

    // MARK: The listener's yes

    private val notAllowedWords = "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it."
    private val notAllowed = refused("lyricsNotAllowed", notAllowedWords)
    private val lrclib = listOf(LyricsWatch.LRCLIB)

    @Test
    fun theListenerIsAskedWhereTheHelperWouldHaveToAskAServiceOnTheWeb() {
        val rig = Rig()
        assertEquals(listOf(emptyList()), rig.asked, "Until the listener has said yes, no service is named.")
        rig.answer(notAllowed)
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
        assertEquals(LyricsWatch.OF_LRCLIB, rig.watch.shown.inPlace)
        assertEquals(1, rig.changes)
        // That is no failure, and the helper is not asked again by itself.
        rig.timer.pass(600_000)
        assertEquals(1, rig.askings.size)
        // The listener says yes. The track is asked for again, and the service is named from then on.
        rig.watch.asks = lrclib
        assertEquals(listOf(emptyList(), lrclib), rig.asked)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        rig.track("track-2")
        assertEquals(lrclib, rig.asked.last())
    }

    @Test
    fun whatTheHelperHasAlreadyIsShownWhileTheQuestionStands() {
        val rig = Rig()
        rig.answer(notAllowed)
        // Another remote has had the next track looked up, and the helper gives its words to this one too.
        rig.track("track-2")
        assertEquals(listOf(emptyList(), emptyList()), rig.asked)
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        rig.track("track-1")
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
    }

    @Test
    fun aPageThatIsOpenedAgainAsksTheHelperAgain() {
        val rig = Rig()
        rig.answer(notAllowed)
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        assertEquals(2, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(notAllowed)
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
    }

    @Test
    fun anAskingFromBeforeTheYesDoesNotBringTheQuestionBack() {
        val rig = Rig()
        // The yes comes while the first asking is on its way.
        rig.watch.asks = lrclib
        assertEquals(listOf(emptyList(), lrclib), rig.asked)
        rig.answer(notAllowed, 0)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.answer(words, 1)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        // Said once more, it asks nothing.
        rig.watch.asks = listOf("lrclib")
        assertEquals(2, rig.askings.size)
    }

    @Test
    fun aYesThatIsSaidTwiceAsksOnce() {
        val rig = Rig()
        rig.answer(notAllowed)
        // The button says it, and so does the option that the button turns on.
        rig.watch.asks = lrclib
        rig.watch.asks = listOf("lrclib")
        assertEquals(listOf(emptyList(), lrclib), rig.asked)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        // Nor is what went wrong meanwhile taken for nothing.
        rig.answer(refused("lyricsUnavailable", "The lyrics could not be looked up just now.", 60))
        rig.watch.asks = listOf("lrclib")
        assertEquals(2, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(failed("The lyrics could not be looked up just now."), rig.watch.shown)
    }

    @Test
    fun anotherHelperIsAskedBeforeTheQuestionIsPutAgain() {
        val rig = Rig()
        rig.answer(notAllowed)
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
        // The remote is paired with another helper, which may have the words, or need not ask anybody for them.
        rig.watch.forget()
        rig.track("track-1")
        assertEquals(2, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
    }

    @Test
    fun aYesThatIsTakenBackNamesNoServiceAgain() {
        val rig = Rig()
        rig.watch.asks = lrclib
        rig.answer(words)
        rig.watch.asks = emptyList()
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
        assertEquals(2, rig.askings.size, "What came stays.")
        rig.track("track-2")
        assertEquals(emptyList(), rig.asked.last())
        rig.answer(notAllowed)
        assertEquals(LyricsWatch.Shown.Leave, rig.watch.shown)
        // With the page closed, a yes asks nothing until it is opened.
        rig.watch.isOpen = false
        rig.watch.asks = lrclib
        assertEquals(3, rig.askings.size)
        rig.watch.isOpen = true
        assertEquals(4, rig.askings.size)
        assertEquals(lrclib, rig.asked.last())
    }

    @Test
    fun aHelperThatHasNoServiceOfThatNameSaysSoInItsOwnWords() {
        val rig = Rig()
        rig.watch.asks = lrclib
        rig.answer(notAllowed)
        assertEquals<LyricsWatch.Shown>(LyricsWatch.Shown.Said(notAllowedWords, failed = false), rig.watch.shown)
        rig.timer.pass(600_000)
        assertEquals(2, rig.askings.size, "The listener has nothing more to say to it, and it is not asked again for this track.")
    }

    @Test
    fun aTrackInWhichNothingIsSungIsSaidToBeOne() {
        val rig = Rig()
        rig.answer(done("""{"from":"lrclib","instrumental":true,"lines":[]}"""))
        assertEquals<LyricsWatch.Shown>(LyricsWatch.Shown.NothingSung("lrclib"), rig.watch.shown)
        assertEquals("LRCLIB has this track as one in which nothing is sung.", rig.watch.shown.inPlace)
        rig.track("track-2")
        rig.answer(done("""{"instrumental":true,"lines":[]}"""))
        assertEquals("This track is listed as one in which nothing is sung.", rig.watch.shown.inPlace)
        // It is kept as words are.
        rig.track("track-1")
        assertEquals<LyricsWatch.Shown>(LyricsWatch.Shown.NothingSung("lrclib"), rig.watch.shown)
        assertEquals(2, rig.askings.size)
    }

    @Test
    fun aServiceThatIsLeftAloneIsAskedAgainOnceItsTimeIsOver() {
        val rig = Rig()
        rig.watch.asks = lrclib
        rig.answer(refused("lyricsUnavailable", "The lyrics could not be looked up just now.", 60))
        assertEquals<LyricsWatch.Shown>(failed("The lyrics could not be looked up just now."), rig.watch.shown)
        rig.timer.pass(59_999)
        assertEquals(2, rig.askings.size)
        rig.timer.pass(1)
        assertEquals(3, rig.askings.size)
        assertEquals(lrclib, rig.asked.last())
        // A helper with nobody to ask names no time, and is asked as after any failure.
        rig.answer(refused("lyricsUnavailable", "This helper has no way to look lyrics up."))
        rig.timer.pass(10_000)
        assertEquals(4, rig.askings.size)
    }

    @Test
    fun aTrackThatMusicHasLeftIsNoFault() {
        val rig = Rig()
        val gone = refused(Errors.WRONG_TRACK, "Music has gone on to another track.")
        rig.answer(gone)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
        rig.track("track-2")
        assertEquals(listOf("track-1", "track-2"), rig.refs)
        // Where the state says nothing of another track, it is asked for once more after a while.
        rig.answer(gone)
        rig.timer.pass(10_000)
        assertEquals(listOf("track-1", "track-2", "track-2"), rig.refs)
    }

    @Test
    fun anOlderHelperIsNotAskedAgainUntilThereIsAnother() {
        val rig = Rig()
        rig.answer(refused("badRequest", "The helper does not know the request \"lyrics\"."))
        val older = LyricsWatch.Shown.Said(LyricsWatch.OLDER_HELPER, failed = false)
        assertEquals<LyricsWatch.Shown>(older, rig.watch.shown)
        rig.track("track-2")
        rig.timer.pass(600_000)
        assertEquals(1, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(older, rig.watch.shown)
        rig.track(null)
        rig.watch.connected()
        rig.track("track-2")
        assertEquals(listOf("track-1", "track-2"), rig.refs)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
    }

    @Test
    fun aConnectionThatGoesTakesTheTrackWithItAndWhatWasMissingIsAskedForAfterIt() {
        val rig = Rig()
        rig.answer(Outcome.Lost(connected = false))
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown, "It is no fault of the asking.")
        rig.track(null)
        rig.timer.pass(60_000)
        assertEquals(listOf("track-1"), rig.refs)
        assertEquals(LyricsWatch.Shown.Nothing, rig.watch.shown)
        rig.watch.connected()
        rig.track("track-1")
        assertEquals(listOf("track-1", "track-1"), rig.refs)
        // What came is still there after the next one, and is not asked for again.
        rig.answer(words)
        rig.track(null)
        rig.watch.connected()
        rig.track("track-1")
        assertEquals(2, rig.askings.size)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
    }

    @Test
    fun aPageThatIsClosedAndOpenedMeanwhileHasTheAnswerOfTheFirstAsking() {
        val rig = Rig()
        rig.watch.isOpen = false
        rig.watch.isOpen = true
        assertEquals(1, rig.askings.size)
        rig.answer(words)
        assertEquals<LyricsWatch.Shown>(sung, rig.watch.shown)
    }

    @Test
    fun anotherHelpersWordsArePutAway() {
        val rig = Rig()
        rig.answer(words)
        rig.watch.forget()
        assertEquals(LyricsWatch.Shown.Nothing, rig.watch.shown)
        rig.track("track-1")
        assertEquals(2, rig.askings.size)
        assertEquals(LyricsWatch.Shown.Asking, rig.watch.shown)
    }

    @Test
    fun whatCameIsKeptForTheLastTracksAlone() {
        val rig = Rig()
        rig.answer(words)
        for (number in 2..21) {
            rig.track("track-$number")
            rig.answer(words)
        }
        assertEquals(21, rig.askings.size)
        rig.track("track-2")
        assertEquals(21, rig.askings.size)
        rig.track("track-1")
        assertEquals(22, rig.askings.size)
    }

    // MARK: With the music, or where the listener is

    private val timer = FakeTimer()
    private var changes = 0
    private val place = LyricsPlace(timer) { changes += 1 }

    @Test
    fun wordsThatWereMovedGoBackToTheMusicOnceTheyAreLeftAlone() {
        place.held(true, isTimed = true)
        place.moved(isTimed = true)
        assertTrue(place.isMoved)
        // However long the finger is on them, they stay under it.
        timer.pass(60_000)
        assertTrue(place.isMoved)
        place.held(false, isTimed = true)
        // They go on for a moment from the swipe, and the time counts from the end of that.
        timer.pass(700)
        place.moved(isTimed = true)
        timer.pass(LyricsPlace.WAITS - 1)
        assertTrue(place.isMoved)
        val told = changes
        timer.pass(1)
        assertFalse(place.isMoved)
        assertEquals(told + 1, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aFingerThatMovedNothingLeavesThemWithTheMusic() {
        place.held(true, isTimed = true)
        assertTrue(place.isHeld)
        place.held(false, isTimed = true)
        assertFalse(place.isHeld || place.isMoved)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aLineThatWasChosenAndAnotherTrackBringThemBackAtOnce() {
        place.moved(isTimed = true)
        place.back()
        assertFalse(place.isMoved)
        assertEquals(0, timer.waiting)
        val told = changes
        place.back()
        assertEquals(told, changes)
    }

    @Test
    fun wordsWithoutTimesStayWhereTheyWerePut() {
        place.held(true, isTimed = false)
        place.moved(isTimed = false)
        place.held(false, isTimed = false)
        timer.pass(600_000)
        assertTrue(place.isMoved)
        assertEquals(0, timer.waiting)
    }
}
