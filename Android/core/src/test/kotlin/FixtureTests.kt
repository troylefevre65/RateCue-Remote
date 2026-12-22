// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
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
 * The example messages in `Protocol/fixtures`, which the helper's tests read too. The requests there
 * must be exactly what this app writes, and the replies and events there must be read by it, so that
 * the two sides cannot drift apart unnoticed.
 *
 * Each test names every example in its file. An example the helper adds fails here until the app
 * has been made to read it.
 */
class FixtureTests {
    private fun reference(vararg fields: Pair<String, Any>) = ItemReference(buildJsonObject {
        for ((key, value) in fields) if (value is Int) put(key, value) else put(key, value.toString())
    })

    @Test
    fun theRequestsAreWhatTheAppWrites() {
        val catalogAlbum = reference("source" to "catalog", "albumId" to 193085545)
        val written = mapOf(
            "hello" to Request.Hello("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", "0.1.0 (1)").text(1),
            "state" to Request.State.text(2),
            "transportPlay" to Request.Transport(TransportAction.Play).text(3),
            "transportPause" to Request.Transport(TransportAction.Pause).text(4),
            "transportPlayPause" to Request.Transport(TransportAction.PlayPause).text(5),
            "transportNext" to Request.Transport(TransportAction.Next).text(6),
            "transportBack" to Request.Transport(TransportAction.Back).text(7),
            "transportPrevious" to Request.Transport(TransportAction.Previous).text(8),
            "transportSeek" to Request.Seek(61.5).text(9),
            "searchCatalogSongs" to Request.Search("take five", SearchScope.Catalog, SearchKind.Songs, 25).text(10),
            "searchCatalogAlbums" to Request.Search("time out", SearchScope.Catalog, SearchKind.Albums, 25).text(11),
            "searchLibrary" to Request.Search("blue", SearchScope.Library, SearchKind.Songs).text(12),
            "album" to Request.Album(catalogAlbum).text(13),
            "playlists" to Request.Playlists.text(14),
            "playCatalogAlbum" to Request.Play(catalogAlbum).text(15),
            "playCatalogTrack" to Request.Play(reference("source" to "catalog", "albumId" to 193085545, "trackId" to 193085790)).text(16),
            "playLibraryTrack" to Request.Play(reference("source" to "library", "libraryId" to "D1713CFD2CF13A31")).text(17),
            "playPlaylist" to Request.Play(reference("source" to "playlist", "playlistId" to "00000000000000AB")).text(18),
            "artwork" to Request.Artwork("track-13976", 600).text(19),
            "musicVolume" to Request.MusicVolume(100).text(20),
            "pairBySecret" to Request.Pair(Proof.Secret("0123456789abcdef0123456789abcdef"), "Living room remote").text(1),
            "pairByCode" to Request.Pair(Proof.Code("123456"), "Living room remote").text(1),
        )
        val kept = Fixtures.read("requests.json")
        // This one is for the helper: a field of a later version, which it must ignore.
        assertEquals(written.keys + "withAFieldOfALaterVersion", kept.keys)
        for ((name, text) in written) {
            val made = kotlinx.serialization.json.Json.parseToJsonElement(text)
            assertTrue(Fixtures.same(made, kept[name]), "requests.json: $name is not what the app writes: $text")
            assertTrue(text.toByteArray(Charsets.UTF_8).size <= Wire.LONGEST_REQUEST)
        }
    }

    private fun reply(name: String, replies: Map<String, JsonObject>): Incoming.Reply =
        assertIs<Incoming.Reply>(Messages.read(replies.getValue(name).toString()), "replies.json: $name")

    @Test
    fun everyExampleReplyIsRead() {
        val replies = Fixtures.read("replies.json")
        assertEquals(
            setOf(
                "accepted", "album", "artwork", "hello", "paired", "playlists", "refusedPairing", "refusedSearchLimited",
                "refusedUnauthorized", "refusedUnsupportedProtocol", "refusedVolumeLocked", "searchAlbums", "searchLibrary",
                "searchSongs", "state",
            ),
            replies.keys,
        )

        val paired = reply("paired", replies)
        assertTrue(paired.ok)
        assertEquals("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", paired.token)
        assertEquals("Hi-Fi Mac", paired.helper)
        assertEquals("5a1b2c3d", paired.handset)
        val refusedPairing = assertNotNull(reply("refusedPairing", replies).error)
        assertEquals(Errors.UNAUTHORIZED, refusedPairing.code)
        assertEquals("No pairing is open for this.", refusedPairing.message)

        val accepted = reply("accepted", replies)
        assertTrue(accepted.ok)
        assertEquals(3, accepted.id)

        val hello = reply("hello", replies)
        assertTrue(hello.ok)
        assertEquals("0.1.0", hello.helper)
        checkThePlayingState(assertNotNull(hello.state))
        checkThePlayingState(assertNotNull(reply("state", replies).state))

        val artwork = reply("artwork", replies)
        assertEquals("image/jpeg", artwork.artworkMime)
        assertEquals("/9j/2Q==", artwork.artworkData)

        val timeOut = reference("source" to "catalog", "albumId" to 193085545)
        val takeFive = Entry(
            kind = EntryKind.Song, title = "Take Five", artist = "The Dave Brubeck Quartet", album = "Time Out",
            trackNumber = 3, discNumber = 1, duration = 328.832,
            item = reference("source" to "catalog", "albumId" to 193085545, "trackId" to 193085790),
        )
        assertEquals(listOf(takeFive), reply("searchSongs", replies).results)
        assertEquals(
            listOf(Entry(EntryKind.Album, "Time Out", "The Dave Brubeck Quartet", trackCount = 7, item = timeOut)),
            reply("searchAlbums", replies).results,
        )
        assertEquals(
            listOf(
                Entry(
                    EntryKind.Song, "Blue in Green", "Miles Davis", album = "Kind of Blue", duration = 337.0,
                    item = reference("source" to "library", "libraryId" to "D1713CFD2CF13A31"),
                ),
            ),
            reply("searchLibrary", replies).results,
        )
        assertEquals(AlbumListing("Time Out", "The Dave Brubeck Quartet", timeOut, listOf(takeFive)), reply("album", replies).album)
        assertEquals(
            listOf(
                Entry(
                    EntryKind.Playlist, "Evening", "", trackCount = 12,
                    item = reference("source" to "playlist", "playlistId" to "00000000000000AB"),
                ),
            ),
            reply("playlists", replies).playlists,
        )
        // A reply to something else has none of these.
        assertNull(accepted.results)
        assertNull(accepted.playlists)
        assertNull(accepted.album)
        assertNull(reply("searchSongs", replies).album)

        val limited = assertNotNull(reply("refusedSearchLimited", replies).error)
        assertEquals(Errors.SEARCH_LIMITED, limited.code)
        assertEquals(12, limited.retryAfter)
        assertEquals("Too many searches in a short time.", limited.message)

        assertEquals(Errors.UNAUTHORIZED, reply("refusedUnauthorized", replies).error?.code)
        val unsupported = assertNotNull(reply("refusedUnsupportedProtocol", replies).error)
        assertEquals(Errors.UNSUPPORTED_PROTOCOL, unsupported.code)
        assertEquals(listOf(0), unsupported.protocols)
        assertEquals(Errors.VOLUME_LOCKED, reply("refusedVolumeLocked", replies).error?.code)
    }

    private fun checkThePlayingState(state: RemoteState) {
        assertEquals(Stamp.millis("2026-12-21T16:42:05.120Z"), state.atMillis)
        assertEquals(RemoteState.Music(running = true, allowed = true, player = Player.Playing, volume = 100), state.music)
        val track = assertNotNull(state.track)
        assertEquals("Take Five", track.title)
        assertEquals("The Dave Brubeck Quartet", track.artist)
        assertEquals("Time Out", track.album)
        assertEquals(328.832, track.duration)
        assertEquals(12.5, track.position)
        assertEquals(state.atMillis, track.positionAtMillis)
        assertTrue(track.fromCatalog)
        assertEquals("track-13976", track.artwork)
        assertEquals(
            RemoteState.Format(
                available = true, text = "96 kHz / 24-bit", rateHz = 96_000, bitDepth = 24, lossy = false, dolbyAtmos = false,
                level = "decoderConfirmed", confirmed = true, certainty = "Confirmed by Music's decoder",
            ),
            state.format,
        )
        assertEquals(RemoteState.Upcoming("prebuffered", 44_100, 16, false), state.next)
        assertEquals(RemoteState.Device(96_000, 24, switching = true), state.device)
        assertEquals(emptyList(), state.notices)
    }

    private fun event(name: String, events: Map<String, JsonObject>): Incoming = Messages.read(events.getValue(name).toString())

    @Test
    fun everyExampleEventIsRead() {
        val events = Fixtures.read("events.json")
        assertEquals(
            setOf(
                "bye", "byeRemoved", "playFailed", "playFailedVolumeZero", "playOpening", "playPlaying", "playSkipping",
                "playStarting", "state", "stateMusicNotAllowed", "stateMusicNotRunning", "stateWithoutRateCue",
            ),
            events.keys,
        )

        assertEquals(Incoming.Bye("stopping"), event("bye", events))
        assertEquals(Incoming.Bye("removed"), event("byeRemoved", events))
        assertEquals(PlayEvent(7, PlayStage.Opening), assertIs<Incoming.Play>(event("playOpening", events)).event)
        assertEquals(PlayEvent(7, PlayStage.Starting), assertIs<Incoming.Play>(event("playStarting", events)).event)
        assertEquals(PlayEvent(7, PlayStage.Skipping, track = 2, of = 3), assertIs<Incoming.Play>(event("playSkipping", events)).event)
        val playing = assertIs<Incoming.Play>(event("playPlaying", events)).event
        assertEquals(PlayEvent(7, PlayStage.Playing), playing)
        assertTrue(playing.ends)

        val failed = assertIs<Incoming.Play>(event("playFailed", events)).event
        assertEquals(PlayStage.Failed, failed.stage)
        assertEquals(Errors.WRONG_TRACK, failed.reason)
        assertEquals(PlayEvent.Left("So What", "Kind of Blue"), failed.playingInstead)
        assertTrue(assertNotNull(failed.message).startsWith("Music started another album"))
        val silent = assertIs<Incoming.Play>(event("playFailedVolumeZero", events)).event
        assertEquals(Errors.MUSIC_VOLUME_ZERO, silent.reason)
        assertNull(silent.playingInstead)

        checkThePlayingState(assertIs<Incoming.State>(event("state", events)).state)

        val withoutRateCue = assertIs<Incoming.State>(event("stateWithoutRateCue", events)).state
        assertEquals(Player.Paused, withoutRateCue.music.player)
        assertEquals(70, withoutRateCue.music.volume)
        assertFalse(withoutRateCue.format.available)
        assertNull(withoutRateCue.format.text)
        assertNull(withoutRateCue.next)
        assertNull(withoutRateCue.device)
        assertEquals(listOf(Notices.MUSIC_VOLUME_BELOW_FULL, Notices.RATECUE_NOT_RUNNING), withoutRateCue.notices)
        assertEquals("Take Five", withoutRateCue.track?.title)

        val notRunning = assertIs<Incoming.State>(event("stateMusicNotRunning", events)).state
        assertFalse(notRunning.music.running)
        assertTrue(notRunning.music.allowed)
        assertNull(notRunning.track)
        assertNull(notRunning.music.volume)

        val notAllowed = assertIs<Incoming.State>(event("stateMusicNotAllowed", events)).state
        assertTrue(notAllowed.music.running)
        assertFalse(notAllowed.music.allowed)
        assertNull(notAllowed.track)
    }

    @Test
    fun aMessageOfALaterVersionIsReadAsFarAsItIsUnderstood() {
        val state = Fixtures.read("events.json").getValue("state")
        val later = JsonObject(state + ("notKnownYet" to JsonPrimitive(true)) + ("format" to JsonObject(
            (state.getValue("format") as JsonObject) + ("alsoNew" to JsonPrimitive("x")),
        )))
        checkThePlayingState(assertIs<Incoming.State>(Messages.read(later.toString())).state)
        assertIs<Incoming.Unread>(Messages.read("""{"type":"dance"}"""))
        assertIs<Incoming.Unread>(Messages.read("not JSON"))
        assertIs<Incoming.Unread>(Messages.read("[1, 2]"))
        // A player state this build does not know is not taken for playing or for stopped.
        val other = assertIs<Incoming.State>(Messages.read("""{"type":"state","music":{"running":true,"allowed":true,"player":"rewinding"}}"""))
        assertEquals(Player.Other, other.state.music.player)
    }
}
