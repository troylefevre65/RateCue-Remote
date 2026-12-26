// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import org.ratecue.remote.core.CoverWatch.Came
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class CoverTests {
    private val timer = FakeTimer()
    private val asked = ArrayList<CoverWatch.Asking>()
    private val watch = CoverWatch(timer) { asked.add(it) }

    private fun cover(number: Int) = CoverWatch.Of("cover-$number", CoverWatch.LINE)

    /** The names asked for, in order. */
    private fun names() = asked.map { it.of.name }

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    @Test
    fun aLineOfTheCatalogNamesItsCoverAndAnAlbumsTracksHaveTheAlbums() {
        val results = assertNotNull(
            reply(
                """
                {"id": 4, "ok": true, "results": [
                  {"kind": "album", "title": "Time Out", "artist": "The Dave Brubeck Quartet", "trackCount": 7,
                   "artwork": "cover-193085545", "item": {"source": "catalog", "albumId": 193085545}},
                  {"kind": "artist", "title": "The Dave Brubeck Quartet", "artist": "", "item": {"source": "catalogArtist", "artistId": 1}},
                  {"kind": "song", "title": "No cover given", "artist": "A", "artwork": "", "item": {"source": "catalog", "albumId": 2, "trackId": 3}},
                  {"kind": "song", "title": "A cover that is no name", "artist": "A", "artwork": 7, "item": {"source": "catalog", "albumId": 2, "trackId": 4}}
                ]}
                """,
            ).results,
        )
        assertEquals(listOf("cover-193085545", null, null, null), results.map { it.artwork })

        val album = assertNotNull(
            reply(
                """
                {"id": 5, "ok": true, "album": {"title": "Time Out", "artist": "The Dave Brubeck Quartet", "artwork": "cover-193085545",
                  "item": {"source": "catalog", "albumId": 193085545},
                  "tracks": [{"kind": "song", "title": "Take Five", "artist": "The Dave Brubeck Quartet", "artwork": "cover-193085545",
                              "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}]}}
                """,
            ).album,
        )
        assertEquals("cover-193085545", album.artwork)
        assertEquals(listOf("cover-193085545"), album.tracks.map { it.artwork })

        // A helper built before the covers names none, and the album is read as it was.
        val older = Json.parseToJsonElement("""{"title": "Time Out", "artist": "A", "item": {"source": "catalog", "albumId": 1}, "tracks": []}""") as JsonObject
        assertNull(assertNotNull(AlbumListing.read(older)).artwork)
    }

    @Test
    fun aFewAreAskedForAtATimeAndTheLineThatCameLastIsAskedAboutFirst() {
        for (number in 1..6) assertTrue(watch.want(cover(number)))
        // The first three went as they were wanted. No more than three wait for an answer at once.
        assertEquals(listOf("cover-1", "cover-2", "cover-3"), names())

        watch.answered(asked[0], Came.PICTURE)
        // Of the three that wait, the one wanted last goes first: that is where the listener is.
        assertEquals("cover-6", names().last())
        watch.answered(asked[1], Came.PICTURE)
        watch.answered(asked[2], Came.PICTURE)
        assertEquals(listOf("cover-1", "cover-2", "cover-3", "cover-6", "cover-5", "cover-4"), names())
    }

    @Test
    fun noMoreThanEightAreAskedForInASecondHoweverFastTheAnswersCome() {
        for (number in 1..20) watch.want(cover(number))
        // The helper answers each at once, as it does for a cover it holds.
        var answered = 0
        fun answerAll() {
            while (answered < asked.size) {
                watch.answered(asked[answered], Came.PICTURE)
                answered += 1
            }
        }
        answerAll()
        assertEquals(CoverWatch.IN_A_SECOND, asked.size)

        timer.pass(999)
        answerAll()
        assertEquals(CoverWatch.IN_A_SECOND, asked.size)

        timer.pass(1)
        answerAll()
        assertEquals(2 * CoverWatch.IN_A_SECOND, asked.size)

        // In any two seconds it is far under the forty requests at which the helper closes a connection.
        timer.pass(1_000)
        answerAll()
        assertEquals(20, asked.size)
        assertEquals(20, names().distinct().size)
    }

    @Test
    fun aLineThatWentByBeforeItWasAskedAboutIsNotAskedAbout() {
        for (number in 1..5) watch.want(cover(number))
        watch.leave(cover(4))
        assertFalse(watch.asks(cover(4)))
        // One that is being asked for is not taken back: its answer is kept for the next time.
        watch.leave(cover(1))
        assertTrue(watch.asks(cover(1)))
        for (index in 0..2) watch.answered(asked[index], Came.PICTURE)
        assertEquals(listOf("cover-1", "cover-2", "cover-3", "cover-5"), names())
    }

    @Test
    fun whatIsWantedLongestAgoIsLetGoWhenTooManyWait() {
        val many = CoverWatch.AT_ONCE + CoverWatch.HELD + 4
        for (number in 1..many) watch.want(cover(number))
        // Three are being asked for, and as many as may wait do, the last wanted. The four between are let go.
        for (number in 4..7) assertFalse(watch.asks(cover(number)), "cover-$number")
        assertTrue(watch.asks(cover(8)))
        assertTrue(watch.asks(cover(many)))
    }

    @Test
    fun aNameTheHelperHasNoPictureForIsNotAskedForAgainOnThatConnection() {
        assertTrue(watch.want(cover(1)))
        watch.answered(asked[0], Came.NONE)
        assertFalse(watch.want(cover(1)))
        assertEquals(1, asked.size)
        // In another size it is another asking.
        assertTrue(watch.want(CoverWatch.Of("cover-1", 600)))

        // A new connection may have it: a helper that could not reach the host may reach it now.
        watch.anew()
        assertTrue(watch.want(cover(1)))
        assertEquals(listOf("cover-1", "cover-1", "cover-1"), names())
    }

    @Test
    fun aPictureIsAskedForInTheSizeItIsDrawnUpToTheNextHundred() {
        assertEquals(800, Wire.artworkSize(764))
        assertEquals(800, Wire.artworkSize(800))
        assertEquals(900, Wire.artworkSize(801))
        // A small one is asked for as a list's line asks for its own, and none is larger than the helper gives.
        assertEquals(CoverWatch.LINE, Wire.artworkSize(0))
        assertEquals(CoverWatch.LINE, Wire.artworkSize(90))
        assertEquals(1200, Wire.artworkSize(1600))
        for (drawn in 0..3000) {
            val asked = Wire.artworkSize(drawn)
            assertTrue(asked in CoverWatch.LINE..Wire.LARGEST_ARTWORK && asked % 100 == 0, "$drawn")
            assertTrue(asked >= minOf(drawn, Wire.LARGEST_ARTWORK), "$drawn")
        }
    }

    @Test
    fun anAskingWithNoAnswerIsMadeAgainWhenTheCoverIsWantedAgain() {
        watch.want(cover(1))
        watch.answered(asked[0], Came.LOST)
        assertFalse(watch.asks(cover(1)))
        assertTrue(watch.want(cover(1)))
        assertEquals(2, asked.size)
    }

    @Test
    fun aNewConnectionAsksForWhatWaitsAndPassesOverAnswersMeantForTheOneBefore() {
        for (number in 1..5) watch.want(cover(number))
        assertEquals(3, asked.size)
        val before = asked.toList()

        watch.anew()
        // Nothing is being asked for on the new connection yet, so the two that waited go at once.
        assertEquals(listOf("cover-5", "cover-4"), names().drop(3))

        // An answer that the connection before would have had frees no place, and marks nothing.
        watch.answered(before[0], Came.NONE)
        assertTrue(watch.want(cover(1)))
        assertEquals("cover-1", names().last())
        assertEquals(6, asked.size)
    }

    @Test
    fun wantingACoverTwiceAsksForItOnce() {
        watch.want(cover(1))
        watch.want(cover(1))
        for (number in 2..4) watch.want(cover(number))
        watch.want(cover(4))
        assertEquals(listOf("cover-1", "cover-2", "cover-3"), names())
        for (index in 0..2) watch.answered(asked[index], Came.PICTURE)
        assertEquals(listOf("cover-1", "cover-2", "cover-3", "cover-4"), names())
    }
}
