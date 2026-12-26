// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Up Next: the request, how its answer is read, when it is asked for, and what a look at it says
 * of a track that was put next.
 *
 * What the two sides have agreed on is in `Protocol/fixtures`, which [FixtureTests] reads. The
 * messages here are these tests' own.
 */
class UpNextTests {
    private val timer = FakeTimer()
    private val sent = ArrayList<UpNextWatch.Asking>()
    private var busy = false
    private var changes = 0
    private val watch = UpNextWatch(timer, { busy }, { sent.add(it) }, { changes += 1 })
    private val screen = Any()

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    private fun list(vararg titles: String, from: String = "music", more: Boolean = false) = Outcome.Done(
        reply("""{"id":4,"ok":true,"upNext":{"from":"$from","more":$more,"tracks":[${titles.joinToString(",") { """{"title":"$it","artist":"The Quartet"}""" }}]}}"""),
    )

    private fun refused(code: String, message: String) = Outcome.Refused(RemoteError(code, message))

    private val unknown = refused(Errors.BAD_REQUEST, "The helper does not know the request \"upNext\".")

    private fun state(title: String?, shuffle: Boolean = false, repeat: String = "off"): RemoteState {
        val track = title?.let { ""","track":{"title":"$it","artist":"The Quartet","album":"An Album","artwork":"track-$it"}""" }.orEmpty()
        val text = """{"type":"state","music":{"running":true,"allowed":true,"player":"playing","volume":100,"shuffle":$shuffle,"repeat":"$repeat"}$track,"format":{"available":false},"notices":[]}"""
        return assertIs<Incoming.State>(Messages.read(text)).state
    }

    /** Connected, with a track playing, Now Playing in sight and the first list there. */
    private fun begun(vararg next: String) {
        watch.shown(screen)
        watch.connected()
        watch.state(state("One"))
        timer.pass(UpNextWatch.AFTER_HELLO)
        watch.answered(sent.last(), list(*next))
    }

    private fun titles() = watch.listing?.lines?.map { it.title }

    @Test
    fun anAnswerAskedForWhileTheTrackBeforePlayedIsDroppedWheneverItComes() {
        begun("Two", "Three", "Four", "Five")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.state(state("Three"))
        watch.answered(sent[1], list("Elsewhere"))
        assertEquals(listOf("Four", "Five"), titles())
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.state(state("Four"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(4, sent.size)
        // The list has been asked for again by now, and that answer is still to come.
        watch.answered(sent[2], list("Elsewhere"))
        assertEquals(listOf("Five"), titles())
        assertTrue(watch.asking)
        watch.answered(sent[3], list("Five", "Six"))
        assertEquals(listOf("Five", "Six"), titles())
    }

    @Test
    fun aSecondAskingThatWasDueOutOfSightIsMadeWhenNowPlayingIsBack() {
        begun("Two", "Three")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[1], list("Two", "Three"))
        watch.hidden(screen)
        timer.pass(UpNextWatch.ONCE_MORE)
        assertEquals(2, sent.size)
        // The last answer is seconds old, and Music had not moved its list on in it.
        watch.shown(screen)
        assertEquals(3, sent.size)
    }

    /** The example of `Protocol/fixtures`, as far as the page. */
    @Test
    fun theListOfTheProtocolsExampleIsShownInItsParts() {
        val replies = Fixtures.read("replies.json")
        val listing = assertNotNull(reply(replies.getValue("upNext").toString()).upNext)
        assertEquals("Take Five", Says.comes(listing, null))
        assertEquals(
            listOf(
                UpNextRow.Title("Put next"), UpNextRow.Line(listing.lines[0]), UpNextRow.Title("Then"), UpNextRow.Line(listing.lines[1]),
                UpNextRow.Title("Autoplay", Says.AUTOPLAY_WHY), UpNextRow.Line(listing.lines[2]), UpNextRow.Last(Says.MORE_UP_NEXT),
            ),
            UpNextPage.rows(listing),
        )
        val nothing = assertNotNull(reply(replies.getValue("upNextWithNothing").toString()).upNext)
        assertEquals(UpNextInstead("Nothing comes after this track."), UpNextPage.instead(nothing, null))
    }

    // MARK: The messages

    @Test
    fun theRequestIsItsTypeAndNothingElse() {
        assertEquals("""{"id":41,"type":"upNext"}""", Request.UpNext.text(41))
    }

    @Test
    fun aListIsReadInItsOrderWithThePartEachLineStandsIn() {
        val came = assertNotNull(
            reply(
                """{"id":41,"ok":true,"upNext":{"from":"music","more":true,"tracks":[
                {"title":"Take Five","artist":"The Dave Brubeck Quartet","album":"Time Out","duration":324,"putNext":true,"artwork":"cover-1"},
                {"title":"So What","artist":"Miles Davis"},
                {"title":"Blue Train","autoplay":true,"putNext":true}]}}""",
            ).upNext,
        )
        assertTrue(came.fromMusic)
        assertTrue(came.more)
        assertEquals(listOf("Take Five", "So What", "Blue Train"), came.lines.map { it.title })
        assertEquals(listOf(UpNextPart.PutNext, UpNextPart.Follows, UpNextPart.Autoplay), came.lines.map { it.part })
        assertEquals(UpNextLine("Take Five", "The Dave Brubeck Quartet", "Time Out", 324.0, "cover-1", UpNextPart.PutNext), came.lines[0])
        assertEquals(UpNextLine("So What", "Miles Davis"), came.lines[1])
        assertEquals("The Dave Brubeck Quartet — Time Out", Says.under(came.lines[0]))
        assertEquals("Miles Davis", Says.under(came.lines[1]))
        assertEquals("", Says.under(came.lines[2]))
    }

    @Test
    fun aLineWithNoTitleKeepsItsPlaceAndWhatIsNoLineIsLeftOut() {
        val came = assertNotNull(reply("""{"id":4,"ok":true,"upNext":{"from":"music","later":1,"tracks":["x",{"artist":"Nobody","duration":-1,"later":[]},{"title":"So What"}]}}""").upNext)
        assertEquals(listOf("No title", "So What"), came.lines.map(Says::named))
        assertNull(came.lines[0].duration)
        assertFalse(came.more)
    }

    @Test
    fun anAnswerWithNoListIsNotAnEmptyOneAndALongOneIsCutAndSaidToBe() {
        assertNull(reply("""{"id":4,"ok":true}""").upNext)
        assertNull(reply("""{"id":4,"ok":true,"upNext":{"from":"music"}}""").upNext)
        assertEquals(UpNextListing(emptyList()), reply("""{"id":4,"ok":true,"upNext":{"from":"music","tracks":[]}}""").upNext)
        val long = assertNotNull((list(*Array(60) { "Track $it" })).reply.upNext)
        assertEquals(UpNextListing.MOST, long.lines.size)
        assertTrue(long.more)
    }

    @Test
    fun onlyMusicsOwnListIsTakenForMusics() {
        assertTrue(assertNotNull(list("Two").reply.upNext).fromMusic)
        assertFalse(assertNotNull(list("Two", from = "helper").reply.upNext).fromMusic)
        assertFalse(assertNotNull(list("Two", from = "somethingLater").reply.upNext).fromMusic)
        assertFalse(assertNotNull(reply("""{"id":4,"ok":true,"upNext":{"tracks":[{"title":"Two"}]}}""").upNext).fromMusic)
    }

    @Test
    fun aTracksPlaceIsCountedFromOneAndCapitalsAndSpacesDoNotCount() {
        val came = UpNextListing(listOf(UpNextLine("So What", "Miles Davis"), UpNextLine("Take  Five ", "the Dave Brubeck Quartet"), UpNextLine("Blue Train")))
        assertEquals(1, came.place("So What", "Miles Davis"))
        assertEquals(2, came.place("take five", "The Dave Brubeck Quartet"))
        // Another artist's track of the same name is not it. One with no artist named may be.
        assertNull(came.place("So What", "Somebody Else"))
        assertEquals(3, came.place("Blue Train", "John Coltrane"))
        assertNull(came.place("Blue Rondo", ""))
        // An accent that came as a character of its own is the same accent.
        assertEquals(1, UpNextListing(listOf(UpNextLine("Caf\u00e9"))).place("Cafe\u0301", ""))
    }

    // MARK: When it is asked for

    @Test
    fun itIsAskedForAMomentAfterAHelloWhileNowPlayingIsInSight() {
        watch.shown(screen)
        assertEquals(0, sent.size, "Nothing is asked with no connection.")
        watch.connected()
        watch.state(state("One"))
        timer.pass(UpNextWatch.AFTER_HELLO - 1)
        assertEquals(0, sent.size)
        assertFalse(watch.known)
        timer.pass(1)
        assertEquals(1, sent.size)
        assertTrue(watch.asking)
        watch.answered(sent[0], list("Two", "Three"))
        assertEquals(listOf("Two", "Three"), titles())
        assertTrue(watch.known)
        assertEquals(1, changes)
        // Never by the clock.
        timer.pass(3_600_000)
        assertEquals(1, sent.size)
    }

    @Test
    fun withNowPlayingOutOfSightNothingIsAskedUntilItComesInSight() {
        watch.connected()
        watch.state(state("One"))
        timer.pass(60_000)
        watch.state(state("Two"))
        timer.pass(60_000)
        assertEquals(0, sent.size)
        watch.shown(screen)
        assertEquals(1, sent.size)
        watch.answered(sent[0], list("Three"))

        // Out of sight and back within seconds asks nothing. A screen that comes before the old one goes counts as one in sight.
        val other = Any()
        watch.shown(other)
        watch.hidden(screen)
        assertEquals(1, sent.size)
        watch.hidden(other)
        watch.shown(screen)
        assertEquals(1, sent.size)
        // Back later asks: somebody at the Mac may have changed the queue.
        watch.hidden(screen)
        timer.pass(UpNextWatch.FRESH_FOR)
        watch.shown(screen)
        assertEquals(2, sent.size)
    }

    @Test
    fun whenTheTrackChangesTheRestMovesUpAndTheListIsAskedForAgain() {
        begun("Two", "Three")
        watch.state(state("Two"))
        assertEquals(listOf("Three"), titles())
        timer.pass(UpNextWatch.AFTER_CHANGE - 1)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(2, sent.size)
        watch.answered(sent[1], list("Three", "Four"))
        assertEquals(listOf("Three", "Four"), titles())

        // A track that was not the next one is from another list, and the old one goes.
        watch.state(state("Elsewhere"))
        assertNull(watch.listing)
        assertTrue(watch.known, "There is still a list to come.")
        // The same track told of again, further on, is no change.
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(3, sent.size)
        watch.state(state("Elsewhere"))
        timer.pass(60_000)
        assertEquals(3, sent.size)
    }

    @Test
    fun aListOfOneTrackIsNotSaidToBeEmptyOnceThatTrackPlaysBeforeMusicWasAsked() {
        begun("Two")
        fun line() = Says.comes(watch.listing, watch.said)
        assertEquals("Two", line())
        watch.state(state("Two"))
        assertEquals("…", line())
        assertEquals(UpNextInstead(Says.ASKING), UpNextPage.instead(watch.listing, watch.said))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[1], list("Three"))
        assertEquals("Three", line())

        // Nor when Music has not moved its list on yet, and still has the playing track for its only line.
        watch.state(state("Three"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[2], list("Three"))
        assertEquals("…", line())
        timer.pass(UpNextWatch.ONCE_MORE)
        assertEquals(4, sent.size)
        // Once Music has said that nothing comes, that is said.
        watch.answered(sent[3], list())
        assertEquals("nothing", line())
        timer.pass(60_000)
        assertEquals(4, sent.size)
    }

    @Test
    fun aTrackPutNextIsLookedForAgainWhereMusicHadThePlayingTrackAlone() {
        begun("Two")
        var found: UpNextWatch.Found? = null
        assertTrue(watch.putNext("Mine", "The Quartet") { found = it })
        watch.answered(sent.last(), list("One"))
        assertNull(found)
        timer.pass(UpNextWatch.ONCE_MORE)
        watch.answered(sent.last(), list("Mine", "Two"))
        assertEquals(UpNextWatch.Found.At(1), found)
    }

    @Test
    fun skipsOneAfterAnotherAskOnceAndAnAnswerForAnEarlierTrackIsDropped() {
        begun("Two", "Three", "Four", "Five")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(2, sent.size)
        // Skipped again before the answer has come: it would tell what came after the track before.
        watch.state(state("Three"))
        watch.answered(sent[1], list("Three", "Four", "Five"))
        assertEquals(listOf("Four", "Five"), titles())
        timer.pass(300)
        watch.state(state("Four"))
        timer.pass(UpNextWatch.AFTER_CHANGE - 1)
        assertEquals(2, sent.size)
        timer.pass(1)
        assertEquals(3, sent.size)
        watch.answered(sent[2], list("Five"))
        assertEquals(listOf("Five"), titles())
    }

    @Test
    fun aChangeOfShuffleOrRepeatAsksAgainAndTheListStaysMeanwhile() {
        begun("Two", "Three")
        watch.state(state("One", shuffle = true))
        assertEquals(listOf("Two", "Three"), titles())
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(2, sent.size)
        watch.answered(sent[1], list("Three", "Two"))
        watch.state(state("One", shuffle = true, repeat = "all"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(3, sent.size)
    }

    @Test
    fun anAnswerThatStillHasThePlayingTrackFirstIsAskedForOnceMoreAndThenBelieved() {
        begun("Two", "Three")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[1], list("Two", "Three"))
        // The playing track is not said to come next.
        assertEquals(listOf("Three"), titles())
        timer.pass(UpNextWatch.ONCE_MORE)
        assertEquals(3, sent.size)
        // It is there again: the same track is queued behind itself.
        watch.answered(sent[2], list("Two", "Three"))
        assertEquals(listOf("Two", "Three"), titles())
        timer.pass(60_000)
        assertEquals(3, sent.size)
    }

    @Test
    fun nothingIsAskedWhileAPlaySequenceIsUnderWay() {
        begun("Two")
        busy = true
        watch.state(state("Elsewhere"))
        timer.pass(20_000)
        assertEquals(1, sent.size)
        watch.opened()
        assertEquals(1, sent.size)
        busy = false
        timer.pass(UpNextWatch.LOOKS_AGAIN)
        assertEquals(2, sent.size)
        watch.answered(sent[1], list("Next There"))
        // One that ended with the same track playing may have lined up another list all the same.
        watch.choiceEnded()
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(3, sent.size)
    }

    @Test
    fun openingTheListAsksUnlessTheLastAnswerIsSecondsOld() {
        begun("Two")
        watch.opened()
        assertEquals(1, sent.size)
        timer.pass(UpNextWatch.FRESH_FOR)
        watch.opened()
        assertEquals(2, sent.size)
        // Tapped again before the answer: the one asking is enough.
        watch.opened()
        assertEquals(2, sent.size)
        assertEquals(listOf("Two"), titles())
    }

    @Test
    fun withNothingPlayingThereIsNoListAndNothingIsAsked() {
        begun("Two")
        watch.state(state(null))
        assertNull(watch.listing)
        timer.pass(60_000)
        watch.opened()
        assertEquals(1, sent.size)
        watch.state(state("One"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertEquals(2, sent.size)
    }

    // MARK: What there is to say

    @Test
    fun aHelperBuiltBeforeTheRequestIsAskedOnceForEachConnection() {
        watch.shown(screen)
        watch.connected()
        watch.state(state("One"))
        timer.pass(UpNextWatch.AFTER_HELLO)
        watch.answered(sent[0], unknown)
        assertTrue(watch.older)
        assertFalse(watch.known)
        assertNull(watch.listing)
        assertNull(watch.said, "The app says nothing of Up Next then.")
        watch.state(state("Two"))
        watch.opened()
        assertFalse(watch.putNext("Three", "") { error("There is nothing to look at.") })
        timer.pass(60_000)
        assertEquals(1, sent.size)

        // The helper was replaced by a newer one.
        watch.lost()
        watch.connected()
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_HELLO)
        assertEquals(2, sent.size)
        watch.answered(sent[1], list("Three"))
        assertTrue(watch.known)
        assertEquals(listOf("Three"), titles())
    }

    @Test
    fun aRefusalIsSaidInTheHelpersWordsAndStaysSaidUntilTheNextAnswer() {
        begun("Two")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[1], refused(Errors.MUSIC_TIMEOUT, " Music's list could not be read. "))
        assertNull(watch.listing)
        assertEquals("Music's list could not be read.", watch.said)
        assertTrue(watch.known)
        assertEquals("not known", Says.comes(watch.listing, watch.said))
        // At the next track the reason is likely the same, so the words do not come and go.
        watch.state(state("Three"))
        assertEquals("Music's list could not be read.", watch.said)
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[2], list("Four"))
        assertNull(watch.said)
        assertEquals("Four", Says.comes(watch.listing, watch.said))
    }

    @Test
    fun aMusicThatDoesNotKnowTheHelperIsToldOfAndOnceItDoesTheListIsAskedForAtOnce() {
        begun("Two")
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        assertFalse(watch.notPaired)
        watch.answered(sent[1], refused(Errors.MUSIC_NOT_PAIRED, "Music at the Mac does not know the helper as a remote yet."))
        assertTrue(watch.notPaired)
        assertTrue(watch.known)
        // It stays so over a track that changes, until an answer says otherwise.
        watch.state(state("Three"))
        assertTrue(watch.notPaired)
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[2], refused(Errors.MUSIC_NOT_PAIRED, "Music at the Mac does not know the helper as a remote yet."))

        // Somebody typed the passcode in Music.
        watch.mended()
        assertFalse(watch.notPaired)
        assertNull(watch.said)
        assertEquals(4, sent.size)
        watch.answered(sent[3], list("Four"))
        assertEquals("Four", Says.comes(watch.listing, watch.said, notPaired = watch.notPaired))

        // Music has forgotten its remotes, and then gives another reason. A lost connection leaves none.
        timer.pass(UpNextWatch.FRESH_FOR)
        watch.opened()
        watch.answered(sent[4], refused(Errors.MUSIC_NOT_PAIRED, "Music at the Mac does not know the helper as a remote yet."))
        assertTrue(watch.notPaired)
        watch.choiceEnded()
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[5], refused(Errors.UP_NEXT_UNAVAILABLE, "Music did not say what plays next."))
        assertFalse(watch.notPaired)
        assertEquals("Music did not say what plays next.", watch.said)
        watch.choiceEnded()
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[6], refused(Errors.MUSIC_NOT_PAIRED, ""))
        watch.lost()
        assertFalse(watch.notPaired)
    }

    @Test
    fun anAnswerThatDoesNotComeLeavesWhatWasReadAndSaysSoWhereNothingWas() {
        begun("Two")
        timer.pass(UpNextWatch.FRESH_FOR)
        watch.opened()
        watch.answered(sent[1], Outcome.Lost(connected = true))
        assertEquals(listOf("Two"), titles())
        assertNull(watch.said)

        watch.state(state("Elsewhere"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent[2], Outcome.Lost(connected = true))
        assertEquals("The helper did not answer.", watch.said)
        // It is asked again when it is opened, however soon.
        watch.opened()
        assertEquals(4, sent.size)
    }

    @Test
    fun whatIsSaidAfterTheWordsUpNext() {
        assertEquals("…", Says.comes(null, null))
        assertEquals("nothing", Says.comes(UpNextListing(emptyList()), null))
        assertEquals("Two", Says.comes(UpNextListing(listOf(UpNextLine(" Two "))), null))
        assertEquals("No title", Says.comes(UpNextListing(listOf(UpNextLine(""))), null))
    }

    @Test
    fun whenTheConnectionIsLostTheListGoesAndItIsAskedForAfterTheNextHello() {
        begun("Two")
        watch.state(state("Two"))
        watch.lost()
        assertNull(watch.listing)
        timer.pass(60_000)
        assertEquals(1, sent.size)
        watch.connected()
        watch.state(state("Two"))
        timer.pass(UpNextWatch.AFTER_HELLO)
        assertEquals(2, sent.size)

        // Another helper, or none: what was known of this one goes too, and an answer on its way is dropped.
        watch.forget()
        assertFalse(watch.known)
        watch.answered(sent[1], list("Three"))
        assertNull(watch.listing)
    }

    // MARK: The opened list

    private fun line(title: String, part: UpNextPart = UpNextPart.Follows) = UpNextLine(title, part = part)

    @Test
    fun theRowsHaveAHeadingWhereAPartBeginsAndNoneOverWhatSimplyFollows() {
        val put = line("Two", UpNextPart.PutNext)
        val rest = line("Three")
        val more = line("Four")
        val picked = line("Five", UpNextPart.Autoplay)
        assertEquals(listOf<UpNextRow>(UpNextRow.Line(rest), UpNextRow.Line(more)), UpNextPage.rows(UpNextListing(listOf(rest, more))))
        assertEquals(
            listOf(
                UpNextRow.Title("Put next"),
                UpNextRow.Line(put),
                UpNextRow.Title("Then"),
                UpNextRow.Line(rest),
                UpNextRow.Line(more),
                UpNextRow.Title("Autoplay", Says.AUTOPLAY_WHY),
                UpNextRow.Line(picked),
                UpNextRow.Last(Says.MORE_UP_NEXT),
            ),
            UpNextPage.rows(UpNextListing(listOf(put, rest, more, picked), more = true)),
        )
        // The parts in the order the helper has them, whatever that is.
        assertEquals(
            listOf(UpNextRow.Title("Autoplay", Says.AUTOPLAY_WHY), UpNextRow.Line(picked), UpNextRow.Title("Then"), UpNextRow.Line(rest)),
            UpNextPage.rows(UpNextListing(listOf(picked, rest))),
        )
    }

    @Test
    fun theListSaysWhoseItIsAndThatTheOneTrackRepeats() {
        val lines = listOf(line("Two"))
        assertEquals(listOf(UpNextRow.Note(Says.HELPERS_ACCOUNT), UpNextRow.Line(lines[0])), UpNextPage.rows(UpNextListing(lines, fromMusic = false)))
        assertEquals(listOf(UpNextRow.Note(Says.ONE_REPEATS), UpNextRow.Line(lines[0])), UpNextPage.rows(UpNextListing(lines), MusicRepeat.One))
        assertEquals(listOf<UpNextRow>(UpNextRow.Line(lines[0])), UpNextPage.rows(UpNextListing(lines), MusicRepeat.All))
        // A track that was put next waits while the playing one repeats, and the line on Now Playing says what comes in truth.
        assertEquals("this track again", Says.comes(UpNextListing(lines), null, MusicRepeat.One))
        assertEquals("Two", Says.comes(UpNextListing(lines), null, MusicRepeat.All))
    }

    @Test
    fun wordsStandInTheListsPlaceWhenItHasNoLine() {
        val none = UpNextListing(emptyList())
        assertEquals(emptyList(), UpNextPage.rows(null))
        assertEquals(emptyList(), UpNextPage.rows(none, MusicRepeat.One))
        assertEquals(UpNextInstead("Asking the helper…"), UpNextPage.instead(null, null))
        assertEquals(UpNextInstead("Music did not answer."), UpNextPage.instead(null, "Music did not answer."))
        assertEquals(UpNextInstead("Nothing comes after this track."), UpNextPage.instead(none, null))
        assertEquals(UpNextInstead(Says.NOTHING_BUT_THIS), UpNextPage.instead(none, null, MusicRepeat.One))
        assertNull(UpNextPage.instead(UpNextListing(listOf(line("Two"))), null))
    }

    // MARK: After Play next

    private val found = ArrayList<UpNextWatch.Found>()

    @Test
    fun aTrackPutNextIsLookedForAtOnceWhateverIsInSight() {
        watch.connected()
        watch.state(state("One"))
        timer.pass(60_000)
        assertEquals(0, sent.size)
        assertTrue(watch.putNext("Three", "The Quartet") { found.add(it) })
        assertEquals(1, sent.size)
        watch.answered(sent[0], list("Three", "Two"))
        assertEquals(listOf<UpNextWatch.Found>(UpNextWatch.Found.At(1)), found)
        assertEquals(listOf("Three", "Two"), titles())
        // It is told once, and with Now Playing out of sight nothing more is asked.
        watch.state(state("Three"))
        timer.pass(60_000)
        assertEquals(1, sent.size)
        assertEquals(1, found.size)
    }

    @Test
    fun aTrackThatIsNotInTheListYetIsLookedForTwiceMore() {
        begun("Two")
        watch.putNext("Three", "The Quartet") { found.add(it) }
        watch.answered(sent[1], list("Two"))
        assertEquals(0, found.size)
        assertEquals(listOf("Two"), titles())
        timer.pass(UpNextWatch.ONCE_MORE)
        assertEquals(3, sent.size)
        watch.answered(sent[2], list("Three", "Two"))
        assertEquals(listOf<UpNextWatch.Found>(UpNextWatch.Found.At(1)), found)

        // A Music that is slower with it has it the third time.
        watch.putNext("Four", "The Quartet") { found.add(it) }
        watch.answered(sent[3], list("Three", "Two"))
        timer.pass(UpNextWatch.ONCE_MORE)
        watch.answered(sent[4], list("Three", "Two"))
        assertEquals(1, found.size)
        timer.pass(UpNextWatch.A_LAST_TIME - 1)
        assertEquals(5, sent.size)
        timer.pass(1)
        watch.answered(sent[5], list("Four", "Three", "Two"))
        assertEquals(listOf<UpNextWatch.Found>(UpNextWatch.Found.At(1), UpNextWatch.Found.At(1)), found)

        // One that has not been in it three times over is said to be missing, and is looked for no more.
        watch.putNext("Five", "The Quartet") { found.add(it) }
        watch.answered(sent[6], list("Four"))
        timer.pass(UpNextWatch.ONCE_MORE)
        watch.answered(sent[7], list("Four"))
        timer.pass(UpNextWatch.A_LAST_TIME)
        watch.answered(sent[8], list("Four"))
        assertEquals(UpNextWatch.Found.Missing, found.last())
        assertEquals(3, found.size)
        timer.pass(60_000)
        assertEquals(9, sent.size)
    }

    @Test
    fun theHelpersOwnAccountTellsNothingOfWhatMusicDid() {
        begun("Two")
        watch.putNext("Three", "The Quartet") { found.add(it) }
        watch.answered(sent[1], list("Three", "Two", from = "helper"))
        assertEquals(listOf<UpNextWatch.Found>(UpNextWatch.Found.NotRead), found)
        assertEquals(listOf("Three", "Two"), titles())
    }

    @Test
    fun aLookThatCannotEndWellEndsAllTheSame() {
        begun("Two")
        // The helper refuses, the connection goes, Music stops, and another track is put next meanwhile.
        watch.putNext("Three", "") { found.add(it) }
        watch.answered(sent.last(), refused(Errors.MUSIC_TIMEOUT, "Music did not answer."))
        assertEquals(1, found.size)
        watch.putNext("Three", "") { found.add(it) }
        watch.answered(sent.last(), Outcome.Lost(connected = true))
        assertEquals(2, found.size)
        watch.putNext("Three", "") { found.add(it) }
        watch.lost()
        assertEquals(3, found.size)
        assertFalse(watch.putNext("Three", "") { error("There is no connection.") })
        watch.connected()
        watch.putNext("Three", "") { found.add(it) }
        watch.state(state(null))
        assertEquals(4, found.size)
        watch.state(state("One"))
        watch.putNext("Three", "") { found.add(it) }
        watch.putNext("Four", "") { found.add(it) }
        assertEquals(5, found.size)
        assertTrue(found.all { it == UpNextWatch.Found.NotRead })
        watch.answered(sent.last(), list("Four"))
        assertEquals(UpNextWatch.Found.At(1), found.last())
    }

    @Test
    fun aTrackThatPlaysAlreadyIsNotSaidToBeMissing() {
        begun("Two")
        watch.putNext("Three", "The Quartet") { found.add(it) }
        // The track before it ended meanwhile.
        watch.state(state("Three"))
        timer.pass(UpNextWatch.AFTER_CHANGE)
        watch.answered(sent.last(), list("Two"))
        assertEquals(listOf<UpNextWatch.Found>(UpNextWatch.Found.NotRead), found)
    }

    @Test
    fun whatTheLookFoundIsSaidWithTheTrackThatWasPutNext() {
        var told = 0
        val nexts = PlayWatch(timer) { told += 1 }
        fun words() = assertNotNull(nexts.progress).words

        val choice = nexts.next("Three")
        nexts.sent(choice, 7)
        nexts.answered(choice, Outcome.Done(Incoming.Reply(7, kotlinx.serialization.json.JsonObject(emptyMap()), null)))
        nexts.looking(choice)
        assertEquals("Plays next.", words())
        // It stays while the look goes on, which may be longer than an ending stays.
        timer.pass(PlayWatch.END_STAYS + 1_000)
        assertEquals("Plays next.", words())
        nexts.looked(choice, UpNextWatch.Found.At(1))
        assertEquals(PlayWatch.Progress("Three", "Plays next. It is first in Up Next.", failed = false, underWay = false), nexts.progress)
        timer.pass(PlayWatch.END_STAYS)
        assertNull(nexts.progress)
        // A look that ends after its choice has gone from the screen brings nothing back.
        val before = told
        nexts.looked(choice, UpNextWatch.Found.At(1))
        assertNull(nexts.progress)
        assertEquals(before, told)
    }

    @Test
    fun aTrackThatIsFurtherDownOrNotThereIsSaidSoAndIsNoWarning() {
        val nexts = PlayWatch(timer) {}
        fun afterALook(found: UpNextWatch.Found): PlayWatch.Progress {
            val choice = nexts.next("Three")
            nexts.sent(choice, 7)
            nexts.answered(choice, Outcome.Done(Incoming.Reply(7, kotlinx.serialization.json.JsonObject(emptyMap()), null)))
            nexts.looking(choice)
            nexts.looked(choice, found)
            return assertNotNull(nexts.progress)
        }
        assertEquals("It is number 3 in Up Next.", afterALook(UpNextWatch.Found.At(3)).words)
        assertEquals("Plays next.", afterALook(UpNextWatch.Found.NotRead).words)
        val missing = afterALook(UpNextWatch.Found.Missing)
        assertEquals("The helper put it next, and Up Next has no track by that name.", missing.words)
        assertFalse(missing.failed)
        // There is more to read in that, and it may matter.
        timer.pass(PlayWatch.END_STAYS)
        assertNotNull(nexts.progress)
        timer.pass(PlayWatch.FAILURE_STAYS)
        assertNull(nexts.progress)
    }

    @Test
    fun aLookChangesNothingOfAChoiceThatWasRefusedOrReplaced() {
        val nexts = PlayWatch(timer) {}
        val refusedOne = nexts.next("Three")
        nexts.sent(refusedOne, 7)
        nexts.answered(refusedOne, refused(Errors.PLAY_FAILED, "Nothing is playing to put it after."))
        nexts.looking(refusedOne)
        nexts.looked(refusedOne, UpNextWatch.Found.At(1))
        assertEquals("Nothing is playing to put it after.", assertNotNull(nexts.progress).words)

        val first = nexts.next("Three")
        val second = nexts.next("Four")
        nexts.looked(first, UpNextWatch.Found.At(1))
        assertEquals(PlayWatch.Progress("Four", "Asking the helper…", failed = false, underWay = true), nexts.progress)
        // A choice to play has no look.
        val play = nexts.choose("Five")
        nexts.looked(play, UpNextWatch.Found.At(1))
        assertEquals(PlayWatch.Progress("Five", "Asking the helper…", failed = false, underWay = true), nexts.progress)
        nexts.looked(second, UpNextWatch.Found.Missing)
        assertEquals("Five", assertNotNull(nexts.progress).title)
    }
}
