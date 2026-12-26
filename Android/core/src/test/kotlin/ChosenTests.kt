// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

class ChosenTests {
    private val item = ItemReference(JsonObject(emptyMap()))

    private fun song(title: String, album: String? = "Kind of Blue", artist: String = "Miles Davis", cover: String? = "cover-7") =
        Entry(EntryKind.Song, title, artist, album = album, artwork = cover, item = item)

    @Test
    fun aSongThatWasChosenIsFoundByTheWordsOfTheTrackThatPlays() {
        val chosen = ChosenCovers()
        assertTrue(chosen.chose(listOf(song("So What"))))

        assertEquals("cover-7", chosen.of("So What", "Miles Davis", "Kind of Blue"))
        // Capitals and spaces do not tell one track from another. Other words do.
        assertEquals("cover-7", chosen.of(" so  what ", "MILES DAVIS", "Kind Of Blue\u00a0"))
        assertNull(chosen.of("So What (Live)", "Miles Davis", "Kind of Blue"))
        assertNull(chosen.of("So What", "Miles Davis", "Kind of Blue (Legacy Edition)"))
        assertNull(chosen.of("So What", "Bill Evans", "Kind of Blue"))
        assertNull(chosen.of("So What", "Miles Davis", ""))
        // Nor does an accent that came as a character of its own.
        chosen.chose(listOf(song("Caf\u00e9", cover = "cover-9")))
        assertEquals("cover-9", chosen.of("Cafe\u0301", "Miles Davis", "Kind of Blue"))

        // The same song chosen from another line has that line's cover.
        chosen.chose(listOf(song("So What", cover = "cover-8")))
        assertEquals("cover-8", chosen.of("So What", "Miles Davis", "Kind of Blue"))

        chosen.forget()
        assertNull(chosen.of("So What", "Miles Davis", "Kind of Blue"))
    }

    @Test
    fun aLineWithNoCoverOrNoAlbumAndALineThatIsNoSongAreNotKept() {
        val chosen = ChosenCovers()
        val lines = listOf(
            song("From the library", cover = null),
            song("No cover's name", cover = ""),
            song("A name that is not one", cover = "cover\t7"),
            song("No album", album = null),
            song("An album with no name", album = " "),
            song(" "),
            Entry(EntryKind.Album, "Kind of Blue", "Miles Davis", album = "Kind of Blue", artwork = "cover-7", item = item),
            Entry(EntryKind.Playlist, "A playlist", "", album = "Kind of Blue", artwork = "cover-7", item = item),
        )
        assertFalse(chosen.chose(lines))
        assertEquals("", chosen.written())
        for (line in lines) assertNull(chosen.of(line.title, line.artist, line.album.orEmpty()), line.title)

        // An album played from its top has each of its tracks kept, with the album's cover.
        assertTrue(chosen.chose(lines + song("So What") + song("Blue in Green")))
        assertEquals(listOf("cover-7", "cover-7"), listOf("So What", "Blue in Green").map { chosen.of(it, "Miles Davis", "Kind of Blue") })
    }

    @Test
    fun theSongChosenLongestAgoGivesWayAndOneThatPlayedIsNotThatOne() {
        val chosen = ChosenCovers(most = 3)
        chosen.chose(listOf(song("One"), song("Two"), song("Three")))
        // The first plays, which makes the second the one longest unused.
        assertEquals("cover-7", chosen.of("One", "Miles Davis", "Kind of Blue"))
        chosen.chose(listOf(song("Four")))

        assertNull(chosen.of("Two", "Miles Davis", "Kind of Blue"))
        assertEquals(listOf("cover-7", "cover-7", "cover-7"), listOf("One", "Three", "Four").map { chosen.of(it, "Miles Davis", "Kind of Blue") })
    }

    @Test
    fun whatIsKeptIsWrittenAsTextAndTakenBackFromIt() {
        val chosen = ChosenCovers()
        chosen.chose(listOf(song("So What"), song("Take Five", album = "Time Out", artist = "The Dave Brubeck Quartet", cover = "cover-193085545")))
        val text = chosen.written()
        assertEquals("cover-7\tso what\tmiles davis\tkind of blue\ncover-193085545\ttake five\tthe dave brubeck quartet\ttime out\n", text)

        val back = ChosenCovers()
        // What is not a line of it is passed over: a file is the phone's, and may be cut short or be another's.
        back.read("not a line\n\tno cover\tartist\talbum\ncover-1\t\tartist\talbum\ncover-2\ttitle\tartist\t\n" + text + "cover-3\tcut sh")
        assertEquals(text, back.written())
        assertEquals("cover-7", back.of("So What", "Miles Davis", "Kind of Blue"))
        assertEquals("cover-193085545", back.of("Take Five", "The Dave Brubeck Quartet", "Time Out"))

        // A song with no artist is kept and taken back like any other.
        val bare = ChosenCovers()
        bare.chose(listOf(song("Untitled", artist = "")))
        val again = ChosenCovers().also { it.read(bare.written()) }
        assertEquals("cover-7", again.of("Untitled", "", "Kind of Blue"))

        // And no more is taken back than is kept.
        val few = ChosenCovers(most = 1).also { it.read(text) }
        assertNull(few.of("So What", "Miles Davis", "Kind of Blue"))
        assertEquals("cover-193085545", few.of("Take Five", "The Dave Brubeck Quartet", "Time Out"))
    }
}
