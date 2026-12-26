// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The start page: what the Apple Music place shows while nothing is searched for. The names are
 * made up, and the references are these tests' own.
 */
class StartTests {
    private val item = ItemReference(JsonObject(emptyMap()))
    private val evening = Entry(EntryKind.Playlist, "Evening", "", trackCount = 12, item = item)
    private val sunday = Entry(EntryKind.Playlist, "Sunday Morning", "", trackCount = 0, item = item)
    private val words = "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac."

    private fun home(text: String) = assertNotNull(assertIs<Incoming.Reply>(Messages.read(text)).home)

    /** The rows in words, one to a row. */
    private fun said(rows: List<StartRow>) = rows.map { row ->
        when (row) {
            is StartRow.Note -> "note: ${row.words}"
            is StartRow.Title -> "title: ${row.title}" + row.reason?.let { " ($it)" }.orEmpty()
            is StartRow.Line -> "line: ${row.line.title}"
            is StartRow.Own -> "own: ${row.playlist.title}"
            is StartRow.Last -> "last: ${row.words}" + if (row.asks) " (asks)" else ""
        }
    }

    /** The example of `Protocol/fixtures` with the stations kept at the Mac, and why there is no more. */
    @Test
    fun theProtocolsExampleOfKeptStationsAloneHasItsNoteAtItsEnd() {
        val alone = home(Fixtures.read("replies.json").getValue("homeWithKeptStationsAlone").toString())
        val page = StartPage.rows(alone, emptyList(), "Playlists", alone.note, asks = true)
        assertEquals(4, page.size)
        assertEquals(StartRow.Title("Your stations"), page.first())
        assertEquals(StartRow.Last(assertNotNull(alone.note), asks = true), page.last())
    }

    @Test
    fun withNoHomeThePageHasThePlaylistsAndSaysWhyThereIsNoHomeAtItsEnd() {
        val rows = StartPage.rows(null, listOf(evening, sunday), "Playlists", words, asks = true)
        assertEquals(
            listOf(StartRow.Title("Playlists"), StartRow.Own(evening), StartRow.Own(sunday), StartRow.Last(words, asks = true)),
            rows,
        )
        // What says why is the last row whatever is over it, and says nothing of searching.
        assertTrue(rows.dropLast(1).none { it is StartRow.Last })
    }

    @Test
    fun homesSectionsComeFirstInTheHelpersOrderAndThePlaylistsAfterThem() {
        val rows = StartPage.rows(home(HOME), listOf(evening), "Playlists", null, asks = false)
        assertEquals(
            listOf(
                "note: ${Says.HOME_NOT_ALL}",
                // A section of the helper's own is one of Home's, and is shown like any other.
                "title: Your stations",
                "line: Brubeck and Others",
                "title: More Like Kind of Blue (Because you played Kind of Blue)",
                "line: Blue Train",
                // With no title, what Apple Music says of the section stands where the title would.
                "title: Made for you",
                "line: Late Night Standards",
                "title: Playlists",
                "own: Evening",
            ),
            said(rows),
        )
        // The station has a reference, and is played at a tap with it as it came.
        val station = assertIs<StartRow.Line>(rows[2]).line
        assertTrue(station.offered && !station.opens)
    }

    @Test
    fun aHomeWhoseEveryLineIsOfferedHasNoWordsAtItsHead() {
        val listing = HomeListing(listOf(HomeSection("Picked for You", null, listOf(HomeLine(HomeKind.Album, "Blue Train", "John Coltrane", item = item)))))
        assertEquals(listOf("title: Picked for You", "line: Blue Train"), said(StartPage.rows(listing, emptyList(), "Playlists", null, asks = false)))
    }

    @Test
    fun aSectionWithNoWordsHasItsLinesAndNothingOverThem() {
        val listing = HomeListing(listOf(HomeSection("", null, listOf(HomeLine(HomeKind.Album, "Blue Train", "John Coltrane", item = item)))))
        assertEquals(listOf("line: Blue Train"), said(StartPage.rows(listing, emptyList(), "Playlists", null, asks = false)))
    }

    @Test
    fun withNoPlaylistsThereIsNoTitleForThem() {
        assertEquals(emptyList(), StartPage.rows(null, emptyList(), "Playlists", null, asks = false))
        assertEquals(emptyList(), StartPage.rows(null, emptyList(), "Playlists", "  ", asks = true))
        // A Home that is off and a library with no playlists: the words are all there is, and they are not to be tapped where nothing can be asked.
        assertEquals(listOf(StartRow.Last(words, asks = false)), StartPage.rows(null, emptyList(), "Playlists", " $words ", asks = false))
    }

    @Test
    fun theStartPageAsksForThePlaylistsWhenItHasNoneOrTheyAreTenMinutesOld() {
        val long = 60_000L
        // None to show, a connection that has stood a while, and nothing under way: asked now.
        assertEquals(0L, StartAsking.wait(have = false, age = null, sinceHello = long, sinceCommand = null, busy = false))
        // Those it has are shown, and nothing is asked until they are ten minutes old.
        assertNull(StartAsking.wait(have = true, age = 0, sinceHello = long, sinceCommand = null, busy = false))
        assertNull(StartAsking.wait(have = true, age = StartAsking.KEPT_FOR - 1, sinceHello = long, sinceCommand = null, busy = false))
        assertEquals(0L, StartAsking.wait(have = true, age = StartAsking.KEPT_FOR, sinceHello = long, sinceCommand = null, busy = false))
        // When they came is not known, or the phone's clock was set back: taken as old.
        assertEquals(0L, StartAsking.wait(have = true, age = null, sinceHello = long, sinceCommand = null, busy = false))
        assertEquals(0L, StartAsking.wait(have = true, age = -5, sinceHello = long, sinceCommand = null, busy = false))
        // With no connection there is nobody to ask, and nothing to wait for.
        assertNull(StartAsking.wait(have = false, age = null, sinceHello = null, sinceCommand = null, busy = false))
    }

    @Test
    fun itDoesNotAskAtTheHelloNorJustAfterACommandNorWhileAChoiceIsUnderWay() {
        val long = 60_000L
        // The first tap after the app is opened is not to wait behind a question to Music.
        assertEquals(StartAsking.AFTER_HELLO, StartAsking.wait(have = false, age = null, sinceHello = 0, sinceCommand = null, busy = false))
        assertEquals(1_000L, StartAsking.wait(have = false, age = null, sinceHello = StartAsking.AFTER_HELLO - 1_000, sinceCommand = null, busy = false))
        assertEquals(0L, StartAsking.wait(have = false, age = null, sinceHello = StartAsking.AFTER_HELLO, sinceCommand = null, busy = false))
        // Nor is what follows a command.
        assertEquals(StartAsking.AFTER_COMMAND - 200, StartAsking.wait(have = false, age = null, sinceHello = long, sinceCommand = 200, busy = false))
        assertEquals(0L, StartAsking.wait(have = false, age = null, sinceHello = long, sinceCommand = StartAsking.AFTER_COMMAND, busy = false))
        // The longer of the two waits is the one that counts.
        assertEquals(4_000L, StartAsking.wait(have = false, age = null, sinceHello = 1_000, sinceCommand = 3_000, busy = false))
        assertEquals(4_500L, StartAsking.wait(have = false, age = null, sinceHello = 3_000, sinceCommand = 500, busy = false))
        // While a choice is under way the page looks again in a moment, and asks nothing.
        assertEquals(StartAsking.LOOK_AGAIN, StartAsking.wait(have = false, age = null, sinceHello = long, sinceCommand = long, busy = true))
        assertEquals(StartAsking.LOOK_AGAIN, StartAsking.wait(have = true, age = StartAsking.KEPT_FOR, sinceHello = 0, sinceCommand = 0, busy = true))
        // Playlists that are fresh are asked for at no time.
        assertNull(StartAsking.wait(have = true, age = 1, sinceHello = 0, sinceCommand = 0, busy = true))
    }

    @Test
    fun thePlaylistsAreKeptAsTheHelperSentThemAndReadBackTheSame() {
        val helper = "0123456789abcdef"
        val text = """{"id":3,"ok":true,"playlists":[
            {"kind":"playlist","title":"Evening","trackCount":12,"takesTracks":true,"item":{"source":"playlist","playlistId":"00000000000000A1"}},
            {"kind":"playlist","title":"A \"quoted\" name\non two lines","trackCount":0,"item":{"source":"playlist","playlistId":"00000000000000A2"}}]}"""
        val reply = assertIs<Incoming.Reply>(Messages.read(text))
        val kept = assertNotNull(KeptPlaylists.of(helper, 1_798_000_000_000, reply))
        assertEquals(reply.playlists, kept.lines)

        val written = kept.written()
        // The helper, the time, and the lines on one line of their own, whatever a name has in it.
        assertEquals(3, written.lines().size)
        val read = assertNotNull(KeptPlaylists.read(written, helper))
        assertEquals(1_798_000_000_000, read.cameAt)
        assertEquals(reply.playlists, read.lines)
        assertEquals(listOf(true, false), read.lines.map { it.takesTracks })
        assertEquals(listOf(true, false), read.lines.map { it.playable })
        assertEquals(written, read.written())

        // Another helper's are not this one's.
        assertNull(KeptPlaylists.read(written, "fedcba9876543210"))
        // Nor is a file that is not one of these.
        assertNull(KeptPlaylists.read("", helper))
        assertNull(KeptPlaylists.read("$helper\n12", helper))
        assertNull(KeptPlaylists.read("$helper\nlately\n[]", helper))
        assertNull(KeptPlaylists.read("$helper\n12\n[{\"kind\":", helper))
        assertNull(KeptPlaylists.read("$helper\n12\n{\"playlists\":[]}", helper))
        // A list with nothing in it is a list.
        assertEquals(emptyList(), assertNotNull(KeptPlaylists.read("$helper\n12\n[]", helper)).lines)
        // A reply with no list has nothing to keep.
        assertNull(KeptPlaylists.of(helper, 12, assertIs<Incoming.Reply>(Messages.read("""{"id":3,"ok":true}"""))))
    }

    private companion object {
        /** A Home whose first section is one of the helper's own, with a station it plays. */
        const val HOME = """{"id":4,"ok":true,"home":{"sections":[
            {"title":"Your stations","kept":true,"items":[
              {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]},
            {"title":"More Like Kind of Blue","reason":"Because you played Kind of Blue","items":[
              {"kind":"album","title":"Blue Train","artist":"John Coltrane","item":{"source":"catalog","albumId":724349101}}]},
            {"title":"","reason":"Made for you","items":[
              {"kind":"playlist","title":"Late Night Standards","artist":"The Stand-in's Editors"}]}]}}"""
    }
}
