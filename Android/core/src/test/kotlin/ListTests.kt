// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** A list that comes a page at a time: when a page is asked for, and which answer counts. */
class ListTests {
    private val asked = ArrayList<ListWatch.Asking>()
    private val watch = ListWatch { asked.add(it) }

    private fun song(place: Int) = Entry(EntryKind.Song, "Song $place", "A", item = ItemReference(buildJsonObject { put("place", place) }))

    /** `count` lines of a list of `total`, from the one after `from`. */
    private fun page(from: Int, count: Int, total: Int, revision: String? = "r1") =
        ListPage((from until from + count).map(::song), count, total, from, revision)

    private fun places() = watch.lines.map { (it.item.fields.getValue("place") as kotlinx.serialization.json.JsonPrimitive).content.toInt() }

    @Test
    fun theTopIsAskedForAndThenThePageAfterWhatHasCome() {
        watch.begin()
        assertEquals(1, asked.size)
        assertEquals(0, asked[0].offset)
        assertEquals(Wire.PAGE, asked[0].limit)
        assertFalse(asked[0].fresh)
        assertTrue(watch.asking)
        assertNull(watch.total)

        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[0], page(0, 100, 250)))
        assertFalse(watch.asking)
        assertEquals(250, watch.total)
        assertEquals(100, watch.lines.size)
        assertFalse(watch.complete)

        // Far from the end of what has come, nothing is asked for.
        watch.near(10)
        assertEquals(1, asked.size)
        watch.near(100 - ListWatch.AHEAD)
        assertEquals(2, asked.size)
        assertEquals(100, asked[1].offset)
        // One page at a time.
        watch.near(99)
        assertEquals(2, asked.size)

        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[1], page(100, 100, 250)))
        assertEquals(200, watch.lines.size)
        watch.near(199)
        assertEquals(200, asked[2].offset)
        watch.answered(asked[2], page(200, 50, 250))
        assertEquals((0 until 250).toList(), places())
        assertTrue(watch.complete)

        watch.near(249)
        watch.again()
        assertEquals(3, asked.size, "A list that has all come is not asked for more.")
    }

    @Test
    fun aLineThisBuildCannotReadHasTheNearestPlaceOnItsPage() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.near(99)
        // The last two of these hundred are of a kind of a later version.
        watch.answered(asked[1], page(100, 98, 300).copy(count = 100))
        watch.near(197)
        assertEquals(200, asked[2].offset)
        watch.answered(asked[2], page(200, 100, 300))
        assertEquals(197, watch.indexOf(197))
        assertEquals(197, watch.indexOf(199), "The last line that can be read before it.")
        assertEquals(198, watch.indexOf(200))
    }

    @Test
    fun aPageFromAnotherPlaceThanWasAskedForIsNotShown() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.near(99)
        // It is of the same list. Shown, it would leave out a hundred lines before it.
        assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked[1], page(200, 100, 300)))
        assertEquals((0 until 100).toList(), places())
    }

    @Test
    fun pagesThatDoNotFitAreCountedAnewOnceOneHasFitted() {
        watch.begin()
        // More of them in all than are borne in a row.
        for (round in 0..ListWatch.MOST_MISFITS) {
            watch.answered(asked.last(), page(0, 100, 300, "r$round"))
            watch.near(99)
            assertEquals(ListWatch.Then.SHOWN, watch.answered(asked.last(), page(100, 100, 300, "r$round")))
            watch.near(199)
            assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked.last(), page(200, 100, 300, "r${round + 1}")))
        }
    }

    @Test
    fun aPageBeforeTheFirstLineThatDidNotComeIsNotAskedForAtEveryMove() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.to(990)
        watch.answered(asked[1], lettered(990, 10))
        watch.nearTop(0)
        assertTrue(watch.failed(asked[2]))
        watch.nearTop(0)
        assertEquals(3, asked.size)
        // No page comes after these lines. Once the listener has asked again, the next move asks for the one before.
        watch.again()
        watch.nearTop(0)
        assertEquals(4, asked.size)
        assertEquals(890, asked[3].offset)
    }

    /** A page as the helper's first of a list of 1,000: its letters say that B begins after 400 lines and Z after 990. */
    private fun lettered(from: Int, count: Int, total: Int = 1_000) =
        page(from, count, total).copy(letters = if (from == 0) listOf(Letter("A", 0), Letter("B", 400), Letter("Z", 990)) else emptyList())

    @Test
    fun aLineIsUnderTheLetterThatBeginsWithItOrBeforeIt() {
        assertEquals(0, watch.letterAt(0), "No list has come.")
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        assertEquals(0, watch.letterAt(0))
        assertEquals(0, watch.letterAt(99))

        // The page at B, and then the one before it: the first line of B is now the hundred and first on show.
        watch.to(400)
        watch.answered(asked[1], lettered(400, 100))
        assertEquals(1, watch.letterAt(0))
        assertEquals(1, watch.letterAt(99))
        watch.nearTop(0)
        watch.answered(asked[2], lettered(300, 100))
        assertEquals(0, watch.letterAt(0))
        assertEquals(0, watch.letterAt(99))
        assertEquals(1, watch.letterAt(100))

        watch.to(990)
        watch.answered(asked[3], lettered(990, 10))
        assertEquals(2, watch.letterAt(0))
    }

    @Test
    fun aLetterWhoseLinesHaveComeIsGoneToWithNothingAsked() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        assertEquals(listOf(Letter("A", 0), Letter("B", 400), Letter("Z", 990)), watch.letters)
        assertEquals(0, watch.indexOf(0))
        assertEquals(57, watch.indexOf(57))
        assertNull(watch.indexOf(400), "The lines under B have not come.")
        assertFalse(watch.to(0), "A is on show, so nothing is asked for.")
        assertEquals(1, asked.size)
        // The letters stay when a later page comes without them, as every later page does.
        watch.near(99)
        watch.answered(asked[1], lettered(100, 100))
        assertEquals(3, watch.letters.size)
        assertEquals(150, watch.indexOf(150))
    }

    @Test
    fun aLetterFarDownIsGoneToByAskingForThePageAtIt() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        val run = watch.run
        assertTrue(watch.to(400))
        assertEquals(400, asked[1].offset)
        assertEquals(Wire.PAGE, asked[1].limit)
        assertTrue(watch.asking)
        assertEquals((0 until 100).toList(), places(), "What is on show stays until the page has come.")
        assertEquals(run, watch.run)

        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[1], lettered(400, 100)))
        assertEquals((400 until 500).toList(), places())
        assertEquals(run + 1, watch.run, "Other lines: the screen shows them from their first.")
        assertEquals(0, watch.before)
        assertFalse(watch.topped)
        assertFalse(watch.complete)
        assertEquals(0, watch.indexOf(400))
        assertEquals(99, watch.indexOf(499))
        assertNull(watch.indexOf(399))
        assertNull(watch.indexOf(500))
        assertEquals(1_000, watch.total)
        assertEquals(3, watch.letters.size)

        // The page after comes as the listener nears the end, as before.
        watch.near(99)
        assertEquals(500, asked[2].offset)
        watch.answered(asked[2], lettered(500, 100))
        assertEquals((400 until 600).toList(), places())
        assertEquals(0, watch.before)
    }

    @Test
    fun theLinesBeforeALetterComeAsTheListenerGoesUp() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.to(400)
        watch.answered(asked[1], lettered(400, 100))
        val run = watch.run

        // Far from the first line, nothing is asked for.
        watch.nearTop(ListWatch.AHEAD)
        assertEquals(2, asked.size)
        watch.nearTop(ListWatch.AHEAD - 1)
        assertEquals(300, asked[2].offset)
        assertEquals(100, asked[2].limit)
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[2], lettered(300, 100)))
        assertEquals((300 until 500).toList(), places())
        assertEquals(100, watch.before, "The screen moves its place down by as many lines.")
        assertEquals(run, watch.run)
        assertEquals(100, watch.indexOf(400))
        assertEquals(0, watch.indexOf(300))

        // And on up to the top, where the last page before is as long as what is missing.
        watch.nearTop(0)
        watch.answered(asked[3], lettered(200, 100))
        watch.nearTop(0)
        watch.answered(asked[4], lettered(100, 100))
        watch.nearTop(0)
        assertEquals(0, asked[5].offset)
        watch.answered(asked[5], lettered(0, 100))
        assertEquals((0 until 500).toList(), places())
        assertEquals(400, watch.before)
        assertTrue(watch.topped)
        watch.nearTop(0)
        assertEquals(6, asked.size, "With the first line on show there is no page before it.")
        assertEquals(400, watch.indexOf(400))
    }

    @Test
    fun aLetterNearTheTopLeavesAShortPageBeforeIt() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 1_000).copy(letters = listOf(Letter("A", 0), Letter("C", 140))))
        watch.to(140)
        watch.answered(asked[1], page(140, 100, 1_000))
        watch.nearTop(0)
        assertEquals(40, asked[2].offset)
        assertEquals(100, asked[2].limit)
        watch.answered(asked[2], page(40, 100, 1_000))
        watch.nearTop(0)
        assertEquals(0, asked[3].offset)
        assertEquals(40, asked[3].limit, "No line is asked for twice.")
        watch.answered(asked[3], page(0, 40, 1_000))
        assertEquals((0 until 240).toList(), places())
    }

    @Test
    fun aLetterAtTheEndShowsTheLastLinesAndNothingIsAskedForAfterThem() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.to(990)
        watch.answered(asked[1], lettered(990, 10))
        assertEquals((990 until 1_000).toList(), places())
        assertTrue(watch.complete)
        watch.near(9)
        assertEquals(2, asked.size)
        watch.nearTop(0)
        assertEquals(890, asked[2].offset)
    }

    @Test
    fun aLetterGoneToDropsThePageThatWasOnItsWay() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.near(99)
        watch.to(990)
        // The page after the top comes late, and is no longer wanted.
        assertEquals(ListWatch.Then.DROPPED, watch.answered(asked[1], lettered(100, 100)))
        assertTrue(watch.asking)
        // Another letter chosen before the first has come: only the last counts.
        watch.to(400)
        assertEquals(ListWatch.Then.DROPPED, watch.answered(asked[2], lettered(990, 10)))
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[3], lettered(400, 100)))
        assertEquals((400 until 500).toList(), places())
    }

    @Test
    fun aPageAtALetterOfALibraryReadAgainBeginsTheListAgain() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.to(400)
        // A track was added meanwhile: the letter may begin elsewhere now.
        assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked[1], page(400, 100, 1_001, revision = "r2")))
        assertEquals(0, asked[2].offset)
        assertEquals((0 until 100).toList(), places())
        watch.answered(asked[2], page(0, 100, 1_001, revision = "r2").copy(letters = listOf(Letter("A", 0), Letter("B", 401))))
        assertEquals(listOf(Letter("A", 0), Letter("B", 401)), watch.letters)

        // A page before that is shorter than was asked for would leave lines out, and is not shown.
        watch.to(401)
        watch.answered(asked[3], page(401, 100, 1_001, revision = "r2"))
        watch.nearTop(0)
        assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked[4], page(301, 60, 1_001, revision = "r2")))
    }

    @Test
    fun aPageAtALetterThatDidNotComeLeavesWhatWasOnShow() {
        watch.begin()
        watch.answered(asked[0], lettered(0, 100))
        watch.to(400)
        assertTrue(watch.failed(asked[1]))
        assertFalse(watch.asking)
        assertEquals((0 until 100).toList(), places())
        // Asked again, the list goes on from what is on show. The letter is the listener's to choose again.
        watch.again()
        assertEquals(100, asked[2].offset)
        assertTrue(watch.to(400))
        assertEquals(400, asked[3].offset)
    }

    @Test
    fun aLetterIsNotGoneToInAListThatHasNoSuchLine() {
        assertFalse(watch.to(5), "Nothing has come yet.")
        watch.begin()
        watch.answered(asked[0], page(0, 3, 3))
        assertFalse(watch.to(3))
        assertFalse(watch.to(-1))
        assertEquals(1, asked.size)
    }

    @Test
    fun theLettersOfAListAreReadAsFarAsTheyMakeSense() {
        fun read(letters: String) = assertNotNull(
            assertIs<Incoming.Reply>(
                Messages.read("""{"id":1,"ok":true,"library":{"list":"artists","total":50,"offset":0,"revision":"r","items":[],"letters":$letters}}"""),
            ).library,
        ).page.letters
        assertEquals(listOf(Letter("A", 0), Letter("M", 20), Letter("#", 48)), read("""[{"letter":"A","offset":0},{"letter":"M","offset":20},{"letter":"#","offset":48}]"""))
        // One with no letter or no place is left out, and so is one that does not come after the one before it.
        assertEquals(
            listOf(Letter("A", 0), Letter("C", 9)),
            read("""[{"letter":"A","offset":0},{"letter":"","offset":3},{"letter":"B"},{"letter":"B","offset":-1},{"letter":"C","offset":9},{"letter":"D","offset":9},{"letter":"E","offset":"12"},7]"""),
        )
        // A letter is one letter, however many the helper wrote.
        assertEquals(listOf(Letter("A", 0)), read("""[{"letter":"Abc","offset":0}]"""))
        assertEquals(emptyList(), read(""""ABC""""))
        // A helper built before Dec 24, 2026 sends none.
        val older = assertIs<Incoming.Reply>(Messages.read("""{"id":1,"ok":true,"library":{"list":"artists","total":0,"offset":0,"items":[]}}"""))
        assertEquals(emptyList(), assertNotNull(older.library).page.letters)
    }

    @Test
    fun anEmptyListHasComeWhole() {
        watch.begin()
        watch.answered(asked[0], page(0, 0, 0))
        assertEquals(0, watch.total)
        assertTrue(watch.complete)
        watch.near(0)
        assertEquals(1, asked.size)
    }

    @Test
    fun anAnswerToAListNoLongerWantedIsDropped() {
        watch.begin()
        watch.begin(fresh = true)
        assertTrue(asked[1].fresh)
        assertEquals(ListWatch.Then.DROPPED, watch.answered(asked[0], page(0, 3, 3)))
        assertNull(watch.total)
        assertTrue(watch.asking, "The answer that counts has not come yet.")
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[1], page(0, 2, 2)))
        assertEquals(2, watch.lines.size)

        watch.begin()
        watch.forget()
        assertEquals(ListWatch.Then.DROPPED, watch.answered(asked[2], page(0, 5, 5)))
        assertFalse(watch.failed(asked[2]))
        assertEquals(emptyList(), watch.lines)
        assertNull(watch.total)
        assertFalse(watch.asking)
    }

    @Test
    fun aLibraryReadAgainBetweenTwoPagesBeginsTheListAgain() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 250, revision = "r1"))
        watch.near(99)
        // Music was asked again meanwhile, and a track had been added: this is a page of another list.
        assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked[1], page(100, 100, 251, revision = "r2")))
        assertEquals(100, watch.lines.size, "What is on show stays until the new top has come.")
        assertTrue(watch.asking)
        assertEquals(0, asked[2].offset)
        assertFalse(asked[2].fresh)

        watch.answered(asked[2], page(0, 100, 251, revision = "r2"))
        assertEquals(251, watch.total)
        watch.near(99)
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[3], page(100, 100, 251, revision = "r2")))
        assertEquals(200, watch.lines.size)
    }

    @Test
    fun aPlaylistThatChangedBetweenTwoPagesBeginsAgainToo() {
        // A playlist has no revision. How many tracks it counts is what its pages share.
        watch.begin()
        watch.answered(asked[0], page(0, 100, 129, revision = null))
        watch.near(99)
        assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked[1], page(100, 28, 128, revision = null)))
        watch.answered(asked[2], page(0, 100, 128, revision = null))
        watch.near(99)
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[3], page(100, 28, 128, revision = null)))
        assertTrue(watch.complete)
    }

    @Test
    fun pagesThatNeverFitAreNotAskedForOverAndOver() {
        watch.begin()
        // A helper whose every later page tells of another list.
        var revision = 1
        repeat(ListWatch.MOST_MISFITS) {
            watch.answered(asked.last(), page(0, 100, 300, revision = "r$revision"))
            watch.near(99)
            revision += 1
            assertEquals(ListWatch.Then.BEGUN_AGAIN, watch.answered(asked.last(), page(100, 100, 300, revision = "r$revision")))
        }
        watch.answered(asked.last(), page(0, 100, 300, revision = "r$revision"))
        watch.near(99)
        val before = asked.size
        assertEquals(ListWatch.Then.UNFIT, watch.answered(asked.last(), page(100, 100, 300, revision = "another")))
        assertEquals(before, asked.size, "It is not begun a third time.")
        assertEquals(100, watch.lines.size)
        watch.near(99)
        assertEquals(before, asked.size, "And no more is asked for unasked.")
        // The listener may still ask, and has the list from its top: no page fits the lines on show any more.
        watch.again()
        assertEquals(before + 1, asked.size)
        assertEquals(0, asked.last().offset)
        watch.answered(asked.last(), page(0, 100, 300, revision = "the last"))
        watch.near(99)
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked.last(), page(100, 100, 300, revision = "the last")))
        assertEquals(200, watch.lines.size)
    }

    @Test
    fun aPageThatDidNotComeIsAskedForAgainOnlyWhenAsked() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 250))
        watch.near(99)
        assertTrue(watch.failed(asked[1]))
        assertFalse(watch.asking)
        assertEquals(100, watch.lines.size)
        // The list is still under the listener's finger, and the helper is not asked at every move of it.
        watch.near(99)
        watch.near(99)
        assertEquals(2, asked.size)

        watch.again()
        assertEquals(3, asked.size)
        assertEquals(100, asked[2].offset)
        watch.answered(asked[2], page(100, 100, 250))
        // Once a page has come, the next is asked for as before.
        watch.near(199)
        assertEquals(200, asked[3].offset)
    }

    @Test
    fun aTopThatDidNotComeLeavesWhatWasOnShowAndIsAskedForAgain() {
        watch.begin()
        assertTrue(watch.failed(asked[0]))
        assertNull(watch.total)
        watch.near(0)
        assertEquals(1, asked.size)
        watch.again()
        assertEquals(0, asked[1].offset)
        watch.answered(asked[1], page(0, 3, 3))
        assertTrue(watch.complete)

        // Asked for afresh, and refused: the three lines stay, and asking again asks for the top, fresh as before.
        watch.begin(fresh = true)
        assertTrue(watch.failed(asked[2]))
        assertEquals(3, watch.lines.size)
        watch.again()
        assertEquals(4, asked.size)
        assertEquals(0, asked[3].offset)
        assertTrue(asked[3].fresh)
        // While it is on its way, asking again sends nothing more.
        watch.again()
        assertEquals(4, asked.size)
    }

    @Test
    fun linesThisBuildCannotReadAreCountedForThePlaceOfTheNextPage() {
        watch.begin()
        // The helper sent 100 lines, two of a kind of a later version.
        watch.answered(asked[0], ListPage((0 until 98).map(::song), count = 100, total = 150, offset = 0, revision = "r1"))
        assertEquals(98, watch.lines.size)
        watch.near(97)
        assertEquals(100, asked[1].offset)
        watch.answered(asked[1], page(100, 50, 150))
        assertEquals(148, watch.lines.size)
        assertTrue(watch.complete)
    }

    @Test
    fun aHelperThatCountsMoreLinesThanItSendsIsNotAskedOverAndOver() {
        watch.begin()
        watch.answered(asked[0], page(0, 100, 300))
        watch.near(99)
        assertEquals(ListWatch.Then.SHOWN, watch.answered(asked[1], page(100, 0, 300)))
        assertFalse(watch.complete)
        watch.near(99)
        assertEquals(2, asked.size)
    }

    // MARK: How the two answers are read

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    @Test
    fun aPageOfTheLibraryIsReadWithWhatItCounts() {
        val library = assertNotNull(
            reply(
                """
                {"id": 4, "ok": true, "library": {"list": "composers", "total": 40, "offset": 20, "revision": "abc", "items": [
                  {"kind": "composer", "title": "Paul Desmond", "artist": "", "trackCount": 1, "albumCount": 1, "item": {"source": "librarySet", "composer": "Paul Desmond"}},
                  {"kind": "decade", "title": "A kind of a later version", "artist": "", "item": {"source": "librarySet"}},
                  "not a line"
                ]}}
                """,
            ).library,
        )
        assertEquals(LibraryList.Composers, library.list)
        assertEquals(listOf("Paul Desmond"), library.page.lines.map { it.title })
        assertEquals(EntryKind.Composer, library.page.lines[0].kind)
        assertEquals(3, library.page.count)
        assertEquals(40, library.page.total)
        assertEquals(20, library.page.offset)
        assertEquals("abc", library.page.revision)
    }

    @Test
    fun anAnswerWithNoListInItIsNotAPage() {
        assertNull(reply("""{"id": 4, "ok": true}""").library)
        assertNull(reply("""{"id": 4, "ok": true, "library": {"list": "songs", "total": 3}}""").library)
        assertNull(reply("""{"id": 4, "ok": true, "playlist": {"title": "Evening"}}""").playlist)
        // A list of a later version is still a page, of a list this build has no name for.
        val later = assertNotNull(reply("""{"id": 4, "ok": true, "library": {"list": "decades", "items": []}}""").library)
        assertNull(later.list)
        // A helper that does not count has sent all it has.
        val uncounted = assertNotNull(
            reply("""{"id": 4, "ok": true, "playlist": {"title": "Evening", "tracks": [{"kind": "song", "title": "T", "artist": "A", "item": {"source": "playlistTrack"}}]}}""").playlist,
        )
        assertEquals(1, uncounted.page.total)
        assertEquals(0, uncounted.page.offset)
        assertNull(uncounted.item)
        assertNull(uncounted.page.revision)
    }

    @Test
    fun theTwoRequestsSayWhichLinesAndSayFreshOnlyWhenItIsWanted() {
        fun fields(text: String) = Json.parseToJsonElement(text) as JsonObject
        val part = ItemReference(buildJsonObject {
            put("source", "librarySet")
            put("genre", "Jazz")
        })
        val library = fields(Request.Library(LibraryList.Albums, within = part, offset = 200).text(5))
        assertEquals(fields("""{"id": 5, "type": "library", "list": "albums", "within": {"source": "librarySet", "genre": "Jazz"}, "offset": 200, "limit": 100}"""), library)
        assertEquals(setOf("id", "type", "list", "offset", "limit"), fields(Request.Library(LibraryList.Songs).text(6)).keys)
        assertEquals(setOf("id", "type", "list", "offset", "limit", "fresh"), fields(Request.Library(LibraryList.Songs, fresh = true).text(7)).keys)
        assertEquals(setOf("id", "type", "playlist", "offset", "limit"), fields(Request.Playlist(part, offset = 100).text(8)).keys)
        assertEquals(LibraryList.entries.map { it.wire }, listOf("artists", "albums", "songs", "genres", "composers"))
    }

    @Test
    fun aHelperThatDoesNotKnowARequestIsToldFromOneThatRefusesIt() {
        val older = RemoteError(Errors.BAD_REQUEST, "The helper does not know the request \"library\".")
        assertTrue(older.unknownRequest)
        assertEquals(Says.OLDER_HELPER, Says.unlisted(older))
        val refused = RemoteError(Errors.BAD_REQUEST, "Music has no playlist for that reference.")
        assertFalse(refused.unknownRequest)
        assertEquals("Music has no playlist for that reference.", Says.unlisted(refused))
        // The same words under another code are not that.
        assertFalse(RemoteError(Errors.MUSIC_TIMEOUT, "The helper does not know the request \"library\".").unknownRequest)
    }

    @Test
    fun whatAListWithNothingInItSays() {
        assertEquals("The library on the Mac has no tracks.", Says.nothingListed(LibraryList.Artists, narrowed = false))
        assertEquals("The library on the Mac has no tracks.", Says.nothingListed(LibraryList.Songs, narrowed = false))
        assertEquals("No track in the library has a genre.", Says.nothingListed(LibraryList.Genres, narrowed = false))
        assertEquals("No track in the library has a composer.", Says.nothingListed(LibraryList.Composers, narrowed = false))
        assertEquals("The library no longer has anything here.", Says.nothingListed(LibraryList.Albums, narrowed = true))
    }

    @Test
    fun whatALineOfTheLibraryIsCalledAndWhatIsWrittenByIt() {
        val item = ItemReference(JsonObject(emptyMap()))
        val artist = Entry(EntryKind.Artist, "Miles Davis", "", trackCount = 11, albumCount = 2, item = item)
        assertEquals("Miles Davis", Says.named(artist))
        assertEquals("2 albums", Says.under(artist))
        assertEquals("11 tracks", Says.beside(artist))
        assertEquals("", Says.under(artist.copy(albumCount = null)))
        assertTrue(artist.opens)
        assertTrue(artist.playable, "It is a line to be tapped: the tap opens it.")

        // The helper gives no name to the artist and the album of the tracks Music has none for.
        assertEquals("No artist", Says.named(artist.copy(title = "")))
        assertEquals("No album", Says.named(Entry(EntryKind.Album, "", "", item = item)))
        assertEquals("No title", Says.named(Entry(EntryKind.Song, " ", "A", item = item)))

        val album = Entry(EntryKind.Album, "Kind of Blue", "Miles Davis", trackCount = 5, year = 1959, item = item)
        assertEquals("Miles Davis — 1959", Says.under(album))
        assertEquals("1959", Says.under(album.copy(artist = "")))
        assertEquals("Miles Davis", Says.under(album.copy(year = null)))
        assertEquals("5 tracks", Says.beside(album))

        val genre = Entry(EntryKind.Genre, "Jazz", "", trackCount = 1, albumCount = 1, item = item)
        assertEquals("1 album", Says.under(genre))
        assertEquals("1 track", Says.beside(genre))
        assertEquals("3 albums", Says.under(Entry(EntryKind.Composer, "Paul Desmond", "", albumCount = 3, item = item)))
    }
}
