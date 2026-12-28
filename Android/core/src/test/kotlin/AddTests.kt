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
 * the answer. The answers here are written out. The helper's own examples are read from the files
 * in `FixtureTests`.
 */
class AddTests {
    private fun fields(text: String) = Json.parseToJsonElement(text) as JsonObject

    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    private val line = FakeLine()
    private val timer = FakeTimer()
    private val session = Session(line, timer, "0.1.0 (1)", object : Session.Listener {
        override fun linkChanged(link: Link) = Unit
        override fun stateChanged(state: RemoteState?) = Unit
    })
    private val watch = AddWatch()
    private val evening = ItemReference(fields("""{"source":"playlist","playlistId":"00000000000000AB"}"""))

    /** Plays the helper's part up to a good hello. */
    private fun connect() {
        session.start("token")
        greet()
    }

    private fun greet() {
        line.events!!.opened()
        line.events!!.text(Fixtures.read("replies.json").getValue("hello").toString().replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
        assertIs<Link.Connected>(session.link)
    }

    /** Asks for the add as the app does. What is given back has what the app says of a request that ended with no answer. */
    private fun add(): List<String?> {
        val said = ArrayList<String?>()
        assertTrue(watch.asks())
        session.request(Request.AddToPlaylist("track-4102", evening)) { said.add(watch.ended(it)) }
        return said
    }

    private fun adds() = line.sent.count { fields(it).text("type") == "addToPlaylist" }

    @Test
    fun anAddWhoseConnectionWentBeforeTheAnswerIsNotTakenForOneThatWasNeverSent() {
        connect()
        val said = add()
        assertEquals(1, adds())
        assertTrue(said.isEmpty() && watch.isAsked, "It waits for the answer.")
        assertFalse(watch.asks(), "No other playlist is chosen meanwhile.")

        line.events!!.closed(null)
        assertEquals(listOf<String?>("The connection was lost before the helper answered. The playlist itself says whether the track was added."), said)
        assertFalse(watch.isAsked)
        assertTrue(watch.isInDoubt, "The playlists are to be read again.")

        // On the next connection it is not sent a second time: that could add the track twice.
        timer.pass(500)
        greet()
        assertEquals(1, adds())
        assertTrue(watch.isInDoubt)
        // Once the playlists have been read there is nothing more to look for, and not on any connection after it.
        watch.looked()
        assertFalse(watch.isInDoubt)
        line.events!!.closed(null)
        assertFalse(watch.isInDoubt)
    }

    @Test
    fun anAddThatCouldNotBeSentIsSaidToHaveAskedNothing() {
        val unsent = listOf<String?>("Not connected to the helper, so nothing was asked.")
        assertEquals(unsent, add())
        assertFalse(watch.isAsked)
        assertFalse(watch.isInDoubt, "Nothing was sent, so there is nothing to look for.")

        // So it is where the connection is thought to stand, and does not take the request.
        connect()
        line.broken = true
        assertEquals(unsent, add())
        assertFalse(watch.isInDoubt)
        assertEquals(0, adds())
    }

    @Test
    fun oneThatWasSentBeforeDoesNotMakeTheNextOneLookSent() {
        connect()
        assertEquals(emptyList(), add())
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":true}""")
        assertFalse(watch.isAsked)
        line.events!!.closed(null)
        assertEquals(listOf<String?>("Not connected to the helper, so nothing was asked."), add())
        assertFalse(watch.isInDoubt)
    }

    @Test
    fun oneThatIsInDoubtIsStillLookedForWhenTheNextOneCouldNotBeSentOrWasRefused() {
        connect()
        add()
        line.events!!.closed(null)
        add()
        assertTrue(watch.isInDoubt, "The first may have been done at the Mac.")

        timer.pass(500)
        greet()
        add()
        refuse("notAdded", "Music no longer has that playlist. Nothing was added.")
        assertTrue(watch.isInDoubt, "That says nothing of the first.")
    }

    /** The helper refuses the last request, under this name and in these words. */
    private fun refuse(code: String, words: String) =
        line.events!!.text("""{"error":"$code","id":${line.last().whole("id")},"message":"$words","ok":false}""")

    @Test
    fun oneThatTheHelperCouldNotSeeInThePlaylistIsLookedForAndIsNotSentAgain() {
        connect()
        val words = "Music was told to add the track and gave no error, and the playlist does not show it. Look there before adding it again."
        val said = add()
        // The name as the helper writes it, and not the app's word for it: no example of it is in the protocol's folder.
        refuse("notConfirmed", words)
        assertEquals(listOf(null), said, "It is said in the helper's words, as any refusal is.")
        assertEquals(words, Says.notAdded(RemoteError(Errors.NOT_CONFIRMED, words)))
        assertFalse(watch.isAsked)
        assertTrue(watch.isInDoubt, "The playlists are to be read again.")
        assertEquals(1, adds(), "It is not sent a second time: that could add the track twice.")
        watch.looked()
        assertFalse(watch.isInDoubt)

        // Any other refusal says that nothing was added, and there is nothing to look for.
        for (code in listOf("notAdded", "wrongTrack", "musicTimeout", "badRequest")) {
            add()
            refuse(code, "Nothing was added.")
            assertFalse(watch.isInDoubt, code)
        }
    }

    @Test
    fun oneThatTheHelperNeverAnsweredIsSaidSoWhileTheConnectionStands() {
        connect()
        val said = add()
        timer.pass(Session.ADD_WITHIN)
        assertEquals(listOf<String?>("The helper did not answer. The playlist itself says whether the track was added."), said)
        assertFalse(watch.isAsked)
        assertFalse(watch.isInDoubt)
    }

    @Test
    fun whatTheHelperAnsweredIsSaidByItsAnswer() {
        connect()
        val refused = add()
        line.events!!.text("""{"error":"notAdded","id":${line.last().whole("id")},"message":"The track is in that playlist already. Nothing was added.","ok":false}""")
        assertEquals(listOf(null), refused)
        val done = add()
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":true}""")
        assertEquals(listOf(null), done)
        assertFalse(watch.isAsked || watch.isInDoubt)
    }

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
        val evening = Entry(EntryKind.Playlist, "Evening", "", trackCount = 12, takesTracks = true, item = item)
        assertEquals("Added to \"Evening\".", Says.added(evening))

        // A track of Apple Music that was not in the library is in it now as well.
        val both = reply("""{"id":42,"ok":true,"addedToLibrary":true}""")
        assertTrue(both.addedToLibrary)
        assertEquals("Added to \"Evening\", and to the library.", Says.added(evening, both.addedToLibrary))
        // A reply without the field means that the library was not added to, and a word is no flag.
        assertFalse(reply("""{"id":42,"ok":true}""").addedToLibrary)
        assertFalse(reply("""{"id":42,"ok":true,"addedToLibrary":"true"}""").addedToLibrary)

        // When the track was not in the library in time, the helper's words say what was and was not done.
        val notInTime = assertNotNull(
            reply(
                """{"error":"notAdded","id":42,"ok":false,"message":"Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it."}""",
            ).error,
        )
        assertEquals(
            "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it.",
            Says.notAdded(notInTime),
        )
    }
}
