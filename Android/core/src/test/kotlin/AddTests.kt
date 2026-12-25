// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * Add to playlist: which playlists take a track, what the request is, and what the app says of
 * the answer. The answers here are the helper's own examples, written out, since the helper's
 * half is not in `main` yet and its examples are read from the files once it is.
 */
class AddTests {
    private fun fields(text: String) = Json.parseToJsonElement(text) as JsonObject

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    @Test
    fun aPlaylistTakesATrackOnlyWhereTheHelperSaysSo() {
        val playlists = assertNotNull(
            reply(
                """{"id":41,"ok":true,"playlists":[
                {"artist":"","item":{"playlistId":"00000000000000AB","source":"playlist"},"kind":"playlist","takesTracks":true,"title":"Evening","trackCount":12},
                {"artist":"","item":{"playlistId":"00000000000000AC","source":"playlist"},"kind":"playlist","title":"Recently Played","trackCount":25},
                {"artist":"","item":{"playlistId":"00000000000000AD","source":"playlist"},"kind":"playlist","takesTracks":false,"title":"Said Not To","trackCount":3},
                {"artist":"","item":{"playlistId":"00000000000000AE","source":"playlist"},"kind":"playlist","takesTracks":"true","title":"Said in a Word","trackCount":3}
                ]}""",
            ).playlists,
        )
        // One Music fills by a rule has no such field, and neither has any line of an older helper. A word is not a flag.
        assertEquals(listOf(true, false, false, false), playlists.map { it.takesTracks })
        assertEquals(listOf(12, 25, 3, 3), playlists.map { it.trackCount })

        // A song's line is no playlist, whatever it has.
        val song = assertNotNull(
            Entry.read(fields("""{"kind":"song","title":"So What","artist":"Miles Davis","takesTracks":true,"item":{"source":"library","libraryId":"D1713CFD2CF13A31"}}""")),
        )
        assertFalse(song.takesTracks)
    }

    @Test
    fun theRequestNamesTheTrackByItsPictureAndHandsThePlaylistsReferenceBack() {
        val playlist = ItemReference(fields("""{"source":"playlist","playlistId":"00000000000000AB"}"""))
        val text = Request.AddToPlaylist("track-4102", playlist).text(42)
        assertEquals(
            Json.parseToJsonElement("""{"type":"addToPlaylist","id":42,"ref":"track-4102","playlist":{"source":"playlist","playlistId":"00000000000000AB"}}"""),
            Json.parseToJsonElement(text),
        )
        assertTrue(text.toByteArray(Charsets.UTF_8).size <= Wire.LONGEST_REQUEST)
    }

    @Test
    fun whatTheHelperSaysOfATrackItDidNotAddIsSaidInItsWords() {
        val already = assertNotNull(reply("""{"error":"notAdded","id":42,"message":"The track is in that playlist already. Nothing was added.","ok":false}""").error)
        assertEquals(Errors.NOT_ADDED, already.code)
        assertEquals("The track is in that playlist already. Nothing was added.", Says.notAdded(already))

        val late = assertNotNull(reply("""{"error":"wrongTrack","id":42,"message":"Music has gone on to another track. Nothing was added.","ok":false}""").error)
        assertEquals(Errors.WRONG_TRACK, late.code)
        assertEquals("Music has gone on to another track. Nothing was added.", Says.notAdded(late))

        // A helper that was replaced by an older build after it had listed its playlists.
        val older = assertNotNull(reply("""{"error":"badRequest","id":42,"message":"The helper does not know the request \"addToPlaylist\".","ok":false}""").error)
        assertEquals("The helper on the Mac does not have Add to playlist. Nothing was changed.", Says.notAdded(older))
    }

    @Test
    fun whatWasAddedIsSaidWithThePlaylistsName() {
        val item = ItemReference(fields("""{"source":"playlist","playlistId":"00000000000000AB"}"""))
        assertEquals("Added to \"Evening\".", Says.added(Entry(EntryKind.Playlist, "Evening", "", trackCount = 12, takesTracks = true, item = item)))
    }
}
