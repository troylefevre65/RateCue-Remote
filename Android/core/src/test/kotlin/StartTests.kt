// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNotNull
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
                "title: Stations",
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

    private companion object {
        /** A Home whose first section is one of the helper's own, with a station it plays. */
        const val HOME = """{"id":4,"ok":true,"home":{"sections":[
            {"title":"Stations","items":[
              {"kind":"station","title":"Brubeck and Others","item":{"source":"somethingLater","id":"ra.1"}}]},
            {"title":"More Like Kind of Blue","reason":"Because you played Kind of Blue","items":[
              {"kind":"album","title":"Blue Train","artist":"John Coltrane","item":{"source":"catalog","albumId":724349101}}]},
            {"title":"","reason":"Made for you","items":[
              {"kind":"playlist","title":"Late Night Standards","artist":"The Stand-in's Editors"}]}]}}"""
    }
}
