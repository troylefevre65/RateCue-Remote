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

class EntryTests {
    private fun fields(text: String) = Json.parseToJsonElement(text) as JsonObject

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    /** Apple Music has many songs and albums twice: the original, and the one that its explicit words were taken out of. */
    @Test
    fun aLineSaysWhichOfTwoEditionsItIs() {
        fun line(kind: String, edition: String): Entry {
            val text = """{"id": 4, "ok": true, "results": [{"kind": "$kind", "title": "T", "artist": "A"$edition, "item": {"source": "catalog", "albumId": 7, "trackId": 8}}]}"""
            return assertNotNull(reply(text).results).single()
        }
        assertEquals(Edition.Explicit, line("song", """, "edition": "explicit"""").edition)
        assertEquals(Edition.Clean, line("album", """, "edition": "clean"""").edition)
        // Most are neither, an older helper says nothing of it, and a word this build does not know is nothing either.
        for (none in listOf("", """, "edition": "radio"""", """, "edition": null""", """, "edition": true""")) assertNull(line("song", none).edition, none)
        // It changes nothing of what can be done with the line.
        assertTrue(line("song", """, "edition": "clean"""").canPlayNext)

        val album = assertNotNull(reply("""{"id": 5, "ok": true, "album": {"title": "T", "artist": "A", "edition": "clean", "item": {"source": "catalog", "albumId": 7},
            "tracks": [{"kind": "song", "title": "One", "artist": "A", "edition": "clean", "item": {"source": "catalog", "albumId": 7, "trackId": 8}},
                {"kind": "song", "title": "Two", "artist": "A", "item": {"source": "catalog", "albumId": 7, "trackId": 9}}]}}""").album)
        assertEquals(Edition.Clean, album.edition)
        assertEquals(listOf(Edition.Clean, null), album.tracks.map { it.edition })
    }

    /** A search says whether the explicit songs were looked for, which Apple's public search leaves out. */
    @Test
    fun aSearchSaysWhetherItLookedForTheOriginals() {
        assertTrue(reply("""{"id": 4, "ok": true, "results": [], "originals": true}""").originals)
        for (none in listOf("", """, "originals": false""", """, "originals": null""", """, "originals": "yes"""")) {
            assertFalse(reply("""{"id": 4, "ok": true, "results": []$none}""").originals, none)
        }
    }

    @Test
    fun whatCannotBeReadIsLeftOutOfAListAndTheRestIsKept() {
        val results = reply(
            """
            {"id": 4, "ok": true, "results": [
              {"kind": "song", "title": "One", "artist": "A", "item": {"source": "library", "libraryId": "1"}},
              {"kind": "station", "title": "A kind of a later version", "artist": "", "item": {"source": "station"}},
              {"kind": "song", "title": "No reference", "artist": "A"},
              "not a result",
              {"kind": "album", "title": "Two", "artist": "B", "trackCount": 9, "soon": true, "item": {"source": "catalog", "albumId": 2}}
            ]}
            """,
        ).results
        assertEquals(listOf("One", "Two"), assertNotNull(results).map { it.title })
        assertEquals(EntryKind.Album, results[1].kind)
    }

    @Test
    fun onlyASongThatCanBePlayedCanBeAskedToPlayNext() {
        fun line(text: String) = assertNotNull(Entry.read(fields(text)))

        assertTrue(line("""{"kind": "song", "title": "T", "artist": "A", "item": {"source": "catalog", "albumId": 2, "trackId": 3}}""").canPlayNext)
        assertTrue(line("""{"kind": "song", "title": "T", "artist": "A", "item": {"source": "playlistTrack", "playlistId": "1", "libraryId": "2", "index": 1}}""").canPlayNext)
        assertFalse(line("""{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}""").canPlayNext)
        // One track is put after the one that plays, and not an album, a playlist or a part of the library.
        assertFalse(line("""{"kind": "album", "title": "A", "artist": "B", "item": {"source": "catalog", "albumId": 2}}""").canPlayNext)
        assertFalse(line("""{"kind": "playlist", "title": "P", "artist": "", "trackCount": 3, "item": {"source": "playlist", "playlistId": "1"}}""").canPlayNext)
        assertFalse(line("""{"kind": "artist", "title": "A", "artist": "", "item": {"source": "librarySet"}}""").canPlayNext)
    }

    @Test
    fun aSearchThatFoundNothingIsAnEmptyListAndNotTheLackOfOne() {
        assertEquals(emptyList(), reply("""{"id": 4, "ok": true, "results": []}""").results)
        assertNull(reply("""{"id": 4, "ok": true}""").results)
        assertNull(reply("""{"id": 4, "ok": true, "results": "many"}""").results)
    }

    @Test
    fun aTrackMusicGoesPastIsMarkedAndOneWithNoFileIsNotToBeTapped() {
        fun line(more: String) = assertNotNull(
            Entry.read(fields("""{"kind": "song", "title": "T", "artist": "A", "album": "B"$more, "item": {"source": "library", "libraryId": "2"}}""")),
        )

        val usual = line("")
        assertNull(usual.passedOver)
        assertTrue(usual.playable && usual.canPlayNext)
        assertNull(Says.unplayable(usual))
        assertNull(Says.goesPast(usual))

        // Not ticked: Music goes past it in a list, and a tap sends it like any other.
        val unticked = line(""", "passedOver": "unticked"""")
        assertEquals(PassedOver.Unticked, unticked.passedOver)
        assertTrue(unticked.playable && unticked.canPlayNext)
        assertNull(Says.unplayable(unticked))
        assertEquals("Not ticked: a list goes past it.", Says.goesPast(unticked))

        // No file: the helper sends Music nothing for it, to play or to play next, so the line is not to be tapped.
        val noFile = line(""", "passedOver": "noFile"""")
        assertEquals(PassedOver.NoFile, noFile.passedOver)
        assertFalse(noFile.playable)
        assertFalse(noFile.canPlayNext)
        assertEquals("Music has no file for it.", Says.unplayable(noFile))
        assertNull(Says.goesPast(noFile))

        // A word this build does not know is passed over, and so is what is no word. The track is then like any other.
        for (later in listOf(""", "passedOver": "somethingLater"""", """, "passedOver": """"", """, "passedOver": 3""", """, "passedOver": true""", """, "passedOver": null""")) {
            val read = line(later)
            assertNull(read.passedOver, later)
            assertTrue(read.playable && read.canPlayNext, later)
            assertEquals(usual, read, later)
        }
    }

    @Test
    fun whatIsNotStreamedIsMarkedAndTheRestIsTakenToBe() {
        val not = assertNotNull(Entry.read(fields("""{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}""")))
        assertFalse(not.streamable)
        val usual = assertNotNull(Entry.read(fields("""{"kind": "song", "title": "T", "artist": "A", "item": {"source": "catalog"}}""")))
        assertTrue(usual.streamable)
    }

    @Test
    fun aPlaylistTheHelperCountedNoTracksInIsListedAndIsNotToBePlayed() {
        fun playlist(count: String) =
            assertNotNull(Entry.read(fields("""{"kind": "playlist", "title": "P", "artist": ""$count, "item": {"source": "playlist", "playlistId": "1"}}""")))

        val empty = playlist(""", "trackCount": 0""")
        assertEquals(0, empty.trackCount)
        assertFalse(empty.playable)
        assertEquals(Says.EMPTY_PLAYLIST, Says.unplayable(empty))
        assertEquals("0 tracks", Says.beside(empty))

        assertTrue(playlist(""", "trackCount": 3""").playable)
        val uncounted = playlist("")
        assertTrue(uncounted.playable, "A playlist with no count given is not known to be empty.")
        assertNull(Says.unplayable(uncounted))

        // The count is a playlist's reason only. An album is opened by a tap, and a song has no count.
        val album = assertNotNull(Entry.read(fields("""{"kind": "album", "title": "A", "artist": "B", "trackCount": 0, "item": {"source": "catalog", "albumId": 2}}""")))
        assertTrue(album.playable)
        val unstreamed = assertNotNull(Entry.read(fields("""{"kind": "song", "title": "T", "artist": "A", "streamable": false, "item": {"source": "catalog"}}""")))
        assertFalse(unstreamed.playable)
        assertEquals(Says.NOT_STREAMED, Says.unplayable(unstreamed))
    }

    @Test
    fun numbersThatMakeNoSenseAreReadAsAbsent() {
        val entry = assertNotNull(
            Entry.read(
                fields(
                    """{"kind": "song", "title": "T", "artist": "A", "album": "", "trackNumber": 0, "discNumber": -1,
                       "duration": 0, "trackCount": "seven", "item": {"source": "catalog"}}""",
                ),
            ),
        )
        assertNull(entry.album)
        assertNull(entry.trackNumber)
        assertNull(entry.discNumber)
        assertNull(entry.duration)
        assertNull(entry.trackCount)
    }

    @Test
    fun aPageCountsWhatCameBeforeItAndHasSixtyFourLettersAtTheMost() {
        val letters = (0 until 70).joinToString(",") { """{"letter":"A","offset":$it}""" }
        val page = assertNotNull(
            reply(
                """
                {"id": 7, "ok": true, "library": {"list": "albums", "offset": 200, "letters": [$letters], "items": [
                  {"kind": "album", "title": "One", "year": 0, "albumCount": 0, "item": {}},
                  {"kind": "album", "title": "Two", "year": 1, "albumCount": -1, "item": {}}
                ]}}
                """,
            ).library,
        ).page
        assertEquals(202, page.total, "A helper that does not say how many there are has sent all it has.")
        assertEquals((0 until 64).toList(), page.letters.map { it.offset })
        assertEquals(listOf(null, 1), page.lines.map { it.year })
        assertEquals(listOf(0, null), page.lines.map { it.albumCount })
    }

    @Test
    fun theReferenceIsHandedBackAsItCame() {
        val item = """{"source":"catalog","albumId":193085545,"trackId":193085790,"ofALaterVersion":[1,2]}"""
        val entry = assertNotNull(Entry.read(fields("""{"kind": "song", "title": "T", "artist": "A", "item": $item}""")))
        val sent = fields(Request.Play(entry.item).text(9))
        assertEquals(fields(item), sent["item"])
        assertEquals("play", (sent["type"] as kotlinx.serialization.json.JsonPrimitive).content)
    }

    @Test
    fun anAlbumIsReadWithItsTracksInOrder() {
        val album = assertNotNull(
            reply(
                """
                {"id": 7, "ok": true, "album": {"title": "Two Discs", "artist": "A", "item": {"source": "catalog", "albumId": 5}, "tracks": [
                  {"kind": "song", "title": "First", "artist": "A", "trackNumber": 1, "discNumber": 1, "item": {"source": "catalog", "albumId": 5, "trackId": 51}},
                  {"kind": "song", "title": "Second", "artist": "A", "trackNumber": 1, "discNumber": 2, "item": {"source": "catalog", "albumId": 5, "trackId": 52}}
                ]}}
                """,
            ).album,
        )
        assertEquals(listOf("First", "Second"), album.tracks.map { it.title })
        assertTrue(album.discs)
        // An album with no reference cannot be played from the top, and is not one.
        assertNull(reply("""{"id": 7, "ok": true, "album": {"title": "T", "artist": "A", "tracks": []}}""").album)
        val one = assertNotNull(reply("""{"id": 7, "ok": true, "album": {"title": "T", "artist": "A", "item": {"source": "catalog"}}}""").album)
        assertEquals(emptyList(), one.tracks)
        assertFalse(one.discs)
    }

    @Test
    fun whatIsWrittenUnderAndBesideAResult() {
        val item = ItemReference(JsonObject(emptyMap()))
        val song = Entry(EntryKind.Song, "Take Five", "The Dave Brubeck Quartet", album = "Time Out", duration = 328.832, item = item)
        assertEquals("The Dave Brubeck Quartet — Time Out", Says.under(song))
        assertEquals("5:28", Says.beside(song))
        assertEquals("Time Out", Says.under(song.copy(artist = "")))
        assertEquals("The Dave Brubeck Quartet", Says.under(song.copy(album = null)))
        assertEquals("", Says.beside(song.copy(duration = null)))
        // That a song is the clean version is said first. The original of the same name has a mark after its name, and nothing here.
        assertEquals("Clean version — The Dave Brubeck Quartet — Time Out", Says.under(song.copy(edition = Edition.Clean)))
        assertEquals("Clean version — Time Out", Says.under(song.copy(artist = "", edition = Edition.Clean)))
        assertEquals("The Dave Brubeck Quartet — Time Out", Says.under(song.copy(edition = Edition.Explicit)))

        val album = Entry(EntryKind.Album, "Time Out", "The Dave Brubeck Quartet", trackCount = 7, item = item)
        assertEquals("The Dave Brubeck Quartet", Says.under(album))
        assertEquals("7 tracks", Says.beside(album))
        assertEquals("Clean version — The Dave Brubeck Quartet", Says.under(album.copy(edition = Edition.Clean)))
        assertEquals("Clean version — The Dave Brubeck Quartet — 1959", Says.under(album.copy(edition = Edition.Clean, year = 1959)))
        // At the head of an album's own page there is the artist's name alone, or nothing.
        assertEquals("Clean version — The Dave Brubeck Quartet", Says.whose("The Dave Brubeck Quartet", Edition.Clean))
        assertEquals("Clean version", Says.whose(" ", Edition.Clean))
        assertEquals("", Says.whose("", Edition.Explicit))
        assertEquals("1 track", Says.beside(album.copy(trackCount = 1)))
        assertEquals("", Says.beside(album.copy(trackCount = null)))

        val playlist = Entry(EntryKind.Playlist, "Evening", "", trackCount = 12, item = item)
        assertEquals("", Says.under(playlist))
        assertEquals("12 tracks", Says.beside(playlist))
    }
}
