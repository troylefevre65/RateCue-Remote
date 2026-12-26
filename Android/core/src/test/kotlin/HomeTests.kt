// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * Apple Music's Home: the request, how its answer is read, and when it is asked for.
 *
 * The helper has the request since Dec 23, 2026, and `Protocol/fixtures` has its examples, which
 * `FixtureTests` reads. The answers read here are these tests' own, and the names in them are
 * made up.
 */
class HomeTests {
    private val timer = FakeTimer()
    private val sent = ArrayList<HomeWatch.Asking>()
    private val watch = HomeWatch(timer) { sent.add(it) }

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    private fun done(text: String = HOME) = Outcome.Done(reply(text))

    private fun refused(code: String, message: String) = Outcome.Refused(RemoteError(code, message))

    @Test
    fun anAnswerToAnEarlierAskingDoesNotCountWhileTheNextIsOnItsWay() {
        watch.wanted()
        watch.forget()
        watch.wanted()
        assertFalse(watch.answered(sent[0], done()))
        assertTrue(watch.asking)
        assertNull(watch.listing)
        assertTrue(watch.answered(sent[1], done()))
    }

    @Test
    fun aHomeThatCouldNotBeReadAgainIsAskedForTheNextTimeItIsInFront() {
        for (outcome in listOf(Outcome.Lost(connected = true), done("""{"id":4,"ok":true}"""))) {
            watch.again()
            watch.answered(sent.last(), done())
            watch.again()
            watch.answered(sent.last(), outcome)
            assertNotNull(watch.listing, "What came before stays on show, and no longer counts as new.")
            val before = sent.size
            watch.wanted()
            assertEquals(before + 1, sent.size)
            watch.answered(sent.last(), done())
        }
    }

    @Test
    fun theRequestIsItsTypeAndNothingElse() {
        val written = Json.parseToJsonElement(Request.Home.text(7))
        val wanted = buildJsonObject {
            put("id", 7)
            put("type", "home")
        }
        assertTrue(Fixtures.same(wanted, written), "home is written as ${Request.Home.text(7)}")
    }

    @Test
    fun homeIsReadInItsSectionsWithWhatEachLineIsAndWhoseItIs() {
        val home = assertNotNull(reply(HOME).home)
        assertEquals(listOf("Picked for You", "More Like Kind of Blue"), home.sections.map { it.title })
        assertEquals(listOf(null, "Because you played Kind of Blue"), home.sections.map { it.reason })

        val picked = home.sections[0].lines
        assertEquals(listOf(HomeKind.Album, HomeKind.Playlist, HomeKind.Station), picked.map { it.kind })
        assertEquals(listOf("Kind of Blue", "Late Night Standards", "Brubeck and Others"), picked.map { it.title })
        assertEquals(listOf("Miles Davis", "The Stand-in's Editors", ""), picked.map { it.by })
        assertEquals(5, picked[0].trackCount)
        assertEquals(listOf("Album — Miles Davis", "Playlist — The Stand-in's Editors", "Station"), picked.map(Says::under))

        assertEquals(4, home.lines)
        assertEquals(2, home.offered)
    }

    @Test
    fun aLineTheHelperGivesNoReferenceForIsShownAndNotOffered() {
        val picked = assertNotNull(reply(HOME).home).sections[0].lines
        // The album has a reference, and is opened. The playlist and the station have none.
        assertEquals(listOf(true, false, false), picked.map { it.offered })
        assertEquals(listOf(true, false, false), picked.map { it.opens })
        assertNull(picked[1].item)
        assertNull(picked[1].album)
    }

    @Test
    fun anAlbumOfHomeIsOpenedAsAnAlbumFoundByASearchWithItsReferenceUnchanged() {
        val line = assertNotNull(reply(HOME).home).sections[0].lines[0]
        val album = assertNotNull(line.album)
        assertEquals(EntryKind.Album, album.kind)
        assertEquals("Kind of Blue", album.title)
        assertEquals("Miles Davis", album.artist)
        assertEquals(5, album.trackCount)
        assertTrue(album.opens && album.playable)
        // The reference is the helper's, handed back as it came, in the request that lists the album's tracks.
        val asked = Json.parseToJsonElement(Request.Album(album.item).text(9))
        val wanted = Json.parseToJsonElement("""{"id":9,"type":"album","album":{"source":"catalog","albumId":268443092}}""")
        assertTrue(Fixtures.same(wanted, asked))
    }

    @Test
    fun aPlaylistTheHelperGivesAReferenceForIsOfferedAndPlayedAndNotOpened() {
        val text = """{"id":4,"ok":true,"home":{"sections":[{"title":"Made for You","items":[
            {"kind":"playlist","title":"Morning Mix","artist":"The Stand-in's Editors","item":{"source":"somethingLater","id":"pl.1"}},
            {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]}]}}"""
        val lines = assertNotNull(reply(text).home).sections[0].lines
        assertEquals(listOf(true, true), lines.map { it.offered })
        assertEquals(listOf(false, false), lines.map { it.opens })
        assertNull(lines[0].album)
        // Whatever the reference is, it is played with what the helper made, as it came.
        val asked = Json.parseToJsonElement(Request.Play(assertNotNull(lines[0].item)).text(11))
        val wanted = Json.parseToJsonElement("""{"id":11,"type":"play","item":{"source":"somethingLater","id":"pl.1"}}""")
        assertTrue(Fixtures.same(wanted, asked))
    }

    @Test
    fun whatThisBuildDoesNotKnowIsLeftOutAndASectionLeftWithNothingGoesWithIt() {
        val text = """{"id":4,"ok":true,"home":{"later":true,"sections":[
            {"title":"Videos for You","items":[{"kind":"musicVideo","title":"A Film"}]},
            {"title":"  Picked for You ","reason":"  ","later":1,"items":[
              {"kind":"musicVideo","title":"A Film"},
              {"kind":"album","title":"","artist":"Nobody"},
              {"kind":"album","artist":"Nobody"},
              "not a line",
              {"kind":"album","title":"Blue Train","artist":"John Coltrane","trackCount":-1,"later":"x","item":{"source":"catalog","albumId":724349101}}]},
            {"title":"No lines at all"},
            "not a section"]}}"""
        val home = assertNotNull(reply(text).home)
        assertEquals(listOf("Picked for You"), home.sections.map { it.title })
        assertNull(home.sections[0].reason)
        assertEquals(listOf("Blue Train"), home.sections[0].lines.map { it.title })
        assertNull(home.sections[0].lines[0].trackCount)

        // An answer with no list of sections is not a Home with nothing in it.
        assertNull(reply("""{"id":4,"ok":true,"home":{}}""").home)
        assertNull(reply("""{"id":4,"ok":true}""").home)
        assertEquals(emptyList(), assertNotNull(reply("""{"id":4,"ok":true,"home":{"sections":[]}}""").home).sections)
    }

    @Test
    fun homeIsAskedForWhenItComesInFrontAndNotAgainWithinAMinute() {
        assertNull(watch.listing)
        watch.wanted()
        assertEquals(1, sent.size)
        assertTrue(watch.asking)
        // In front again before the answer: the one asking is enough.
        watch.wanted()
        assertEquals(1, sent.size)

        assertTrue(watch.answered(sent[0], done()))
        assertFalse(watch.asking)
        assertEquals(2, assertNotNull(watch.listing).sections.size)
        assertNull(watch.said)
        assertFalse(watch.failed)

        // To an album and back, within the minute, asks nothing.
        timer.pass(HomeWatch.KEPT_FOR - 1)
        watch.wanted()
        assertEquals(1, sent.size)
        timer.pass(1)
        watch.wanted()
        assertEquals(2, sent.size)
    }

    @Test
    fun whatIsOnShowStaysWhileItIsAskedForAgainAndWhenNoAnswerComes() {
        watch.wanted()
        watch.answered(sent[0], done())
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.asking)
        assertEquals(2, assertNotNull(watch.listing).sections.size)

        assertTrue(watch.answered(sent[1], Outcome.Lost(connected = true)))
        assertEquals("The helper did not answer.", watch.said)
        assertTrue(watch.failed)
        assertEquals(2, assertNotNull(watch.listing).sections.size)
        // What did not come is asked for the next time Home is in front, however soon.
        watch.wanted()
        assertEquals(3, sent.size)
    }

    @Test
    fun withNoConnectionNothingIsSaidAndHomeIsAskedForAgainWhenItIsNextInFront() {
        watch.wanted()
        assertTrue(watch.answered(sent[0], Outcome.Lost(connected = false)))
        // The line at the top of the screen says that there is no connection.
        assertNull(watch.said)
        assertFalse(watch.failed)
        assertNull(watch.listing)
        watch.wanted()
        assertEquals(2, sent.size)
    }

    @Test
    fun aHelperBuiltBeforeHomeIsNotAskedAgainUntilThereIsANewConnection() {
        watch.wanted()
        assertTrue(watch.answered(sent[0], refused(Errors.BAD_REQUEST, "The helper does not know the request \"home\".")))
        assertTrue(watch.older)
        assertNull(watch.listing)
        // It is no failure, and nothing to tap: the list is for searching, as it was.
        assertNull(watch.said)
        assertFalse(watch.failed)
        assertEquals("Search Apple Music for songs or albums. Home is not here: the helper on the Mac does not have it yet.", Says.noHome(watch.older))

        timer.pass(10 * HomeWatch.KEPT_FOR)
        watch.wanted()
        assertEquals(1, sent.size)

        // The helper may have been replaced while the connection was away.
        watch.connected()
        assertFalse(watch.older)
        watch.wanted()
        assertEquals(2, sent.size)
        assertEquals("Search Apple Music for songs or albums.", Says.noHome(watch.older))
    }

    @Test
    fun aHomeThatAppleMusicDidNotGiveIsSaidAfterTheWordsForSearchingAndWhatWasShownIsPutAway() {
        watch.wanted()
        watch.answered(sent[0], done())
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        val words = "Apple Music did not answer."
        assertTrue(watch.answered(sent[1], refused(Errors.HOME_UNAVAILABLE, words)))
        // Searching needs no Home, and searching is what the list is for. So the words for it come first, and this is no warning.
        assertEquals("Search Apple Music for songs or albums. $words", watch.said)
        assertFalse(watch.failed)
        assertTrue(watch.unavailable)
        assertFalse(watch.older)
        assertFalse(watch.notAllowed)
        // What the helper will not give is not shown as what it gives.
        assertNull(watch.listing)

        // A tap on the words asks again, and so does Home coming in front.
        watch.again()
        assertEquals(3, sent.size)
        assertNull(watch.said)
        assertTrue(watch.answered(sent[2], done()))
        assertEquals(2, assertNotNull(watch.listing).sections.size)
        assertFalse(watch.failed)
        assertFalse(watch.unavailable)
    }

    @Test
    fun aHomeThatCannotBeGivenIsAskedAgainEachTimeHomeIsInFrontWithTheWordsLeftInSight() {
        // As the helpers released before the evening of Dec 23, 2026 answered where Apple did not know them. The later ones say it as a Home that is off.
        val words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."
        val shown = "Search Apple Music for songs or albums. $words"
        watch.wanted()
        assertTrue(watch.answered(sent[0], refused(Errors.HOME_UNAVAILABLE, words)))
        assertEquals(shown, watch.said)
        assertFalse(watch.failed)
        // The helper asks Apple afresh each time, so the app asks the helper each time. The words do not blink meanwhile.
        watch.wanted()
        assertEquals(2, sent.size)
        assertTrue(watch.asking)
        assertEquals(shown, watch.said)
        assertTrue(watch.answered(sent[1], refused(Errors.HOME_UNAVAILABLE, words)))
        assertEquals(shown, watch.said)
        // The day Apple Music gives it, Home is there with nothing done at the phone.
        watch.wanted()
        assertTrue(watch.answered(sent[2], done()))
        assertNull(watch.said)
        assertFalse(watch.unavailable)
        assertEquals(2, assertNotNull(watch.listing).sections.size)
        // What one helper said of its Home is not said of another's.
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.answered(sent[3], refused(Errors.HOME_UNAVAILABLE, words)))
        watch.forget()
        assertFalse(watch.unavailable)
        assertNull(watch.said)
    }

    @Test
    fun aHomeThatIsNotTurnedOnAtTheMacIsSaidQuietlyAndAskedForEachTimeItIsInFront() {
        val words = "Apple Music's Home is off at the Mac. The helper's setup turns it on there."
        val shown = "Search Apple Music for songs or albums. $words"
        watch.wanted()
        assertTrue(watch.answered(sent[0], refused(Errors.HOME_NOT_ALLOWED, words)))
        // It is how every helper begins, and no fault. The list is for searching, and the words say how Home is turned on.
        assertTrue(watch.notAllowed)
        assertFalse(watch.failed)
        assertFalse(watch.older)
        assertNull(watch.listing)
        assertEquals(shown, watch.said)

        // The helper answers it without asking Apple. So it is asked each time Home is in front, and the words stay meanwhile.
        watch.wanted()
        assertEquals(2, sent.size)
        assertTrue(watch.asking)
        assertEquals(shown, watch.said)
        assertTrue(watch.answered(sent[1], refused(Errors.HOME_NOT_ALLOWED, words)))
        assertEquals(shown, watch.said)

        // A tap on the words asks too, and then they go while the answer is on its way.
        watch.again()
        assertEquals(3, sent.size)
        assertNull(watch.said)
        // Turned on at the Mac meanwhile, Home is there.
        assertTrue(watch.answered(sent[2], done()))
        assertFalse(watch.notAllowed)
        assertNull(watch.said)
        assertEquals(2, assertNotNull(watch.listing).sections.size)

        // Turned off again there, what was shown is put away and the words are back.
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        val leave = "macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music."
        assertTrue(watch.answered(sent[3], refused(Errors.HOME_NOT_ALLOWED, leave)))
        assertNull(watch.listing)
        assertTrue(watch.notAllowed)
        assertFalse(watch.failed)
        assertEquals("Search Apple Music for songs or albums. $leave", watch.said)

        // With the connection gone, the line at the top of the screen says so, and this says nothing.
        watch.wanted()
        assertTrue(watch.answered(sent[4], Outcome.Lost(connected = false)))
        assertFalse(watch.notAllowed)
        assertNull(watch.said)

        // What one helper said of its Home is not said of another's.
        watch.wanted()
        assertTrue(watch.answered(sent[5], refused(Errors.HOME_NOT_ALLOWED, "")))
        assertEquals("Search Apple Music for songs or albums.", watch.said)
        watch.forget()
        assertFalse(watch.notAllowed)
        assertNull(watch.said)
    }

    @Test
    fun whyThereIsNoHomeIsHadWithoutTheWordsForSearching() {
        assertNull(watch.why)
        watch.wanted()
        // While the first asking is on its way there is nothing to say.
        assertNull(watch.why)
        val words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."
        assertTrue(watch.answered(sent[0], refused(Errors.HOME_NOT_ALLOWED, " $words ")))
        assertEquals(words, watch.why)
        // Asked again as Home comes in front, the words stay in sight.
        watch.wanted()
        assertEquals(words, watch.why)
        assertTrue(watch.answered(sent[1], refused(Errors.HOME_UNAVAILABLE, "Apple Music did not answer.")))
        assertEquals("Apple Music did not answer.", watch.why)
        // Asked at a tap, they go while the answer is on its way.
        watch.again()
        assertNull(watch.why)
        // A Home with nothing in it that the helper plays.
        assertTrue(watch.answered(sent[2], done("""{"id":4,"ok":true,"home":{"sections":[]}}""")))
        assertEquals(Says.HOME_EMPTY, watch.why)
        // A Home to show has nothing to say.
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.answered(sent[3], done()))
        assertNull(watch.why)
        // A fault is said as one, and is not this.
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.answered(sent[4], Outcome.Lost(connected = true)))
        assertTrue(watch.failed)
        assertNull(watch.why)
        // A refusal with no words has none here either.
        watch.wanted()
        assertTrue(watch.answered(sent[5], refused(Errors.HOME_NOT_ALLOWED, "")))
        assertNull(watch.why)
        // A helper built before Home.
        watch.wanted()
        assertTrue(watch.answered(sent[6], refused(Errors.BAD_REQUEST, "The helper does not know the request \"home\".")))
        assertEquals(Says.HOME_OLDER_HELPER, watch.why)
        watch.forget()
        assertNull(watch.why)
    }

    @Test
    fun aHelperWithoutApplesHomeGivesItsOwnSectionAndSaysInANoteWhyTheRestIsMissing() {
        val words = "Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac."
        val text = """{"id":4,"ok":true,"home":{"note":" $words ","sections":[{"title":"Your stations","kept":true,"items":[
            {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]}]}}"""
        watch.wanted()
        assertTrue(watch.answered(sent[0], done(text)))
        val home = assertNotNull(watch.listing)
        assertEquals(words, home.note)
        assertEquals(listOf("Your stations"), home.sections.map { it.title })
        // The section is on show, and nothing is said where the search is. The note is why the rest is missing.
        assertNull(watch.said)
        assertFalse(watch.failed)
        assertEquals(words, watch.why)
        // Asked again when it has been kept its minute, with the note left in sight meanwhile.
        watch.wanted()
        assertEquals(1, sent.size)
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertEquals(2, sent.size)
        assertEquals(words, watch.why)
        // The day Apple gives its part, the note is gone with nothing done at the phone.
        assertTrue(watch.answered(sent[1], done()))
        assertNull(assertNotNull(watch.listing).note)
        assertNull(watch.why)

        // A note with no sections: the words for searching, and then the helper's.
        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.answered(sent[2], done("""{"id":5,"ok":true,"home":{"sections":[],"note":"$words"}}""")))
        assertEquals("Search Apple Music for songs or albums. $words", watch.said)
        assertEquals(words, watch.why)
        // A note that is not words is no note.
        assertNull(assertNotNull(reply("""{"id":6,"ok":true,"home":{"sections":[],"note":7}}""").home).note)
        assertNull(assertNotNull(reply("""{"id":6,"ok":true,"home":{"sections":[],"note":"  "}}""").home).note)
    }

    @Test
    fun aBadRequestThatIsNotAnUnknownRequestIsARefusalAndNotAnOlderHelper() {
        watch.wanted()
        assertTrue(watch.answered(sent[0], refused(Errors.BAD_REQUEST, "home takes no fields.")))
        assertFalse(watch.older)
        assertEquals("home takes no fields.", watch.said)
        assertTrue(watch.failed)
    }

    @Test
    fun aHomeWithNothingInItSaysSoAndAnAnswerWithNoListIsAFailure() {
        watch.wanted()
        assertTrue(watch.answered(sent[0], done("""{"id":4,"ok":true,"home":{"sections":[]}}""")))
        // The helper gives the lines it plays, so a Home of playlists and stations comes with nothing in it.
        assertEquals("Search Apple Music for songs or albums. Apple Music's Home has nothing that the helper plays.", watch.said)
        assertFalse(watch.failed)
        assertFalse(watch.notAllowed)
        assertEquals(0, assertNotNull(watch.listing).lines)

        timer.pass(HomeWatch.KEPT_FOR)
        watch.wanted()
        assertTrue(watch.answered(sent[1], done("""{"id":5,"ok":true}""")))
        assertEquals(Says.NO_LIST, watch.said)
        assertTrue(watch.failed)
        watch.wanted()
        assertEquals(3, sent.size)
    }

    @Test
    fun anAnswerToAnEarlierAskingDoesNotCountAndAnAnswerCountsOnce() {
        watch.wanted()
        // Paired with another helper meanwhile: what the first was asked is not this one's Home.
        watch.forget()
        assertFalse(watch.asking)
        assertFalse(watch.answered(sent[0], done()))
        assertNull(watch.listing)

        watch.wanted()
        assertTrue(watch.answered(sent[1], done()))
        assertFalse(watch.answered(sent[1], refused(Errors.HOME_UNAVAILABLE, "No.")))
        assertEquals(2, assertNotNull(watch.listing).sections.size)

        watch.forget()
        assertNull(watch.listing)
        assertNull(watch.said)
    }

    @Test
    fun aTapAsksAgainOnceAndNotWhileAnAnswerIsOnItsWay() {
        watch.again()
        watch.again()
        assertEquals(1, sent.size)
        watch.answered(sent[0], done())
        // Asked for by a tap, it is asked for whatever its age.
        watch.again()
        assertEquals(2, sent.size)
    }

    private companion object {
        /** A Home with lines the helper does not play, which have no reference. The albums are of the stand-in's catalog, and the rest is made up. */
        const val HOME = """{"id":4,"ok":true,"home":{"sections":[
            {"title":"Picked for You","items":[
              {"kind":"album","title":"Kind of Blue","artist":"Miles Davis","trackCount":5,"item":{"source":"catalog","albumId":268443092}},
              {"kind":"playlist","title":"Late Night Standards","artist":"The Stand-in's Editors"},
              {"kind":"station","title":"Brubeck and Others"}]},
            {"title":"More Like Kind of Blue","reason":"Because you played Kind of Blue","items":[
              {"kind":"album","title":"Blue Train","artist":"John Coltrane","item":{"source":"catalog","albumId":724349101}}]}]}}"""
    }
}
