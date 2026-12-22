// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.ItemReference
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Notices
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.PairingLink
import org.ratecue.remote.core.PlayEvent
import org.ratecue.remote.core.PlayStage
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.SearchKind
import org.ratecue.remote.core.SearchScope
import org.ratecue.remote.core.Session
import org.ratecue.remote.core.TransportAction
import org.ratecue.remote.core.positionAt
import org.ratecue.remote.standin.StandInHelper
import org.ratecue.remote.standin.World
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

/**
 * The app's session and its encrypted connection, run against the stand-in helper over a real TLS
 * connection on this computer. Nothing here is a fake of the connection: the certificate is
 * checked, the WebSocket is a WebSocket, and the pairing is the protocol's.
 *
 * What these cannot show is the helper itself. The helper's own tests do that, and the two meet in
 * `Protocol/fixtures`.
 */
class LinkTests {
    private val closers = ArrayList<() -> Unit>()

    /** What the stand-in wrote to its log, which a test that fails then shows. */
    private val said = java.util.concurrent.CopyOnWriteArrayList<String>()

    @AfterTest
    fun letGo() {
        for (close in closers.reversed()) {
            try {
                close()
            } catch (_: Exception) {
                // A test that failed may have left something half closed.
            }
        }
    }

    private fun helper(
        identity: okhttp3.tls.HeldCertificate = StandInHelper.newIdentity(),
        handsets: List<StandInHelper.Handset> = emptyList(),
        port: Int = 0,
        clock: () -> Long = System::currentTimeMillis,
    ): StandInHelper {
        val helper = StandInHelper(identity, "Hi-Fi Mac", clock, handsets)
        helper.lag = 20
        helper.pace = 30
        helper.log = { line -> said.add(line) }
        helper.start(port)
        closers.add(helper::stop)
        return helper
    }

    private fun endpoint(helper: StandInHelper, certificate: Fingerprint? = helper.fingerprint) =
        Endpoint("127.0.0.1", helper.port, certificate)

    private class Paired(val result: PairingAttempt.Result, val shown: Fingerprint?)

    /** One pairing, on a connection of its own, as the app makes it. */
    private fun pair(to: Endpoint, proof: Proof, name: String = "Test remote"): Paired {
        val timer = SerialTimer()
        val line = HelperLine({ to }, timer::run)
        try {
            val results = ArrayBlockingQueue<PairingAttempt.Result>(1)
            timer.run { PairingAttempt(line, timer, proof, name) { results.put(it) }.start() }
            val result = results.poll(15, TimeUnit.SECONDS) ?: fail("The pairing never ended.")
            return Paired(result, timer.ask { line.shown })
        } finally {
            timer.ask { line.shutDown() }
            timer.shutDown()
        }
    }

    private fun token(helper: StandInHelper, name: String = "Test remote"): String {
        val pairing = helper.openPairing()
        return assertIs<PairingAttempt.Result.Paired>(pair(endpoint(helper), Proof.Secret(pairing.secret), name).result).token
    }

    /** The app's side: a session on a thread of its own, with what it last showed. */
    private inner class Remote(private var to: Endpoint?) : Session.Listener {
        val timer = SerialTimer()
        private val line = HelperLine({ to }, timer::run)
        private val session = Session(line, timer, "0.1.0 (test)", this)

        @Volatile
        var link: Link = Link.Idle

        @Volatile
        var state: RemoteState? = null
        val links = java.util.concurrent.CopyOnWriteArrayList<Link>()

        /** Every stage of a play sequence the helper has told of, in the order they came. */
        val plays = java.util.concurrent.CopyOnWriteArrayList<PlayEvent>()

        init {
            closers.add {
                timer.ask {
                    session.stop()
                    line.shutDown()
                }
                timer.shutDown()
            }
        }

        override fun linkChanged(link: Link) {
            this.link = link
            links.add(link)
        }

        override fun stateChanged(state: RemoteState?) {
            this.state = state
        }

        override fun played(event: PlayEvent) {
            plays.add(event)
        }

        fun start(token: String) = timer.run { session.start(token) }

        fun moveTo(endpoint: Endpoint?) = timer.ask { to = endpoint }

        fun ask(request: Request): Outcome {
            val outcomes = ArrayBlockingQueue<Outcome>(1)
            timer.run { session.request(request) { outcomes.put(it) } }
            return outcomes.poll(15, TimeUnit.SECONDS) ?: fail("The request was never answered: $request")
        }

        /** What a search found. */
        fun search(text: String, scope: SearchScope = SearchScope.Catalog, kind: SearchKind = SearchKind.Songs, limit: Int? = null) =
            assertNotNull(assertIs<Outcome.Done>(ask(Request.Search(text, scope, kind, limit))).reply.results)

        /**
         * Chooses something to play, and waits until the helper has said how it ended. What is given
         * back is every stage it told of for that choice.
         */
        fun play(item: ItemReference): List<PlayEvent> {
            val id = choose(item)
            await("the play sequence should have ended") { plays.any { it.request == id && it.ends } }
            return plays.filter { it.request == id }
        }

        /** Chooses something to play, and gives back the request's id once the helper has accepted it. */
        fun choose(item: ItemReference): Int {
            val outcomes = ArrayBlockingQueue<Outcome>(1)
            val id = timer.ask { session.request(Request.Play(item)) { outcomes.put(it) } }
            assertIs<Outcome.Done>(outcomes.poll(15, TimeUnit.SECONDS) ?: fail("The choice was never answered."))
            return assertNotNull(id)
        }

        /** Where the track is now, as the screen would show it. */
        fun position(): Double? = timer.ask { session.state?.positionAt(timer.tick(), session.clock) }

        fun await(what: String, within: Long = 10_000, met: () -> Boolean) {
            val until = System.nanoTime() + within * 1_000_000
            while (System.nanoTime() < until) {
                if (met()) return
                Thread.sleep(15)
            }
            fail("After $within ms: $what. The link is $link, after $links. The state is $state. The stand-in last said: ${said.takeLast(8)}.")
        }

        fun awaitConnected() = await("the session should be connected") { link is Link.Connected && state != null }
    }

    private fun connected(helper: StandInHelper, name: String = "Test remote"): Remote {
        val remote = Remote(endpoint(helper))
        remote.start(token(helper, name))
        remote.awaitConnected()
        return remote
    }

    @Test
    fun aPairedHandsetSaysHelloAndIsGivenTheState() {
        val helper = helper()
        val remote = connected(helper, "Living room remote")

        assertEquals(Link.Connected(StandInHelper.VERSION), remote.link)
        val state = assertNotNull(remote.state)
        assertEquals("Take Five", state.track?.title)
        assertEquals("The Dave Brubeck Quartet", state.track?.artist)
        assertEquals(Player.Paused, state.music.player)
        assertEquals(100, state.music.volume)
        assertTrue(state.format.available)
        assertNull(state.format.text, "RateCue gives a format only while a track plays.")
        assertEquals(listOf("Living room remote"), helper.handsets().map { it.name })
        assertEquals(1, helper.connected())
    }

    @Test
    fun theTransportControlsMoveMusicAndTheStateFollows() {
        val helper = helper()
        val remote = connected(helper)

        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.music?.player == Player.Playing }
        val playing = assertNotNull(remote.state)
        assertEquals("96 kHz / 24-bit", playing.format.text)
        assertTrue(playing.format.confirmed)
        assertEquals("Confirmed by Music's decoder", playing.format.certainty)
        assertEquals(RemoteState.Upcoming("queued", 44_100, 16, false), playing.next)
        assertEquals(RemoteState.Device(96_000, 24, switching = true), playing.device)

        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("the next track should be current") { remote.state?.track?.title == "Three to Get Ready" }
        assertEquals("44.1 kHz / 16-bit", remote.state?.format?.text)

        assertIs<Outcome.Done>(remote.ask(Request.Seek(300.0)))
        remote.await("the position should have moved near the end") { (remote.position() ?: 0.0) >= 300.0 }
        remote.await("the next track should be buffered by now") { remote.state?.next?.stage == "prebuffered" }

        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Previous)))
        remote.await("the track before should be current") { remote.state?.track?.title == "Take Five" }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Pause)))
        remote.await("Music should be paused") { remote.state?.music?.player == Player.Paused }
        assertNull(remote.state?.next, "What plays next is given only while Music plays.")
    }

    @Test
    fun thePositionMovesOnThoughTheHelpersClockIsHoursFromThePhones() {
        val helper = helper(clock = { System.currentTimeMillis() + 2 * 3_600_000 })
        val remote = connected(helper)
        assertIs<Outcome.Done>(remote.ask(Request.Seek(100.0)))
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.music?.player == Player.Playing }
        Thread.sleep(1_200)
        val position = assertNotNull(remote.position())
        assertTrue(position in 100.8..104.0, "After 1.2 s of playing from 100 s the position is $position.")
    }

    @Test
    fun whatChangesAtTheMacReachesTheHandset() {
        val helper = helper()
        val remote = connected(helper)

        helper.change { volume = 70 }
        remote.await("the lowered volume should be noticed") { remote.state?.says(Notices.MUSIC_VOLUME_BELOW_FULL) == true }
        assertEquals(70, remote.state?.music?.volume)

        helper.change { rateCueRunning = false }
        remote.await("RateCue's absence should be noticed") { remote.state?.says(Notices.RATECUE_NOT_RUNNING) == true }
        val without = assertNotNull(remote.state)
        assertFalse(without.format.available)
        assertNull(without.format.text, "No format is shown that RateCue did not give.")
        assertNull(without.device)

        helper.change { quitMusic() }
        remote.await("Music's absence should be seen") { remote.state?.music?.running == false }
        assertNull(remote.state?.track)
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.Transport(TransportAction.Play)))
        assertEquals(Errors.MUSIC_NOT_RUNNING, refused.error.code)
    }

    @Test
    fun everyCertaintyRateCueHasIsPassedOnAsRateCueSaysIt() {
        val helper = helper()
        val remote = connected(helper)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        for ((report, text, confirmed) in listOf(
            Triple(World.Report.Verified, "96 kHz / 24-bit", true),
            Triple(World.Report.DecoderReported, "≈96 kHz / 24-bit", false),
            Triple(World.Report.Estimated, "≈96 kHz / —", false),
            Triple(World.Report.DecoderConfirmed, "96 kHz / 24-bit", true),
        )) {
            helper.change { this.report = report }
            remote.await("the certainty should be ${report.level}") { remote.state?.format?.level == report.level }
            val format = assertNotNull(remote.state).format
            assertEquals(text, format.text)
            assertEquals(confirmed, format.confirmed)
            assertEquals(report.words, format.certainty)
        }
    }

    @Test
    fun musicsVolumeIsSetToFullAndToNothingElseWhileTheSliderIsOff() {
        val helper = helper()
        val remote = connected(helper)
        helper.change { volume = 40 }
        remote.await("the lowered volume should be seen") { remote.state?.music?.volume == 40 }

        val locked = assertIs<Outcome.Refused>(remote.ask(Request.MusicVolume(60)))
        assertEquals(Errors.VOLUME_LOCKED, locked.error.code)
        assertIs<Outcome.Done>(remote.ask(Request.MusicVolume(100)))
        remote.await("the volume should be full again") { remote.state?.music?.volume == 100 }
        assertEquals(false, remote.state?.says(Notices.MUSIC_VOLUME_BELOW_FULL))
    }

    @Test
    fun theCurrentTracksPictureComesAsAJpeg() {
        val helper = helper()
        val remote = connected(helper)
        val ref = assertNotNull(remote.state?.track?.artwork)
        val reply = assertIs<Outcome.Done>(remote.ask(Request.Artwork(ref, 300))).reply
        assertEquals("image/jpeg", reply.artworkMime)
        val picture = java.util.Base64.getDecoder().decode(assertNotNull(reply.artworkData))
        assertTrue(picture.size > 500)
        assertEquals(listOf(0xFF, 0xD8), picture.take(2).map { it.toInt() and 0xFF }, "A JPEG begins FF D8.")
        val gone = assertIs<Outcome.Refused>(remote.ask(Request.Artwork("track-1", 300)))
        assertEquals(Errors.BAD_REQUEST, gone.error.code)
    }

    @Test
    fun theCatalogIsSearchedForSongsAndForAlbums() {
        val helper = helper()
        val remote = connected(helper)

        val takeFive = remote.search("take five").single()
        assertEquals(EntryKind.Song, takeFive.kind)
        assertEquals("Take Five", takeFive.title)
        assertEquals("The Dave Brubeck Quartet", takeFive.artist)
        assertEquals("Time Out", takeFive.album)
        assertEquals(3, takeFive.trackNumber)
        assertEquals(1, takeFive.discNumber)
        assertEquals(328.832, takeFive.duration)
        assertTrue(takeFive.streamable)

        val albums = remote.search("miles davis", kind = SearchKind.Albums)
        assertEquals(listOf("Kind of Blue" to 5, "Bitches Brew" to 6), albums.map { it.title to it.trackCount })
        assertTrue(albums.all { it.kind == EntryKind.Album && it.artist == "Miles Davis" })

        assertEquals(listOf("Desafinado"), remote.search("JOAO desafinado").map { it.title }, "Case and accents are nothing to a search.")
        assertEquals(emptyList(), remote.search("nothing of the kind"))
        assertFalse(remote.search("doralice").single().streamable)
        assertEquals(3, remote.search("blue", limit = 3).size)
        assertTrue(remote.search("blue").size > 3)

        val refused = assertIs<Outcome.Refused>(remote.ask(Request.Search("blue", SearchScope.Library, SearchKind.Albums)))
        assertEquals(Errors.BAD_REQUEST, refused.error.code)
        assertEquals("The library is searched for songs.", refused.error.message)
    }

    @Test
    fun theLibraryIsSearchedWhileMusicIsThereToAsk() {
        val helper = helper()
        val remote = connected(helper)

        val found = remote.search("blue in green", SearchScope.Library).single()
        assertEquals(EntryKind.Song, found.kind)
        assertEquals(listOf("Blue in Green", "Miles Davis", "Kind of Blue"), listOf(found.title, found.artist, found.album))
        assertEquals(337.0, found.duration)
        assertNull(found.trackNumber, "Music gives the library's tracks no number here.")
        assertEquals("""{"source":"library","libraryId":"D1713CFD2CF13A31"}""", found.item.fields.toString())
        assertEquals(listOf("Evening Rain"), remote.search("harbor rain", SearchScope.Library).map { it.title }, "What is in no catalog is in the library.")
        assertEquals(emptyList(), remote.search("harbor rain"))

        helper.change { quitMusic() }
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.Search("blue", SearchScope.Library, SearchKind.Songs)))
        assertEquals(Errors.MUSIC_NOT_RUNNING, refused.error.code)
        assertTrue(remote.search("blue").isNotEmpty(), "The catalog is searched without Music.")
    }

    @Test
    fun anAlbumIsListedAndOneOfItsTracksIsPlayedWithEachStageSaid() {
        val helper = helper()
        val remote = connected(helper)
        val before = assertNotNull(remote.state?.track?.artwork)

        val found = remote.search("time out", kind = SearchKind.Albums).single()
        val album = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(found.item))).reply.album)
        assertEquals(listOf("Time Out", "The Dave Brubeck Quartet"), listOf(album.title, album.artist))
        assertEquals(found.item, album.item)
        assertEquals(7, album.tracks.size)
        assertEquals((1..7).toList(), album.tracks.map { it.trackNumber })
        assertFalse(album.discs)

        val stages = remote.play(album.tracks[3].item)
        assertEquals(
            listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Skipping, PlayStage.Skipping, PlayStage.Skipping, PlayStage.Playing),
            stages.map { it.stage },
        )
        assertEquals(listOf(2 to 4, 3 to 4, 4 to 4), stages.filter { it.stage == PlayStage.Skipping }.map { it.track to it.of })
        remote.await("the chosen track should be playing") {
            remote.state?.track?.title == "Three to Get Ready" && remote.state?.music?.player == Player.Playing
        }
        assertEquals("44.1 kHz / 16-bit", remote.state?.format?.text)
        assertNotEquals(before, remote.state?.track?.artwork, "Another track has another picture to ask for.")

        // The album from its top: nothing to skip.
        val other = remote.search("blue train", kind = SearchKind.Albums).single()
        assertEquals(listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Playing), remote.play(other.item).map { it.stage })
        remote.await("the album's first track should be playing") { remote.state?.track?.title == "Blue Train" }
        assertEquals("John Coltrane", remote.state?.track?.artist)
        assertEquals("96 kHz / 24-bit", remote.state?.format?.text)

        val two = remote.search("bitches brew", kind = SearchKind.Albums).single()
        assertTrue(assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(two.item))).reply.album).discs)
        val notAnAlbum = assertIs<Outcome.Refused>(remote.ask(Request.Album(remote.search("blue", SearchScope.Library).first().item)))
        assertEquals(Errors.BAD_REQUEST, notAnAlbum.error.code)
    }

    @Test
    fun aNewChoiceTakesThePlaceOfOneUnderWay() {
        val helper = helper()
        val remote = connected(helper)
        helper.pace = 400
        val last = remote.search("pick up sticks").single()
        val album = remote.search("kind of blue", kind = SearchKind.Albums).single()

        val first = remote.choose(last.item)
        remote.await("the first sequence should have begun") { remote.plays.any { it.request == first } }
        helper.pace = 30
        val second = remote.play(album.item)
        assertEquals(PlayStage.Playing, second.last().stage)
        val ofTheFirst = remote.plays.filter { it.request == first }.last()
        assertEquals(PlayStage.Failed, ofTheFirst.stage)
        assertEquals(Errors.REPLACED, ofTheFirst.reason)
        assertEquals("Another choice took this one's place.", ofTheFirst.message)
        assertEquals(1, remote.plays.count { it.request == first && it.ends }, "A sequence is told of its end once.")
        remote.await("the second choice should be playing") { remote.state?.track?.title == "So What" }

        // A transport command ends a sequence as a new choice does.
        helper.pace = 400
        val third = remote.choose(last.item)
        remote.await("the third sequence should have begun") { remote.plays.any { it.request == third } }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Pause)))
        remote.await("the third sequence should have ended") { remote.plays.any { it.request == third && it.ends } }
        assertEquals(Errors.REPLACED, remote.plays.last { it.request == third }.reason)
    }

    @Test
    fun whatCannotBePlayedIsSaidWithItsReason() {
        val helper = helper()
        val remote = connected(helper)

        val unstreamed = remote.play(remote.search("doralice").single().item).single()
        assertEquals(PlayStage.Failed, unstreamed.stage)
        assertEquals(Errors.NOT_STREAMABLE, unstreamed.reason)
        assertEquals("Apple Music does not stream \"Doralice\".", unstreamed.message)
        assertEquals("Take Five", remote.state?.track?.title, "Music was not touched.")

        val takeFive = remote.search("take five").single()
        helper.change { volume = 0 }
        assertEquals(Errors.MUSIC_VOLUME_ZERO, remote.play(takeFive.item).single().reason)
        helper.change { volume = 100 }

        // Music goes on with the album it had: the link is handed over twice, and then it is said.
        helper.change { keepsWhatItHad = true }
        val wrong = remote.play(remote.search("kind of blue", kind = SearchKind.Albums).single().item)
        assertEquals(
            listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Opening, PlayStage.Starting, PlayStage.Failed),
            wrong.map { it.stage },
        )
        assertEquals(Errors.WRONG_TRACK, wrong.last().reason)
        assertEquals(PlayEvent.Left("Blue Rondo à la Turk", "Time Out"), wrong.last().playingInstead)
        assertEquals(
            "Music started another album than the one chosen. Music is on \"Blue Rondo à la Turk\" from \"Time Out\".",
            wrong.last().message,
        )
        helper.change { keepsWhatItHad = false }

        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, remote.play(takeFive.item).single().reason)
    }

    @Test
    fun thePlaylistsAreListedAndOneIsPlayed() {
        val helper = helper()
        val remote = connected(helper)

        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        assertEquals(
            listOf("Evening" to 12, "Sunday Morning" to 7, "From the Boathouse" to 2, "Not Yet Filled" to 0),
            playlists.map { it.title to it.trackCount },
        )
        assertTrue(playlists.all { it.kind == EntryKind.Playlist && it.artist.isEmpty() })

        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[2].item).map { it.stage })
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == "Evening Rain" }
        assertEquals(false, remote.state?.track?.fromCatalog)

        val empty = remote.play(playlists[3].item)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Failed), empty.map { it.stage })
        assertEquals(Errors.PLAY_FAILED, empty.last().reason)

        // A track of the library is played by itself.
        val owned = remote.search("flamenco", SearchScope.Library).single()
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(owned.item).map { it.stage })
        remote.await("the library's track should be playing") { remote.state?.track?.title == "Flamenco Sketches" }
    }

    @Test
    fun aMusicThatDoesNotAnswerIsSentNothingAndTheHandsetIsToldSo() {
        val helper = helper()
        val remote = connected(helper)
        val takeFive = remote.search("take five").single()

        helper.change { musicAnswers = false }
        remote.await("the state should say that Music is not answering") { remote.state?.says(Notices.MUSIC_NOT_ANSWERING) == true }
        assertNull(remote.state?.track, "A Music that does not answer has given no track.")
        val nothingSent = "Music is not answering. Nothing was sent to it."
        for (request in listOf(Request.Transport(TransportAction.Play), Request.Playlists, Request.Search("blue", SearchScope.Library, SearchKind.Songs))) {
            val refused = assertIs<Outcome.Refused>(remote.ask(request))
            assertEquals(Errors.MUSIC_TIMEOUT, refused.error.code, "$request")
            assertEquals(nothingSent, refused.error.message)
        }
        // A choice is accepted, as any is, and then said to have gone nowhere.
        val played = remote.play(takeFive.item).single()
        assertEquals(PlayStage.Failed, played.stage)
        assertEquals(Errors.MUSIC_TIMEOUT, played.reason)
        assertEquals(nothingSent, played.message)
        assertTrue(remote.search("blue").isNotEmpty(), "The catalog is searched without Music.")

        helper.change { musicAnswers = true }
        remote.await("the notice should be gone") { remote.state?.says(Notices.MUSIC_NOT_ANSWERING) == false }
        assertEquals(Player.Paused, remote.state?.music?.player, "Nothing that was tapped meanwhile reached Music.")
        assertEquals("Take Five", remote.state?.track?.title)
        assertTrue(remote.search("blue", SearchScope.Library).isNotEmpty())
    }

    @Test
    fun aSearchOverTheLimitIsToldHowLongToWait() {
        val helper = helper()
        val remote = connected(helper)

        helper.limitSearches(30)
        val told = assertIs<Outcome.Refused>(remote.ask(Request.Search("blue", SearchScope.Catalog, SearchKind.Songs)))
        assertEquals(Errors.SEARCH_LIMITED, told.error.code)
        assertTrue(assertNotNull(told.error.retryAfter) in 29..30, "Told to wait ${told.error.retryAfter} seconds.")
        assertTrue(remote.search("blue", SearchScope.Library).isNotEmpty(), "The library is Music's to search, and has no such limit.")
        helper.limitSearches(0)

        // The helper's own limit: twenty searches go out to the service in a minute, and a kept answer is not one of them.
        repeat(StandInHelper.MOST_SEARCHES) { remote.search("blue $it") }
        val over = assertIs<Outcome.Refused>(remote.ask(Request.Search("one more", SearchScope.Catalog, SearchKind.Songs)))
        assertEquals(Errors.SEARCH_LIMITED, over.error.code)
        assertTrue(assertNotNull(over.error.retryAfter) in 50..60, "Told to wait ${over.error.retryAfter} seconds.")
        remote.search("blue 7")
    }

    @Test
    fun aSearchServiceThatDoesNotAnswerIsSaidSo() {
        val helper = helper()
        val remote = connected(helper)
        val album = remote.search("blue train", kind = SearchKind.Albums).single()

        helper.searchAnswers = false
        val search = assertIs<Outcome.Refused>(remote.ask(Request.Search("coltrane", SearchScope.Catalog, SearchKind.Songs)))
        assertEquals(Errors.SEARCH_UNAVAILABLE, search.error.code)
        val listing = assertIs<Outcome.Refused>(remote.ask(Request.Album(album.item)))
        assertEquals(Errors.SEARCH_UNAVAILABLE, listing.error.code)
        // The helper looks the album up before it plays it, so a choice ends there too, and Music is not touched.
        val played = remote.play(album.item).single()
        assertEquals(PlayStage.Failed, played.stage)
        assertEquals(Errors.SEARCH_UNAVAILABLE, played.reason)
        assertEquals("Take Five", remote.state?.track?.title)

        helper.searchAnswers = true
        assertEquals(5, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(album.item))).reply.album).tracks.size)
    }

    @Test
    fun aMacThatShowsAnotherCertificateIsNotSpokenTo() {
        val helper = helper()
        val token = token(helper)
        // Another helper's certificate: what a handset would hold if this were not its own helper.
        val other = Fingerprint.of(StandInHelper.newIdentity().certificate.encoded)
        val remote = Remote(endpoint(helper, other))
        remote.start(token)
        remote.await("the session should have failed at least twice") { (remote.link as? Link.Looking)?.failures?.let { it >= 2 } == true }
        assertEquals(HelperLine.NOT_THE_PAIRED_HELPER, (remote.link as Link.Looking).why)
        assertTrue(remote.links.none { it is Link.Connected })
        assertNull(remote.state)
        assertEquals(0, helper.connected(), "The token was never sent: no handset said hello.")
    }

    @Test
    fun pairingByTheQRCodeAcceptsOnlyTheCertificateTheCodeNamed() {
        val helper = helper()
        val pairing = helper.openPairing()
        val link = assertNotNull(PairingLink.parse(helper.link("127.0.0.1", pairing)), "The stand-in's link is one the app reads.")
        assertEquals(helper.fingerprint, link.certificate)
        assertEquals(helper.port, link.port)

        // The link as it would be if someone else's Mac answered at that address.
        val other = Fingerprint.of(StandInHelper.newIdentity().certificate.encoded)
        val refused = pair(Endpoint(link.host, link.port, other), Proof.Secret(link.secret))
        assertEquals(PairingAttempt.Result.Failed(HelperLine.NOT_THE_PAIRED_HELPER), refused.result)
        assertEquals(emptyList(), helper.handsets(), "The secret was never sent.")

        val paired = pair(Endpoint(link.host, link.port, link.certificate), Proof.Secret(link.secret), "Living room remote")
        val result = assertIs<PairingAttempt.Result.Paired>(paired.result)
        assertEquals(64, result.token.length)
        assertEquals("Hi-Fi Mac", result.helper)
        assertEquals(helper.handsets().single().id, result.handset)
        assertEquals(StandInHelper.sha256(result.token), helper.handsets().single().tokenHash)
    }

    @Test
    fun pairingByTheTypedCodeGivesTheCheckNumberToCompare() {
        val helper = helper()
        val pairing = helper.openPairing()
        val paired = pair(endpoint(helper, certificate = null), Proof.Code(pairing.code))
        assertIs<PairingAttempt.Result.Paired>(paired.result)
        val shown = assertNotNull(paired.shown, "The connection says which certificate it took.")
        assertEquals(helper.fingerprint, shown)
        assertEquals(pairing.check, shown.checkNumber, "The handset shows the number the Mac shows.")
    }

    @Test
    fun aPairingWorksOnceAndFiveWrongTriesEndIt() {
        val helper = helper()
        val refusal = PairingAttempt.Result.Refused(Errors.UNAUTHORIZED, "No pairing is open for this.")
        assertEquals(refusal, pair(endpoint(helper), Proof.Code("123456")).result, "No pairing is open at all.")

        val first = helper.openPairing()
        assertIs<PairingAttempt.Result.Paired>(pair(endpoint(helper), Proof.Secret(first.secret)).result)
        assertEquals(refusal, pair(endpoint(helper), Proof.Secret(first.secret)).result, "A secret is good once.")
        assertEquals(refusal, pair(endpoint(helper), Proof.Code(first.code)).result, "And so is its code.")

        val second = helper.openPairing()
        val wrong = if (second.code == "000000") "000001" else "000000"
        repeat(5) { assertEquals(refusal, pair(endpoint(helper), Proof.Code(wrong)).result) }
        assertEquals(refusal, pair(endpoint(helper), Proof.Code(second.code)).result, "Five wrong tries end the pairing.")
        assertEquals(1, helper.handsets().size)
    }

    @Test
    fun aTokenTheHelperDoesNotKnowEndsTheSessionWithoutAnotherTry() {
        val helper = helper()
        val remote = Remote(endpoint(helper))
        remote.start("0".repeat(64))
        remote.await("the session should have been told it is not known") { remote.link == Link.Removed }
        Thread.sleep(1_200)
        assertEquals(Link.Removed, remote.link, "It does not go on trying with a token that was refused.")
        assertEquals(listOf(Link.Looking(0, null), Link.Removed), remote.links.toList())
    }

    @Test
    fun aHandsetRemovedAtTheMacIsToldSoAndStops() {
        val helper = helper()
        val remote = connected(helper)
        assertTrue(helper.forget(helper.handsets().single().id))
        remote.await("the session should have been told it was removed") { remote.link == Link.Removed }
        assertNull(remote.state, "The state of a helper that is gone is not shown.")
        Thread.sleep(700)
        assertEquals(Link.Removed, remote.link)
        assertEquals(0, helper.connected())
    }

    @Test
    fun aHelperThatStopsIsLookedForAndFoundWhenItIsBack() {
        val identity = StandInHelper.newIdentity()
        val first = helper(identity)
        val port = first.port
        val remote = connected(first)
        val handsets = first.handsets()

        first.stop()
        remote.await("the session should be looking for the helper") { remote.link is Link.Looking }
        assertNull(remote.state, "The last state is not left on the screen as if it were the present one.")
        val afterTheStop = remote.links.dropWhile { it !is Link.Connected }.first { it is Link.Looking }
        assertEquals(Link.Looking(1, "The helper has stopped."), afterTheStop, "The helper said it was stopping, and the screen can say so.")
        val lost = assertIs<Outcome.Lost>(remote.ask(Request.Transport(TransportAction.Play)))
        assertFalse(lost.connected)

        Thread.sleep(1_500)
        val began = System.nanoTime()
        helper(identity, handsets, port)
        remote.await("the session should have found the helper again", within = 10_000) { remote.link is Link.Connected && remote.state != null }
        val took = (System.nanoTime() - began) / 1_000_000
        assertTrue(took < 10_000, "The helper was found again after $took ms.")
        assertEquals("Take Five", remote.state?.track?.title)
    }

    @Test
    fun aHelperWhoseAddressChangedIsFoundAtTheNewOne() {
        val identity = StandInHelper.newIdentity()
        val first = helper(identity)
        val remote = connected(first)
        val handsets = first.handsets()
        first.stop()
        remote.await("the session should be looking for the helper") { remote.link is Link.Looking }

        // The same helper, by its certificate, on another port: as when the Mac was given another address.
        val second = helper(identity, handsets)
        assertNotEquals(first.port, second.port)
        assertEquals(first.fingerprint, second.fingerprint)
        remote.moveTo(endpoint(second))
        remote.await("the session should have found the helper at its new address") { remote.link is Link.Connected && remote.state != null }
    }

    @Test
    fun withNoAddressTheSessionSaysSoAndKeepsLooking() {
        val remote = Remote(null)
        remote.start("0".repeat(64))
        remote.await("the session should say the address is not known") { (remote.link as? Link.Looking)?.why == HelperLine.ADDRESS_NOT_KNOWN }
    }

    @Test
    fun aFailureIsPutInWordsForTheScreen() {
        assertEquals(HelperLine.CANNOT_BE_REACHED, HelperLine.words(java.net.ConnectException("refused"), null))
        assertEquals(HelperLine.CANNOT_BE_REACHED, HelperLine.words(java.net.SocketTimeoutException("timeout"), null))
        assertEquals(HelperLine.NOT_SECURE, HelperLine.words(javax.net.ssl.SSLHandshakeException("no cipher"), null))
        val notTheHelper = javax.net.ssl.SSLHandshakeException("handshake")
        notTheHelper.initCause(java.security.cert.CertificateException(HelperTrust.NOT_THE_HELPER))
        assertEquals(HelperLine.NOT_THE_PAIRED_HELPER, HelperLine.words(notTheHelper, null))
    }
}
