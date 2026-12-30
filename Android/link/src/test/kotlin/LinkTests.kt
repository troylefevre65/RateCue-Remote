// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import okhttp3.tls.HandshakeCertificates
import org.ratecue.remote.core.AddWatch
import org.ratecue.remote.core.ChosenCovers
import org.ratecue.remote.core.CoverWatch
import org.ratecue.remote.core.DeviceMatch
import org.ratecue.remote.core.DeviceWatch
import org.ratecue.remote.core.Edition
import org.ratecue.remote.core.Entry
import org.ratecue.remote.core.EntryKind
import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.Finding
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.FormatWords
import org.ratecue.remote.core.HomeKind
import org.ratecue.remote.core.HomeListing
import org.ratecue.remote.core.ItemReference
import org.ratecue.remote.core.LibraryList
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.ListPage
import org.ratecue.remote.core.ListWatch
import org.ratecue.remote.core.LouderNext
import org.ratecue.remote.core.Loudness
import org.ratecue.remote.core.Lyrics
import org.ratecue.remote.core.LyricsSheet
import org.ratecue.remote.core.LyricsWatch
import org.ratecue.remote.core.MusicRepeat
import org.ratecue.remote.core.Notices
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.PairingLink
import org.ratecue.remote.core.Passcode
import org.ratecue.remote.core.PasscodeWatch
import org.ratecue.remote.core.PassedOver
import org.ratecue.remote.core.PictureWatch
import org.ratecue.remote.core.PlayEvent
import org.ratecue.remote.core.PlayStage
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.Releases
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
import org.ratecue.remote.core.Says
import org.ratecue.remote.core.SearchKind
import org.ratecue.remote.core.SearchScope
import org.ratecue.remote.core.SearchWatch
import org.ratecue.remote.core.SeekWatch
import org.ratecue.remote.core.Session
import org.ratecue.remote.core.StarWatch
import org.ratecue.remote.core.StartPage
import org.ratecue.remote.core.StartRow
import org.ratecue.remote.core.TransportAction
import org.ratecue.remote.core.TypedCode
import org.ratecue.remote.core.UpNextLine
import org.ratecue.remote.core.UpNextListing
import org.ratecue.remote.core.UpNextPage
import org.ratecue.remote.core.UpNextPart
import org.ratecue.remote.core.UpNextRow
import org.ratecue.remote.core.UpNextWatch
import org.ratecue.remote.core.Wire
import org.ratecue.remote.core.positionAt
import org.ratecue.remote.standin.MadeUpWords
import org.ratecue.remote.standin.Shelf
import org.ratecue.remote.standin.StandInHelper
import org.ratecue.remote.standin.World
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.math.log10
import kotlin.math.roundToInt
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
        // These tests ask faster than a handset does. The one that tries the most a connection may send sets it back.
        helper.mostRequests = 10_000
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
        val line = HelperLine({ to }, timer::run, timer::tick)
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
        private val line = HelperLine({ to }, timer::run, timer::tick)
        private val session = Session(line, timer, "0.1.0 (test)", this)

        @Volatile
        var link: Link = Link.Idle

        @Volatile
        var state: RemoteState? = null
        val links = java.util.concurrent.CopyOnWriteArrayList<Link>()

        /** Every state that came, for one that may be gone again before it is looked for. */
        val states = java.util.concurrent.CopyOnWriteArrayList<RemoteState>()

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
            state?.let(states::add)
        }

        override fun played(event: PlayEvent) {
            plays.add(event)
        }

        fun start(token: String) = timer.run { session.start(token) }

        fun moveTo(endpoint: Endpoint?) = timer.ask { to = endpoint }

        /** Asks from the timer's own thread, on which the answer comes too. */
        fun request(request: Request, answered: (Outcome) -> Unit) = session.request(request, answered)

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
        fun play(item: ItemReference, shuffled: Boolean = false): List<PlayEvent> {
            val id = choose(item, shuffled)
            await("the play sequence should have ended") { plays.any { it.request == id && it.ends } }
            return plays.filter { it.request == id }
        }

        /**
         * Chooses something to play, and gives back the request's id once the helper has accepted
         * it. `shuffled` asks for a playlist in an order Music makes up, with the request for that.
         */
        fun choose(item: ItemReference, shuffled: Boolean = false): Int {
            val outcomes = ArrayBlockingQueue<Outcome>(1)
            val id = timer.ask { session.request(if (shuffled) Request.PlayShuffled(item) else Request.Play(item)) { outcomes.put(it) } }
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

    /**
     * What the helper says waits here for its turn, as in an app that was just opened and draws its
     * first page. The track is where the music is all the same.
     */
    @Test
    fun aSessionWithItsHandsFullHasTheTrackWhereItIs() {
        val helper = helper()
        val token = token(helper)
        helper.change { transport("play", null) }
        val timer = SerialTimer()
        val line = HelperLine({ endpoint(helper) }, { hear -> timer.run { Thread.sleep(300).also { hear() } } }, timer::tick)
        val states = ArrayBlockingQueue<RemoteState>(1)
        val session = Session(line, timer, "0.1.0 (test)", object : Session.Listener {
            override fun linkChanged(link: Link) = Unit

            override fun stateChanged(state: RemoteState?) {
                state?.let(states::offer)
            }
        })
        try {
            timer.run { session.start(token) }
            val state = states.poll(15, TimeUnit.SECONDS) ?: fail("No state came.")
            assertEquals(Player.Playing, state.music.player)
            val track = assertNotNull(state.track)
            val (shown, real) = timer.ask {
                val real = track.position!! + (System.currentTimeMillis() - track.positionAtMillis!!) / 1_000.0
                state.positionAt(timer.tick(), session.clock) to real
            }
            assertEquals(real, assertNotNull(shown), 0.15)
        } finally {
            timer.ask {
                session.stop()
                line.shutDown()
            }
            timer.shutDown()
        }
    }

    @Test
    fun aRemoteTheHelperHasNoRoomForGoesOnTryingUntilThereIsSome() {
        val helper = helper()
        val first = connected(helper, "First remote")
        val second = Remote(endpoint(helper))
        val token = token(helper, "Second remote")
        helper.mostConnections = 1

        // The helper closes the connection and says nothing, so the remote cannot know why. It does not take it for its removal.
        second.start(token)
        second.await("the second remote should have been turned away twice") { (second.link as? Link.Looking)?.let { it.failures >= 2 } == true }
        assertIs<Link.Connected>(first.link)

        helper.mostConnections = StandInHelper.MOST_CONNECTIONS
        second.awaitConnected()
        assertIs<Link.Connected>(first.link)
    }

    @Test
    fun aHelperWhoseBuildDoesNotSayItsCommitIsConnectedToAllTheSame() {
        val helper = helper()
        helper.commit = null
        val remote = connected(helper)

        assertEquals(Link.Connected(StandInHelper.VERSION), remote.link)
        assertNull((remote.link as Link.Connected).helperCommit)
        assertNotNull(remote.state)
    }

    @Test
    fun aPairedHandsetSaysHelloAndIsGivenTheState() {
        val helper = helper()
        val remote = connected(helper, "Living room remote")

        assertEquals(Link.Connected(StandInHelper.VERSION, StandInHelper.COMMIT), remote.link)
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
        assertEquals(RemoteState.Device(96_000, 24, switching = true, DeviceMatch.Matches, "Device matches the track format"), playing.device)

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
    fun theFarEndOfTheBarGoesOnToTheNextTrackAndEndsTheMusicAfterTheLast() {
        val helper = helper()
        val remote = connected(helper)
        val titles = helper.change { songs.map { it.title } }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.music?.player == Player.Playing }

        // The bar let go at its far end, as the app does it: the track's whole length is asked for.
        val watch = SeekWatch()
        fun letGoAtTheEnd(): Double {
            val track = assertNotNull(remote.state?.track)
            val end = assertNotNull(track.duration)
            val turn = watch.letGo(end, track.artwork, 0)
            watch.answered(turn, remote.ask(Request.Seek(end)) is Outcome.Done, 0)
            return end
        }

        assertEquals("Take Five", remote.state?.track?.title)
        val end = letGoAtTheEnd()
        remote.await("the next track should have begun") { remote.state?.track?.title == "Three to Get Ready" }
        assertEquals(Player.Playing, remote.state?.music?.player)
        // With no time gone by since the answer, the bar is at the new track's beginning all the same.
        val shown = assertNotNull(watch.shown(remote.position(), remote.state?.track?.artwork, 0))
        assertTrue(shown < 5.0, "The bar was let go at $end, and in the next track it is at $shown.")

        while (remote.state?.track?.title != titles.last()) {
            val before = remote.state?.track?.title
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            remote.await("the track after $before should be current") { remote.state?.track?.title != before }
        }
        letGoAtTheEnd()
        remote.await("the music should have ended") { remote.state?.track == null }
        assertEquals(Player.Stopped, remote.state?.music?.player)
        assertNull(watch.shown(remote.position(), remote.state?.track?.artwork, 0), "With no track there is no place to show.")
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
        assertEquals(listOf("Kind of Blue" to 5, "Bitches Brew" to 206), albums.map { it.title to it.trackCount })
        assertTrue(albums.all { it.kind == EntryKind.Album && it.artist == "Miles Davis" })

        assertEquals(listOf("Desafinado"), remote.search("JOAO desafinado").map { it.title }, "Case and accents are nothing to a search.")
        assertEquals(emptyList(), remote.search("nothing of the kind"))
        assertFalse(remote.search("doralice").single().streamable)
        assertEquals(3, remote.search("blue", limit = 3).size)
        assertTrue(remote.search("blue").size > 3)

        // A helper built before Dec 24, 2026 searches the library for songs alone, finds no artists, and lists no artist's albums.
        helper.knowsArtists = false
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.Search("blue", SearchScope.Library, SearchKind.Albums)))
        assertEquals(Errors.BAD_REQUEST, refused.error.code)
        assertEquals("The library is searched for songs.", refused.error.message)
        val noArtists = assertIs<Outcome.Refused>(remote.ask(Request.Search("miles", SearchScope.Catalog, SearchKind.Artists)))
        assertTrue(noArtists.error.badRequest)
        assertFalse(noArtists.error.unknownRequest)
        assertEquals("search needs a scope of catalog or library and a kind of songs or albums.", noArtists.error.message)
        val anArtist = ItemReference(kotlinx.serialization.json.JsonObject(mapOf(
            "source" to kotlinx.serialization.json.JsonPrimitive("catalogArtist"), "artistId" to kotlinx.serialization.json.JsonPrimitive(20_425_617),
        )))
        val noRequest = assertIs<Outcome.Refused>(remote.ask(Request.Artist(anArtist)))
        assertTrue(noRequest.error.unknownRequest)
        assertEquals(Says.ARTIST_OLDER_HELPER, Says.unlistedArtist(noRequest.error))
        assertEquals(emptyList(), remote.library(LibraryList.Artists).letters, "And its lists say where no letter begins.")
    }

    @Test
    fun artistsAreFoundAndAnArtistIsListedWithItsAlbums() {
        val helper = helper()
        val remote = connected(helper)

        val miles = remote.search("miles", kind = SearchKind.Artists).single()
        assertEquals(EntryKind.Artist, miles.kind)
        assertEquals(listOf("Miles Davis", "", "Jazz"), listOf(miles.title, miles.artist, miles.genre))
        assertEquals("Jazz", Says.under(miles))
        assertTrue(miles.opens)
        assertEquals(emptyList(), remote.search("nothing of the kind", kind = SearchKind.Artists))
        assertEquals(listOf("Stan Getz & João Gilberto"), remote.search("JOAO", kind = SearchKind.Artists).map { it.title })

        val listing = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artist(miles.item))).reply.artist)
        assertEquals("Miles Davis", listing.title)
        assertEquals(miles.item, listing.item)
        assertEquals(listOf("Kind of Blue", "Bitches Brew"), listing.albums.map { it.title })
        // Each album is as a search for albums gives it, and the same request opens it.
        assertEquals(remote.search("miles davis", kind = SearchKind.Albums), listing.albums)
        val album = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(listing.albums.first().item))).reply.album)
        assertEquals("Kind of Blue", album.title)

        // An artist is listed and not played.
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.Play(miles.item))).error.code)
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(miles.item))).error.code)
        // One the service does not have is refused in the helper's words.
        val unknown = ItemReference(kotlinx.serialization.json.JsonObject(mapOf(
            "source" to kotlinx.serialization.json.JsonPrimitive("catalogArtist"), "artistId" to kotlinx.serialization.json.JsonPrimitive(7),
        )))
        val none = assertIs<Outcome.Refused>(remote.ask(Request.Artist(unknown)))
        assertEquals(listOf(Errors.BAD_REQUEST, "Apple Music has no such artist."), listOf(none.error.code, none.error.message))
        assertFalse(none.error.unknownRequest)
    }

    /**
     * Apple's public search leaves out every explicit song and album, and has the clean edition
     * where there is one. A helper that looks for the originals by themselves has them too.
     */
    @Test
    fun theOriginalIsFoundWhereAppleMusicHasASongInTwoEditions() {
        val helper = helper()
        val remote = connected(helper)
        fun songs(text: String) = assertIs<Outcome.Done>(remote.ask(Request.Search(text, SearchScope.Catalog, SearchKind.Songs, 25))).reply

        // The original is where the clean one was found, and the clean one is still there, at the end.
        assertEquals(listOf(Edition.Explicit, Edition.Clean), remote.search("say it plain").map { it.edition })
        assertEquals(listOf("Say It Plain", "Kettle Song", "No Manners", "Last Orders", "Kettle Song", "Say It Plain", "No Manners"), remote.search("plain spoken").map { it.title })
        // A song that has no explicit words is marked in neither, and one that has no clean edition is found as well.
        assertEquals(listOf(null, null), remote.search("kettle song").map { it.edition })
        assertEquals(listOf(Edition.Explicit, Edition.Explicit), remote.search("rude awakening").map { it.edition })
        assertTrue(songs("rude awakening").originals)

        // Two albums of one name are told apart by it, in a search and in the list of the artist's albums.
        val albums = remote.search("plain spoken", kind = SearchKind.Albums)
        assertEquals(listOf(Edition.Explicit to 4, Edition.Clean to 3), albums.map { it.edition to it.trackCount })
        val artist = remote.search("tin lanterns", kind = SearchKind.Artists).single()
        fun listed() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artist(artist.item))).reply.artist).albums
        // The artist has a single too, which is marked in neither.
        assertEquals(listOf("Slow Tide - Single" to null, "Plain Spoken" to Edition.Explicit, "Plain Spoken" to Edition.Clean), listed().map { it.title to it.edition })
        assertEquals(albums, listed().drop(1))
        for (album in albums) {
            val listing = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(album.item))).reply.album)
            assertEquals(album.edition, listing.edition)
            assertEquals(setOf(album.edition, null), listing.tracks.map { it.edition }.toSet())
        }

        // Where it could not look for them just then, it does not say so of the search, and says when to ask again. What is clean is still marked.
        helper.findsOriginals = false
        assertEquals(listOf(Edition.Clean), remote.search("say it plain").map { it.edition })
        assertEquals(listOf(emptyList<Entry>(), false, 3), songs("rude awakening").let { listOf(it.results, it.originals, it.retryAfter) })
        // Artists are found with them or without.
        val artists = assertIs<Outcome.Done>(remote.ask(Request.Search("tin lanterns", SearchScope.Catalog, SearchKind.Artists, 25))).reply
        assertEquals(false to null, artists.originals to artists.retryAfter)

        // A helper up to 0.3.13 does not look for them, and says of nothing which edition it is.
        helper.answerAs(StandInHelper.Built.Opens)
        assertEquals(listOf("Say It Plain" to null), remote.search("say it plain").map { it.title to it.edition })
        assertEquals(listOf(emptyList<Entry>(), false, null), songs("rude awakening").let { listOf(it.results, it.originals, it.retryAfter) })
        assertEquals(listOf<Edition?>(null, null, null), listed().map { it.edition })
    }

    /** The artists' lists may be late. The app sends the same search once more by itself, at the time the answer gives. */
    @Test
    fun aSearchThatLackedTheOriginalsHasThemTheNextTime() {
        val helper = helper()
        val remote = connected(helper)
        val shown = java.util.concurrent.LinkedBlockingQueue<Pair<Boolean, List<Edition?>>>()
        lateinit var finding: Finding
        finding = Finding(remote.timer) { asking ->
            remote.request(Request.Search(asking.query.text, asking.query.scope, asking.query.kind, 25)) { outcome ->
                val reply = (outcome as? Outcome.Done)?.reply
                finding.found(asking, reply?.results.orEmpty())
                reply?.retryAfter?.let { finding.lacks(asking, it) }
                shown.put(asking.byItself to finding.lines.orEmpty().map { it.edition })
            }
        }

        helper.originalsLate(1)
        remote.timer.run { finding.look(SearchWatch.Query("say it plain", SearchScope.Catalog, SearchKind.Songs), submitted = true) }
        assertEquals(false to listOf<Edition?>(Edition.Clean), shown.poll(10, TimeUnit.SECONDS))
        assertEquals(true to listOf<Edition?>(Edition.Explicit, Edition.Clean), shown.poll(10, TimeUnit.SECONDS))
        assertNull(shown.poll(1_500, TimeUnit.MILLISECONDS), "There is nothing more to ask for.")
    }

    @Test
    fun aLineOfTheCatalogNamesItsCoverAndTheCoverComesByThatName() {
        val helper = helper()
        val remote = connected(helper)

        val albums = remote.search("miles davis", kind = SearchKind.Albums)
        assertEquals(listOf("Kind of Blue", "Bitches Brew"), albums.map { it.title })
        val named = assertNotNull(albums[0].artwork)
        // A song has its album's name for the cover, and so have the album itself and every track it lists.
        assertEquals(named, remote.search("so what").first { it.album == "Kind of Blue" }.artwork)
        val listing = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(albums[0].item))).reply.album)
        assertEquals(named, listing.artwork)
        assertTrue(listing.tracks.isNotEmpty() && listing.tracks.all { it.artwork == named })
        // The albums an artist is listed with name theirs as a search does.
        val miles = remote.search("miles", kind = SearchKind.Artists).single()
        assertEquals(albums, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artist(miles.item))).reply.artist).albums)
        // An artist has none, and nothing of the library has.
        assertNull(miles.artwork)
        assertTrue(remote.search("blue", SearchScope.Library).all { it.artwork == null })
        assertTrue(remote.library(LibraryList.Albums).lines.all { it.artwork == null })

        // The cover comes by the name, which is not the playing track's: a JPEG, and a larger one when a larger one is asked for.
        assertNotEquals(named, remote.state?.track?.artwork)
        val small = assertIs<Outcome.Done>(remote.ask(Request.Artwork(named, CoverWatch.LINE))).reply
        assertEquals("image/jpeg", small.artworkMime)
        val bytes = java.util.Base64.getDecoder().decode(assertNotNull(small.artworkData))
        assertEquals(listOf(0xFF, 0xD8), bytes.take(2).map { it.toInt() and 0xFF })
        val large = java.util.Base64.getDecoder().decode(assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artwork(named, 600))).reply.artworkData))
        assertTrue(large.size > bytes.size)
        // It comes at the size it is asked for, up to the largest there is, and in one message however large it is.
        for ((asked, came) in listOf(CoverWatch.LINE to CoverWatch.LINE, 800 to 800, Wire.LARGEST_ARTWORK to 1200, 3000 to 1200)) {
            val picture = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artwork(named, asked))).reply.artworkData)
            val image = javax.imageio.ImageIO.read(java.util.Base64.getDecoder().decode(picture).inputStream())
            assertEquals(came to came, image.width to image.height, "$asked")
        }

        // The album the search service gave no cover for names none.
        assertNull(remote.search("getz", kind = SearchKind.Albums).single().artwork)
        // One whose cover the host does not give names it, and the asking is refused in the helper's words.
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.Artwork(assertNotNull(albums[1].artwork), CoverWatch.LINE)))
        assertEquals(listOf(Errors.BAD_REQUEST, "There is no picture for that."), listOf(refused.error.code, refused.error.message))
        // A name no album has is refused the same way.
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.Artwork("cover-7", CoverWatch.LINE))).error.code)

        // A helper built before the covers names none, and has no picture for such a name.
        helper.knowsCovers = false
        // Another word than before: the stand-in answers a search it has just made from what it found then.
        assertEquals(listOf(null), remote.search("kind of blue", kind = SearchKind.Albums).map { it.artwork })
        assertNull(assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(albums[0].item))).reply.album).artwork)
        assertIs<Outcome.Refused>(remote.ask(Request.Artwork(named, CoverWatch.LINE)))
    }

    @Test
    fun aConnectionThatSendsMoreThanFortyRequestsInTwoSecondsIsClosed() {
        val helper = helper()
        helper.mostRequests = StandInHelper.MOST_REQUESTS
        val remote = connected(helper)

        // Asked as fast as the answers come, which is what a list would do if it asked for all its covers at once.
        var asked = 0
        var ended: Outcome? = null
        while (ended == null && asked < 60) {
            val outcome = remote.ask(Request.State)
            asked += 1
            if (outcome !is Outcome.Done) ended = outcome
        }
        // Saying hello counted too, so the one too many comes a little before the forty-first of these.
        assertTrue(asked in 30..StandInHelper.MOST_REQUESTS + 1, "asked $asked")
        val refused = ended as? Outcome.Refused
        if (refused != null) assertEquals(Errors.BAD_REQUEST, refused.error.code) else assertIs<Outcome.Lost>(ended)
        // The connection was closed: the remote stopped being connected after it had been.
        val deadline = System.nanoTime() + 5_000_000_000
        while (System.nanoTime() < deadline && remote.links.dropWhile { it !is Link.Connected }.drop(1).isEmpty()) Thread.sleep(10)
        assertTrue(remote.links.dropWhile { it !is Link.Connected }.drop(1).isNotEmpty())
    }

    @Test
    fun theLibraryIsSearchedForAlbumsAndArtistsAndAListSaysWhereEachLetterBegins() {
        val helper = helper()
        val remote = connected(helper)

        // What is found is what the list of that kind gives, with the reference that opens it.
        val album = remote.search("of blue", SearchScope.Library, SearchKind.Albums).single()
        assertEquals(remote.library(LibraryList.Albums).lines.first { it.title == "Kind of Blue" }, album)
        assertEquals(album.trackCount, remote.library(LibraryList.Songs, within = album.item).total)
        val artist = remote.search("DAVIS", SearchScope.Library, SearchKind.Artists).single()
        assertEquals(remote.library(LibraryList.Artists).lines.first { it.title == "Miles Davis" }, artist)
        assertEquals(listOf(album), remote.library(LibraryList.Albums, within = artist.item).lines)
        assertEquals(emptyList(), remote.search("nothing of the kind", SearchScope.Library, SearchKind.Artists))
        // A song's title is not an album's: the words are looked for in the album's title alone.
        assertEquals(emptyList(), remote.search("blue in green", SearchScope.Library, SearchKind.Albums))
        // The songs of one album are in the album's order, and have no letters.
        assertEquals(emptyList(), remote.library(LibraryList.Songs, within = album.item).letters)

        // The letter a line stands under: the first of its name without a leading article, with its accent set aside.
        fun letterOf(title: String): String {
            val plain = title.trim().replace(Regex("^(the|an|a) ", RegexOption.IGNORE_CASE), "")
            val first = java.text.Normalizer.normalize(plain, java.text.Normalizer.Form.NFD).firstOrNull()?.uppercaseChar()
            return if (first != null && first in 'A'..'Z') first.toString() else "#"
        }
        // A reading asked for afresh within five seconds of the last is answered from that one, so the wait is taken away.
        helper.freshAfter = -1
        helper.largeLibrary(true)
        for (list in listOf(LibraryList.Songs, LibraryList.Artists)) {
            val top = remote.library(list, fresh = true)
            val letters = top.letters
            assertTrue(letters.size > 4, "$list: ${letters.map { it.letter }}")
            assertEquals(0, letters.first().offset)
            assertEquals(letters.map { it.offset }.sorted().distinct(), letters.map { it.offset })
            for (letter in letters) {
                // The page at a letter's place begins with a line under that letter, and the line before it is under another.
                val at = remote.library(list, offset = maxOf(0, letter.offset - 1), limit = 2)
                val first = at.lines[if (letter.offset == 0) 0 else 1]
                assertEquals(letter.letter, letterOf(first.title), "$list at ${letter.offset}: ${first.title}")
                if (letter.offset > 0) {
                    assertNotEquals(letter.letter, letterOf(at.lines[0].title), "$list before ${letter.offset}")
                    // The page asked for here begins one line before the letter, so it is the first page when the letter is at 1.
                    if (letter.offset > 1) assertEquals(emptyList(), at.letters, "Only the first page says where the letters begin.")
                }
            }
        }
        // An accent is nothing to the letter, and an article is passed over.
        val songs = remote.library(LibraryList.Songs).letters
        val etudes = remote.library(LibraryList.Songs, offset = songs.first { it.letter == "E" }.offset, limit = 1).lines.single()
        assertTrue(etudes.title.startsWith("Étude"), etudes.title)
        val artists = remote.library(LibraryList.Artists)
        fun begins(letter: String) = artists.letters.first { it.letter == letter }.offset
        val amber = artists.lines.indexOfFirst { it.title == "The Amber Quartet" }
        assertTrue(amber in begins("A") until begins("B"), "The Amber Quartet is line $amber, and B begins at ${begins("B")}.")
    }

    @Test
    fun theLibraryIsSearchedInWhatWasLastReadOfIt() {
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

        // What was read within the minute is searched with Music gone, as the lists come from it. After that Music has to be there to be read.
        helper.change { quitMusic() }
        assertEquals(found, remote.search("blue in green", SearchScope.Library).single())
        helper.listsKeptFor = -1
        for (kind in listOf(SearchKind.Songs, SearchKind.Albums, SearchKind.Artists)) {
            val refused = assertIs<Outcome.Refused>(remote.ask(Request.Search("blue", SearchScope.Library, kind)))
            assertEquals(Errors.MUSIC_NOT_RUNNING, refused.error.code, "$kind")
        }
        assertTrue(remote.search("blue").isNotEmpty(), "The catalog is searched without Music.")
    }

    @Test
    fun aSongOfTheLibraryIsFoundByAllThatNamesIt() {
        val helper = helper()
        val remote = connected(helper)
        fun found(text: String, kind: SearchKind = SearchKind.Songs) = remote.search(text, SearchScope.Library, kind).map { it.title }

        // Those that have it in the title, and after them the rest of the album that has it in its own, each part in the list's order.
        assertEquals(listOf("All Blues", "Blue in Green", "Blue Rondo à la Turk", "Flamenco Sketches", "Freddie Freeloader", "So What"), found("blue"))
        // One word may be the title's and the next the composer's, the genre's or the artist's, in any order.
        assertEquals(listOf("Take Five"), found("desmond"))
        assertEquals(listOf("Take Five"), found("jazz take"))
        assertEquals(listOf("First Light"), found("friends light"))
        assertEquals(listOf("Blue Rondo à la Turk"), found(" TURK  a la "))
        // With the apostrophe Music has, with the round one a keyboard makes by itself, and with none.
        for (text in listOf("kathy's waltz", "kathy\u2019s waltz", "kathys waltz")) assertEquals(listOf("Kathy's Waltz"), found(text), text)
        assertEquals(emptyList(), found("blue nowhere"))

        // An album and an artist are found by the words of their own names alone, in any order too.
        assertEquals(listOf("Kind of Blue"), found("blue kind", SearchKind.Albums))
        assertEquals(listOf("Getz/Gilberto"), found("getzgilberto", SearchKind.Albums))
        assertEquals(emptyList(), found("davis", SearchKind.Albums))
        assertEquals(listOf("The Dave Brubeck Quartet"), found("quartet dave", SearchKind.Artists))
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

        // As the helpers up to 0.3.11 reach a track, and a later one where Music does not know it: one skip at a time.
        helper.goesStraight = false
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

    /** The tracks of one of the listener's playlists, by its place among them, as the helper lists them. */
    private fun Remote.tracksOf(place: Int): List<Entry> {
        val playlists = assertNotNull(assertIs<Outcome.Done>(ask(Request.Playlists)).reply.playlists)
        return assertNotNull(assertIs<Outcome.Done>(ask(Request.Playlist(playlists[place].item))).reply.playlist).page.lines
    }

    /** The tracks of an album of the catalog, found by its name. */
    private fun Remote.tracksOf(album: String): List<Entry> {
        val found = search(album, kind = SearchKind.Albums).single()
        return assertNotNull(assertIs<Outcome.Done>(ask(Request.Album(found.item))).reply.album).tracks
    }

    @Test
    fun aTrackFarDownIsGoneToInOneStepAndWhatFollowsItIsLinedUp() {
        val helper = helper()
        val remote = connected(helper)
        /** Chooses the track, sees it play, and gives the stages that were told of. */
        fun chosen(line: Entry): List<PlayStage> {
            val stages = remote.play(line.item).map { it.stage }
            remote.await("${line.title} should be playing") { remote.state?.track?.title == line.title && remote.state?.music?.player == Player.Playing }
            return stages
        }
        fun following() = remote.upNext().lines.map { it.title }

        // No skip is told of, however far down the album the track is.
        val album = remote.tracksOf("time out")
        for (place in listOf(2, 6)) {
            assertEquals(listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Playing), chosen(album[place]))
            assertEquals(album.drop(place + 1).map { it.title }, following())
        }
        // The second track is one command away either way, and is skipped to.
        assertEquals(listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Skipping, PlayStage.Playing), chosen(album[1]))

        // A playlist goes on after the track that was chosen.
        val evening = remote.tracksOf(0)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), chosen(evening[4]))
        assertEquals(evening.drop(5).map { it.title }, following())
        // Its places are counted without the tracks Music goes past: the second and the third of this one.
        val quay = remote.tracksOf(5)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), chosen(quay[3]))
        assertEquals(listOf(quay[4].title), following())
        // One it goes past plays all the same when it is chosen, and by itself.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), chosen(quay[1]))
        assertEquals(emptyList(), following())
    }

    @Test
    fun whereMusicDoesNotKnowTheHelperAnAlbumIsSkippedThroughAndAPlaylistsTrackPlaysByItself() {
        val helper = helper()
        val remote = connected(helper)
        val album = remote.tracksOf("time out")
        val evening = remote.tracksOf(0)
        fun lined() = helper.change { songs.map { it.title } }
        fun noWay(told: String) {
            val stages = remote.play(album[2].item).map { it.stage }
            assertEquals(listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Skipping, PlayStage.Skipping, PlayStage.Playing), stages, told)
            assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(evening[2].item).map { it.stage }, told)
            assertEquals(listOf(evening[2].title), lined(), told)
            // Its first track plays the playlist on without any of this.
            assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(evening[0].item).map { it.stage }, told)
            assertEquals(evening.map { it.title }, lined(), told)
        }

        // Nobody has typed the passcode in Music yet.
        helper.upNext = StandInHelper.UpNext.Unpaired
        noWay("not paired")
        // A helper built before it could do this, whatever Music knows.
        helper.upNext = StandInHelper.UpNext.Music
        helper.answerAs(StandInHelper.Built.GoesBy)
        noWay("an older helper")
    }

    @Test
    fun whenMusicGoesToAnotherTrackTheAlbumIsBegunAgainAndThePlaylistsTrackPlaysByItself() {
        val helper = helper()
        val remote = connected(helper)
        val album = remote.tracksOf("time out")
        val evening = remote.tracksOf(0)
        helper.change { strays = true }

        // `opening` and `starting` come a second time, and then the skips.
        for (place in listOf(2, 6)) {
            val events = remote.play(album[place].item)
            assertEquals(
                listOf(PlayStage.Opening, PlayStage.Starting, PlayStage.Opening, PlayStage.Starting) + List(place) { PlayStage.Skipping } + PlayStage.Playing,
                events.map { it.stage },
            )
            assertEquals((2..place + 1).toList(), events.mapNotNull { it.track })
            remote.await("the chosen track should be playing") { remote.state?.track?.title == album[place].title }
        }

        // For a playlist nothing is told of it. The track that was not chosen does not go on.
        for (place in listOf(1, 11)) {
            assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(evening[place].item).map { it.stage })
            remote.await("the chosen track should be playing") { remote.state?.track?.title == evening[place].title }
            assertEquals(listOf(evening[place].title), helper.change { songs.map { it.title } })
        }
    }

    @Test
    fun ofSinglesOfOneNameTheOneThatPlaysIsMarked() {
        val helper = helper()
        val remote = connected(helper)

        // Three artists have a song of this name, each on a single of that name.
        val three = remote.search("slow tide")
        assertEquals(3, three.map { it.artist }.distinct().size)
        assertEquals(1, three.map { it.title to it.album }.distinct().size)
        assertTrue(three.none { it.isPlaying(remote.state?.track) })

        assertEquals(PlayStage.Playing, remote.play(three[1].item).last().stage)
        remote.await("the second single should be playing") { remote.state?.track?.artist == three[1].artist }
        assertEquals(listOf(false, true, false), three.map { it.isPlaying(remote.state?.track) })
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
            listOf(
                "Evening" to 12, "Sunday Morning" to 7, "From the Boathouse, Late in the Summer" to 2, "Not Yet Filled" to 0, "Twice Over" to 4,
                "Along the Quay" to 5, "Played This Week" to 7,
            ),
            playlists.map { it.title to it.trackCount },
        )
        // The six the listener fills by hand take a track, and the one Music fills by a rule does not.
        assertEquals(listOf(true, true, true, true, true, true, false), playlists.map { it.takesTracks })
        assertTrue(playlists.all { it.kind == EntryKind.Playlist && it.artist.isEmpty() })

        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[2].item).map { it.stage })
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == "Evening Rain" }
        assertEquals(false, remote.state?.track?.fromCatalog)

        // Music is asked before it is stopped. With nothing to play, the failure is the only event and what played goes on.
        val empty = remote.play(playlists[3].item).single()
        assertEquals(PlayStage.Failed, empty.stage)
        assertEquals(Errors.PLAY_FAILED, empty.reason)
        assertEquals("That playlist has no tracks to play.", empty.message)
        assertEquals("Evening Rain", remote.state?.track?.title)
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A track of the library is played by itself.
        val owned = remote.search("flamenco", SearchScope.Library).single()
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(owned.item).map { it.stage })
        remote.await("the library's track should be playing") { remote.state?.track?.title == "Flamenco Sketches" }
    }

    /** A page of one list of the library, as the helper answers it. */
    private fun Remote.library(list: LibraryList, within: ItemReference? = null, offset: Int = 0, limit: Int = 100, fresh: Boolean = false): ListPage {
        val library = assertNotNull(assertIs<Outcome.Done>(ask(Request.Library(list, within, offset, limit, fresh))).reply.library)
        assertEquals(list, library.list)
        return library.page
    }

    @Test
    fun theLibraryIsListedByArtistAlbumGenreAndComposer() {
        val helper = helper()
        val remote = connected(helper)

        // Without a leading "The", and the tracks Music has no artist for last, under no name.
        val artists = remote.library(LibraryList.Artists)
        assertEquals(
            listOf(
                "The Dave Brubeck Quartet" to 7, "The Harbor Trio" to 2, "Miles Davis" to 5, "Stan Getz & João Gilberto" to 7,
                "Various Artists" to 3, "" to 1,
            ),
            artists.lines.map { it.title to it.trackCount },
        )
        assertTrue(artists.lines.all { it.kind == EntryKind.Artist && it.albumCount == 1 && it.opens })
        assertEquals(listOf(6, 6, 0), listOf(artists.count, artists.total, artists.offset))
        val revision = assertNotNull(artists.revision)

        // An artist's reference, handed back, narrows any list to that artist.
        val miles = artists.lines[2]
        val album = remote.library(LibraryList.Albums, within = miles.item).lines.single()
        assertEquals(listOf("Kind of Blue", "Miles Davis"), listOf(album.title, album.artist))
        assertEquals(EntryKind.Album, album.kind)
        assertEquals(listOf(5, 1959), listOf(album.trackCount, album.year))
        val songs = remote.library(LibraryList.Songs, within = album.item)
        assertEquals(listOf("So What", "Freddie Freeloader", "Blue in Green", "All Blues", "Flamenco Sketches"), songs.lines.map { it.title })
        assertEquals((1..5).toList(), songs.lines.map { it.trackNumber }, "An album's songs are in the album's order, and say their numbers.")
        assertEquals(revision, songs.revision, "One reading of the library, one revision.")

        // A song of a list plays as a library search's result does: that track, directly.
        assertEquals("""{"source":"library","libraryId":"D1713CFD2CF13A31"}""", songs.lines[2].item.fields.toString())
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(songs.lines[2].item).map { it.stage })
        remote.await("the song should be playing") { remote.state?.track?.title == "Blue in Green" }
        assertEquals(false, remote.state?.track?.fromCatalog)

        // An album whose tracks are several artists' is one album, under the album's artist or under "Various Artists".
        val albums = remote.library(LibraryList.Albums)
        assertEquals(
            listOf(
                "Getz/Gilberto" to "Stan Getz & João Gilberto", "Kind of Blue" to "Miles Davis", "Live at the Boathouse" to "The Harbor Trio",
                "Songs from the Quay" to "Various Artists", "Time Out" to "The Dave Brubeck Quartet", "" to "",
            ),
            albums.lines.map { it.title to it.artist },
        )
        assertEquals(listOf(1964, 1959, 2019, 2022, 1959, null), albums.lines.map { it.year })
        val quay = remote.library(LibraryList.Songs, within = albums.lines[3].item)
        assertEquals(listOf("Marlow Street Band", "The Tin Lanterns", "Quay Lane Players"), quay.lines.map { it.artist })
        val boathouse = remote.library(LibraryList.Songs, within = albums.lines[2].item)
        assertEquals(listOf("The Harbor Trio", "The Harbor Trio and Friends"), boathouse.lines.map { it.artist })
        // The tracks with no album, which are those with no artist here.
        assertEquals(listOf("Rehearsal Take"), remote.library(LibraryList.Songs, within = albums.lines[5].item).lines.map { it.title })
        assertEquals(listOf("Rehearsal Take"), remote.library(LibraryList.Songs, within = artists.lines[5].item).lines.map { it.title })

        // Names that differ only in a capital are one name. A track with no genre is in none.
        val genres = remote.library(LibraryList.Genres)
        assertEquals(listOf(Triple("Bossa Nova", 7, 1), Triple("Folk", 3, 1), Triple("Jazz", 12, 2)), genres.lines.map { Triple(it.title, it.trackCount, it.albumCount) })
        assertTrue(genres.lines.all { it.kind == EntryKind.Genre })
        val composers = remote.library(LibraryList.Composers)
        assertEquals(listOf("Dave Brubeck" to 6, "Miles Davis" to 5, "Paul Desmond" to 1), composers.lines.map { it.title to it.trackCount })
        assertTrue(composers.lines.all { it.kind == EntryKind.Composer })

        // Narrowing goes on from where it was: the albums listed within a genre list only their songs of that genre.
        val jazz = genres.lines[2]
        val jazzAlbums = remote.library(LibraryList.Albums, within = jazz.item)
        assertEquals(listOf("Kind of Blue", "Time Out"), jazzAlbums.lines.map { it.title })
        assertEquals(listOf("The Dave Brubeck Quartet", "Miles Davis"), remote.library(LibraryList.Artists, within = jazz.item).lines.map { it.title })
        val desmond = remote.library(LibraryList.Albums, within = composers.lines[2].item).lines.single()
        assertEquals("Time Out" to 1, desmond.title to desmond.trackCount)
        assertEquals(listOf("Take Five"), remote.library(LibraryList.Songs, within = desmond.item).lines.map { it.title })

        // Every song once, by title, with a leading article passed over.
        val all = remote.library(LibraryList.Songs)
        assertEquals(25, all.total)
        assertEquals(25, all.lines.map { it.item }.distinct().size)
        assertEquals(listOf("All Blues", "Blue in Green", "Blue Rondo à la Turk", "Corcovado (Quiet Nights of Quiet Stars)"), all.lines.take(4).map { it.title })
        assertTrue(all.lines.indexOfFirst { it.title == "The Girl from Ipanema" } in all.lines.indexOfFirst { it.title == "Freddie Freeloader" }..all.lines.indexOfFirst { it.title == "Kathy's Waltz" })

        // A part of the library is listed, and not played. Music's scripting plays a track or a playlist.
        val notPlayed = assertIs<Outcome.Refused>(remote.ask(Request.Play(album.item)))
        assertEquals(Errors.BAD_REQUEST, notPlayed.error.code)
        assertFalse(notPlayed.error.unknownRequest)
        assertTrue(notPlayed.error.message.startsWith("An artist, an album, a genre or a composer of the library is listed and not played."))
        // A track is not a part of the library to list within.
        val notAPart = assertIs<Outcome.Refused>(remote.ask(Request.Library(LibraryList.Songs, within = songs.lines[0].item)))
        assertEquals(Errors.BAD_REQUEST, notAPart.error.code)
    }

    @Test
    fun aListComesAPageAtATimeAndSaysWhenTheLibraryWasReadAgain() {
        val helper = helper()
        val remote = connected(helper)

        val first = remote.library(LibraryList.Songs, limit = 10)
        assertEquals(listOf(10, 10, 25, 0), listOf(first.lines.size, first.count, first.total, first.offset))
        val second = remote.library(LibraryList.Songs, offset = 10, limit = 10)
        val third = remote.library(LibraryList.Songs, offset = 20, limit = 10)
        assertEquals(listOf(5, 25, 20), listOf(third.lines.size, third.total, third.offset))
        assertEquals(remote.library(LibraryList.Songs).lines, first.lines + second.lines + third.lines, "Three pages are every song once, in order.")
        assertEquals(setOf(first.revision), setOf(second.revision, third.revision))
        // Past the end there are no lines, and the offset is the end's.
        val past = remote.library(LibraryList.Songs, offset = 99, limit = 10)
        assertEquals(listOf(0, 25, 25), listOf(past.lines.size, past.total, past.offset))

        // A track is added in Music. What the helper read answers for a minute, and for five seconds when a fresh reading is asked for.
        helper.addToLibrary()
        assertEquals(25, remote.library(LibraryList.Songs).total)
        assertEquals(first.revision, remote.library(LibraryList.Songs, fresh = true).revision)
        helper.freshAfter = -1
        val fresh = remote.library(LibraryList.Songs, fresh = true)
        assertEquals(26, fresh.total)
        assertNotEquals(first.revision, fresh.revision, "Another library, another revision.")
        assertTrue(fresh.lines.any { it.title == "New Arrival No. 1" })
        // The page after the first of a list that was read again tells of another list than the one begun.
        assertEquals(fresh.revision, remote.library(LibraryList.Songs, offset = 10, limit = 10).revision)

        // 200 lines at most, whatever is asked for. The larger library is the one it began with and 720 tracks more.
        assertEquals(745, helper.largeLibrary(true))
        val large = remote.library(LibraryList.Songs, limit = 500, fresh = true)
        assertEquals(listOf(200, 745), listOf(large.count, large.total))
        assertEquals(36, remote.library(LibraryList.Artists).total)
        // A number counts as a number, the 2 before the 10, and an accent is nothing to the order.
        val amber = remote.library(LibraryList.Artists).lines.first { it.title == "Amber Assembly" }
        assertEquals(listOf("Volume 1", "Volume 2", "Volume 10"), remote.library(LibraryList.Albums, within = amber.item).lines.map { it.title })
        assertEquals(
            listOf("Aubade No. 1", "Aubade No. 2", "Aubade No. 10", "Étude No. 1"),
            remote.library(LibraryList.Songs, within = amber.item).lines.take(4).map { it.title },
        )
    }

    /** As the library of a listener of many years, which no list may be slow for. A letter far down it is one page away. */
    @Test
    fun inALibraryOfThirtyThousandSongsALetterIsOnePageAway() {
        val helper = helper()
        val remote = connected(helper)
        assertEquals(30_036, helper.largeLibrary(true, inAll = 30_036))
        val asked = ArrayList<ListWatch.Asking>()
        val watch = ListWatch { asked.add(it) }
        fun answer(): ListWatch.Then {
            val asking = asked.last()
            return watch.answered(asking, remote.library(LibraryList.Songs, offset = asking.offset, limit = asking.limit, fresh = asking.fresh))
        }

        watch.begin(fresh = true)
        assertEquals(ListWatch.Then.SHOWN, answer())
        assertEquals(30_036, watch.total)
        assertEquals(('A'..'Z').map { it.toString() }, watch.letters.map { it.letter }.filter { it != "#" })

        val far = watch.letters.first { it.letter == "W" }
        assertTrue(far.offset > 20_000, "W begins after ${far.offset} songs.")
        assertTrue(watch.to(far.offset))
        assertEquals(ListWatch.Then.SHOWN, answer())
        assertEquals(2, asked.size, "Nothing between the top and the letter is asked for.")
        assertEquals(Wire.PAGE, watch.lines.size)
        assertTrue(watch.lines.first().title.startsWith("W"), watch.lines.first().title)
    }

    @Test
    fun aPlaylistsTracksAreListedAndItIsPlayedFromOneOfThem() {
        val helper = helper()
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun listed(item: ItemReference, offset: Int = 0, limit: Int = 100) =
            assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(item, offset, limit))).reply.playlist)
        fun next() {
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }

        val evening = listed(playlists[0].item)
        assertEquals("Evening", evening.title)
        assertEquals(playlists[0].item, evening.item)
        assertEquals(listOf(12, 12, 12, 0), listOf(evening.page.lines.size, evening.page.count, evening.page.total, evening.page.offset))
        assertNull(evening.page.revision)
        assertEquals(listOf("So What", "Freddie Freeloader", "Blue in Green"), evening.page.lines.take(3).map { it.title })
        assertTrue(evening.page.lines.all { it.kind == EntryKind.Song && it.trackNumber == null })
        // A track's reference says its place in the playlist, counted from 1.
        assertEquals(
            """{"source":"playlistTrack","playlistId":"00000000000000AB","libraryId":"D1713CFD2CF13A31","index":3}""",
            evening.page.lines[2].item.fields.toString(),
        )
        val tail = listed(playlists[0].item, offset = 10, limit = 5).page
        assertEquals(listOf(2, 12, 10), listOf(tail.lines.size, tail.total, tail.offset))
        assertEquals(evening.page.lines.drop(10), tail.lines)

        // The playlist is played from the track, and goes on from there.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(evening.page.lines[2].item).map { it.stage })
        remote.await("the chosen track should be playing") { remote.state?.track?.title == "Blue in Green" }
        next()
        remote.await("the playlist should go on from there") { remote.state?.track?.title == "All Blues" }

        // One track twice: a place is not the same as a track. The playlist begins with this one, so
        // Music says the same of both places, and the helper plays the second by itself.
        val twice = listed(playlists[4].item).page.lines
        assertEquals(listOf("Evening Rain", "Ferry Song", "Evening Rain", "Rehearsal Take"), twice.map { it.title })
        assertNotEquals(twice[0].item, twice[2].item)
        remote.play(twice[2].item)
        remote.await("the second Evening Rain should be playing") { remote.state?.track?.title == "Evening Rain" }
        assertEquals(emptyList(), remote.upNext().lines)
        remote.play(twice[0].item)
        assertEquals(listOf("Ferry Song", "Evening Rain", "Rehearsal Take"), remote.upNext().lines.map { it.title })

        // A track no longer at its place is played from the first place it is at.
        fun at(item: ItemReference, vararg changed: kotlin.Pair<String, kotlinx.serialization.json.JsonElement>) =
            ItemReference(kotlinx.serialization.json.JsonObject(item.fields + changed))
        val moved = at(twice[1].item, "index" to kotlinx.serialization.json.JsonPrimitive(4))
        assertEquals(PlayStage.Playing, remote.play(moved).last().stage)
        remote.await("Ferry Song should be playing") { remote.state?.track?.title == "Ferry Song" }
        next()
        remote.await("from its own place in the playlist") { remote.state?.track?.title == "Evening Rain" }

        // One that has left the playlist is not played. Music is asked before it is stopped, and so goes on with what it had.
        val left = remote.play(at(twice[1].item, "libraryId" to kotlinx.serialization.json.JsonPrimitive("D1713CFD2CF13A31"))).single()
        assertEquals(PlayStage.Failed, left.stage)
        assertEquals(Errors.PLAY_FAILED, left.reason)
        assertEquals("Music no longer has what was chosen.", left.message)
        // The same for a playlist and for a track of the library that Music no longer has.
        val noPlaylist = remote.play(at(playlists[0].item, "playlistId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FF"))).single()
        assertEquals("Music no longer has what was chosen.", noPlaylist.message)
        val owned = remote.search("flamenco", SearchScope.Library).single()
        val noTrack = remote.play(at(owned.item, "libraryId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FE"))).single()
        assertEquals(listOf(PlayStage.Failed, Errors.PLAY_FAILED, "Music no longer has what was chosen."), listOf(noTrack.stage, noTrack.reason, noTrack.message))
        assertEquals("Evening Rain", remote.state?.track?.title)
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A place is part of the reference.
        val placeless = ItemReference(kotlinx.serialization.json.JsonObject(twice[1].item.fields - "index"))
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.Play(placeless))).error.code)

        val notAPlaylist = assertIs<Outcome.Refused>(remote.ask(Request.Playlist(remote.search("time out", kind = SearchKind.Albums).single().item)))
        assertEquals("playlist needs the reference of a playlist.", notAPlaylist.error.message)
        val gone = assertIs<Outcome.Refused>(
            remote.ask(Request.Playlist(at(playlists[0].item, "playlistId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FF")))),
        )
        assertEquals(Errors.BAD_REQUEST, gone.error.code)
        assertEquals("Music has no playlist for that reference.", gone.error.message)
        assertFalse(gone.error.unknownRequest)
        // The playlist with nothing in it is listed as that.
        assertEquals(listOf(0, 0), listed(playlists[3].item).page.let { listOf(it.lines.size, it.total) })
    }

    @Test
    fun aTrackMusicGoesPastIsMarkedInEveryListAndOneWithNoFileIsRefusedInWords() {
        val helper = helper()
        val remote = connected(helper)
        val noFileWords = "Music has no file for that track, and does not play it. Nothing was sent to Music."
        fun next() {
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }

        // In a playlist: its second place is not ticked, and Music has no file for its third.
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val quay = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(playlists[5].item, 0, 100))).reply.playlist)
        assertEquals("Along the Quay", quay.title)
        val lines = quay.page.lines
        assertEquals(listOf("Ferry Song", "Night Crossing", "Low Water", "Evening Rain", "First Light"), lines.map { it.title })
        assertEquals(listOf(null, PassedOver.Unticked, PassedOver.NoFile, null, null), lines.map { it.passedOver })
        assertEquals(listOf(true, true, false, true, true), lines.map { it.playable })
        assertEquals(listOf(null, Says.UNTICKED, null, null, null), lines.map(Says::goesPast))
        assertEquals(Says.NO_FILE, Says.unplayable(lines[2]))

        // In a list of the library and in a search of it, the same two and no other.
        val songs = remote.library(LibraryList.Songs).lines
        assertEquals(
            mapOf("Night Crossing" to PassedOver.Unticked, "Low Water" to PassedOver.NoFile),
            songs.filter { it.passedOver != null }.associate { it.title to it.passedOver },
        )
        val found = remote.search("low water", SearchScope.Library).single()
        assertEquals(PassedOver.NoFile, found.passedOver)
        assertNull(remote.search("ferry song", SearchScope.Library).single().passedOver)
        // What is in no list of the listener's has no such mark.
        assertTrue(remote.search("blue").all { it.passedOver == null })

        // Played from its top, the playlist goes from its first place to its fourth.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[5].item).map { it.stage })
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == "Ferry Song" }
        next()
        remote.await("Music should go past the two it does not play") { remote.state?.track?.title == "Evening Rain" }

        // A track with no file is not sent to Music, to play or to play next. The failure is the only event, and what played goes on.
        for (item in listOf(lines[2].item, found.item)) {
            val refused = remote.play(item).single()
            assertEquals(listOf(PlayStage.Failed, Errors.PLAY_FAILED, noFileWords), listOf(refused.stage, refused.reason, refused.message))
            val notNext = assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(item))).error
            assertEquals(listOf(Errors.PLAY_FAILED, noFileWords), listOf(notNext.code, notNext.message))
            assertEquals(noFileWords, Says.notNext(notNext))
        }
        assertEquals("Evening Rain", remote.state?.track?.title)
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A track that is not ticked is sent like any other when it is chosen by itself, and can be put next.
        assertEquals(PlayStage.Playing, remote.play(lines[1].item).last().stage)
        remote.await("the chosen track should be playing") { remote.state?.track?.title == "Night Crossing" }
        next()
        remote.await("nothing follows a track that Music goes past in its playlist") { remote.state?.music?.player == Player.Stopped }
        assertEquals(PlayStage.Playing, remote.play(lines[3].item).last().stage)
        remote.await("the fourth place should be playing") { remote.state?.track?.title == "Evening Rain" }
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(lines[1].item)))
        next()
        remote.await("the track put next should be playing") { remote.state?.track?.title == "Night Crossing" }
    }

    @Test
    fun whileMusicDoesNotAnswerTheListsAreAsTheyWereLastRead() {
        val helper = helper()
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val nothingSent = "Music is not answering. Nothing was sent to it."

        // Nothing was read yet, and Music cannot be asked.
        helper.change { musicAnswers = false }
        for (request in listOf(Request.Library(LibraryList.Artists), Request.Playlist(playlists[0].item))) {
            val refused = assertIs<Outcome.Refused>(remote.ask(request))
            assertEquals(Errors.MUSIC_TIMEOUT, refused.error.code, "$request")
            assertEquals(nothingSent, refused.error.message)
            assertEquals(nothingSent, Says.unlisted(refused.error))
        }

        helper.change { musicAnswers = true }
        val artists = remote.library(LibraryList.Artists)
        assertIs<Outcome.Done>(remote.ask(Request.Playlist(playlists[0].item)))
        // What was read is older than the helper lets it answer for, and still answers while Music is silent.
        helper.listsKeptFor = -1
        helper.change { musicAnswers = false }
        assertEquals(artists, remote.library(LibraryList.Artists))
        assertEquals(6, remote.library(LibraryList.Albums).total, "Every list is made from the one reading.")
        assertEquals(12, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(playlists[0].item))).reply.playlist).page.total)
        // A playlist that was not read has nothing to answer from.
        assertEquals(Errors.MUSIC_TIMEOUT, assertIs<Outcome.Refused>(remote.ask(Request.Playlist(playlists[1].item))).error.code)

        // A Music that is not open is another matter: it is asked, and the helper says it is not there.
        helper.change { musicAnswers = true }
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, assertIs<Outcome.Refused>(remote.ask(Request.Library(LibraryList.Artists))).error.code)
    }

    @Test
    fun aHelperBuiltBeforeTheListsSaysItDoesNotKnowThem() {
        val helper = helper()
        val remote = connected(helper)
        helper.knowsTheLists = false
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)

        val library = assertIs<Outcome.Refused>(remote.ask(Request.Library(LibraryList.Artists)))
        assertEquals(Errors.BAD_REQUEST, library.error.code)
        assertEquals("The helper does not know the request \"library\".", library.error.message)
        assertTrue(library.error.unknownRequest)
        assertEquals(Says.OLDER_HELPER, Says.unlisted(library.error))
        assertTrue(assertIs<Outcome.Refused>(remote.ask(Request.Playlist(playlists[0].item))).error.unknownRequest)

        // What it had before, it still has: a playlist is played from its top.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[2].item).map { it.stage })
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == "Evening Rain" }
    }

    @Test
    fun aTrackIsPutAfterTheOneThatPlaysAndWhatWasLinedUpGoesOnAfterIt() {
        val helper = helper()
        val remote = connected(helper)
        fun next() {
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }
        fun putNext(item: ItemReference) {
            assertIs<Outcome.Done>(remote.ask(Request.PlayNext(item)))
        }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        // Music has an album lined up. What follows its third track is 44.1 kHz, and RateCue says so of the next track.
        remote.await("Music should be playing, with the next track told of") {
            remote.state?.track?.title == "Take Five" && remote.state?.music?.player == Player.Playing && remote.state?.next?.rateHz == 44_100
        }

        // A song of Apple Music, found by a search.
        putNext(remote.search("so what").single().item)
        remote.await("the next track should be the one put there") { remote.state?.next?.rateHz == 192_000 }
        assertEquals("Take Five", remote.state?.track?.title, "What plays goes on.")
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A song of the library, and then a track of a playlist, which is taken by itself.
        putNext(remote.search("ferry", SearchScope.Library).single().item)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val boathouse = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(playlists[2].item))).reply.playlist).page.lines
        putNext(boathouse[1].item)
        assertTrue(remote.plays.isEmpty(), "No play event tells of a track put next. The answer is the whole of it.")

        // Each went right after the playing track, so the last put there is the first to play.
        next()
        remote.await("the playlist's track should play") { remote.state?.track?.title == "First Light" }
        next()
        remote.await("and not the rest of its playlist, but the library's song") { remote.state?.track?.title == "Ferry Song" }
        assertEquals(false, remote.state?.track?.fromCatalog)
        next()
        remote.await("then the song of Apple Music") { remote.state?.track?.title == "So What" }
        assertEquals("Kind of Blue", remote.state?.track?.album)
        next()
        remote.await("and then the album Music was on goes on") { remote.state?.track?.title == "Three to Get Ready" }
        assertEquals("Time Out", remote.state?.track?.album)
    }

    @Test
    fun whatCannotBePutNextIsRefusedInWordsAndMusicIsLeftAsItWas() {
        val helper = helper()
        val remote = connected(helper)
        fun refused(item: ItemReference) = assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(item))).error
        fun at(item: ItemReference, vararg changed: kotlin.Pair<String, kotlinx.serialization.json.JsonElement>) =
            ItemReference(kotlinx.serialization.json.JsonObject(item.fields + changed))
        val takeFive = remote.search("take five").single()

        // One track is put there: not an album, not a playlist, and not a part of the library.
        val album = remote.search("kind of blue", kind = SearchKind.Albums).single()
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val artist = remote.library(LibraryList.Artists).lines.first()
        for (item in listOf(album.item, playlists[0].item, artist.item)) {
            val error = refused(item)
            assertEquals(Errors.BAD_REQUEST, error.code, "$item")
            assertEquals("playNext needs one track: a song from a result, or a track of an album or of a playlist.", error.message)
            assertFalse(error.unknownRequest, "The helper knows the request, and says what it needs.")
            assertEquals(error.message, Says.notNext(error))
        }

        val unstreamed = refused(remote.search("doralice").single().item)
        assertEquals(listOf(Errors.NOT_STREAMABLE, "Apple Music does not stream \"Doralice\"."), listOf(unstreamed.code, unstreamed.message))
        val owned = remote.search("flamenco", SearchScope.Library).single()
        val gone = refused(at(owned.item, "libraryId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FE")))
        assertEquals(listOf(Errors.PLAY_FAILED, "Music no longer has what was chosen."), listOf(gone.code, gone.message))

        // Paused on a track, Music has one to put it after. Stopped, it has none.
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(takeFive.item)))
        helper.change { stop() }
        val nothing = refused(takeFive.item)
        assertEquals(listOf(Errors.PLAY_FAILED, "Nothing is playing to put it after."), listOf(nothing.code, nothing.message))

        helper.change { musicAnswers = false }
        val silent = refused(takeFive.item)
        assertEquals(listOf(Errors.MUSIC_TIMEOUT, "Music is not answering. Nothing was sent to it."), listOf(silent.code, silent.message))
        helper.change { musicAnswers = true }
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, refused(takeFive.item).code)
        assertTrue(remote.plays.isEmpty())
    }

    @Test
    fun aTrackIsNotPutNextWhileAPlaySequenceIsUnderWayAndTheSequenceGoesOn() {
        val helper = helper()
        val remote = connected(helper)
        helper.pace = 400
        helper.goesStraight = false
        val last = remote.search("pick up sticks").single()
        val soWhat = remote.search("so what").single()

        val sequence = remote.choose(last.item)
        remote.await("the sequence should be skipping") { remote.plays.any { it.request == sequence && it.stage == PlayStage.Skipping } }
        // Put there between two skips, the track would be skipped to.
        val error = assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(soWhat.item))).error
        assertEquals(listOf(Errors.PLAY_FAILED, "Music is still starting what was chosen. Ask again when it plays."), listOf(error.code, error.message))
        helper.pace = 30
        remote.await("the sequence should have ended") { remote.plays.any { it.request == sequence && it.ends } }
        assertEquals(PlayStage.Playing, remote.plays.last { it.request == sequence }.stage)
        remote.await("the chosen track should be playing") { remote.state?.track?.title == "Pick Up Sticks" }

        // Once it plays, the track is taken.
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(soWhat.item)))
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("the track put next should play") { remote.state?.track?.title == "So What" }
    }

    @Test
    fun aTrackPutNextMayHaveThePictureOfWhatPlayedThenAndItsLinesCoverIsItsAlbums() {
        val helper = helper()
        val remote = connected(helper)
        fun picture(name: String): ByteArray =
            java.util.Base64.getDecoder().decode(assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Artwork(name, 300))).reply.artworkData))
        fun putNextAndGoOn(title: String, after: String): String {
            val line = remote.search(title).first { it.kind == EntryKind.Song }
            assertIs<Outcome.Done>(remote.ask(Request.PlayNext(line.item)))
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            // The track has a name of its own for its picture, another than the one before it had.
            remote.await("the track put next should play") { remote.state?.track?.let { it.title == line.title && it.artwork != null && it.artwork != after } == true }
            return assertNotNull(remote.state?.track?.artwork)
        }
        // Music as the Hi-Fi Mac's was on Dec 24, with a helper that has looked no album up.
        helper.change { carriesPictures = true }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.track?.title == "Take Five" && remote.state?.music?.player == Player.Playing }
        val first = assertNotNull(remote.state?.track?.artwork)
        val before = picture(first)

        // Under its own name the track put next has the picture of what played as it was put in.
        val line = remote.search("so what").single()
        val second = putNextAndGoOn("so what", after = first)
        assertTrue(picture(second).contentEquals(before))
        assertTrue(said.any { it == "A remote asked for the picture of \"So What\", and Music gave the one of \"Take Five\"." })

        // The cover its line named is its album's, and the track in the state has the line's words, by which the app finds that cover.
        val cover = assertNotNull(line.artwork)
        assertFalse(picture(cover).contentEquals(before))
        val chosen = ChosenCovers().also { it.chose(listOf(line)) }
        val playing = assertNotNull(remote.state?.track)
        assertEquals(cover, chosen.of(playing.title, playing.artist, playing.album))
        // A track nobody chose from a line here is asked about by its own name.
        assertNull(chosen.of("Take Five", "The Dave Brubeck Quartet", "Time Out"))

        // A Music that gives each track put next its own picture, as for a track whose album the helper looked up.
        helper.change { carriesPictures = false }
        val third = putNextAndGoOn("so what", after = second)
        assertFalse(picture(third).contentEquals(before))
    }

    private fun Remote.upNext(): UpNextListing = assertNotNull(assertIs<Outcome.Done>(ask(Request.UpNext)).reply.upNext)

    @Test
    fun upNextHasWhatFollowsTheTrackAndATrackThatWasPutNextStandsFirst() {
        val helper = helper()
        val remote = connected(helper)
        fun next() {
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.track?.title == "Take Five" }

        // The rest of the album Music was handed, in its order. Its lines have what a line can have.
        val before = remote.upNext()
        assertTrue(before.fromMusic)
        assertFalse(before.more)
        assertEquals(listOf("Three to Get Ready", "Kathy's Waltz"), before.lines.take(2).map { it.title })
        assertTrue(before.lines.all { it.part == UpNextPart.Follows })
        assertEquals("The Dave Brubeck Quartet — Time Out", Says.under(before.lines[0]))
        assertNotNull(before.lines[0].duration)
        assertNotNull(before.lines[0].artwork)

        // A song of Apple Music is put next: it stands first by the names its result had, and the rest is after it as it was.
        val soWhat = remote.search("so what").single()
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(soWhat.item)))
        val after = remote.upNext()
        assertEquals(1, after.place(soWhat.title, soWhat.artist))
        assertEquals(UpNextPart.PutNext, after.lines[0].part)
        assertEquals(before.lines, after.lines.drop(1))
        // Another put next goes before it, as Music's own Play Next has it.
        val ferry = remote.search("ferry", SearchScope.Library).single()
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(ferry.item)))
        val both = remote.upNext()
        assertEquals(listOf(1, 2), listOf(both.place(ferry.title, ferry.artist), both.place(soWhat.title, soWhat.artist)))
        // A track of the library names a cover as well. A helper built before that had no name for it.
        assertNotNull(both.lines[0].artwork)
        helper.namesEveryCover = false
        assertEquals(listOf(null, soWhat.artwork), remote.upNext().lines.take(2).map { it.artwork })
        helper.namesEveryCover = true

        // The first plays, and the list is what is left.
        next()
        remote.await("the track put next should be playing") { remote.state?.track?.title == ferry.title }
        assertEquals(after.lines, remote.upNext().lines)
        // At the album's last track nothing is left, until Music picks something by itself.
        repeat(after.lines.size) { next() }
        assertEquals(UpNextListing(emptyList()), remote.upNext())
        helper.change { autoplay = true }
        val picked = remote.upNext().lines
        assertTrue(picked.isNotEmpty() && picked.all { it.part == UpNextPart.Autoplay })
        next()
        remote.await("what Music picked should be playing") { remote.state?.track?.title == picked[0].title }
    }

    @Test
    fun aTrackThatWasPutNextIsLookedForUntilMusicsListHasIt() {
        val helper = helper()
        val remote = connected(helper)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.track?.title == "Take Five" }
        // Music goes on giving its old list for a moment, as the Hi-Fi Mac's session read from Music's log on Dec 25, 2026.
        helper.listLags = 600

        val answers = java.util.concurrent.CopyOnWriteArrayList<UpNextListing?>()
        val found = ArrayBlockingQueue<UpNextWatch.Found>(1)
        val soWhat = remote.search("so what").single()
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(soWhat.item)))
        remote.timer.run {
            lateinit var watch: UpNextWatch
            watch = UpNextWatch(
                remote.timer,
                busy = { false },
                send = { asking ->
                    remote.request(Request.UpNext) { outcome ->
                        answers.add((outcome as? Outcome.Done)?.reply?.upNext)
                        watch.answered(asking, outcome)
                    }
                },
                changed = {},
            )
            watch.connected()
            watch.state(assertNotNull(remote.state))
            watch.putNext(soWhat.title, soWhat.artist) { found.put(it) }
        }
        assertEquals(UpNextWatch.Found.At(1), found.poll(15, TimeUnit.SECONDS))
        assertEquals(listOf(null, 1), answers.map { it?.place(soWhat.title, soWhat.artist) }, "The first answer had not the track yet.")
    }

    @Test
    fun upNextMayBeTheHelpersOwnAccountOrNotToBeHadAtAll() {
        val helper = helper()
        val remote = connected(helper)
        helper.change { autoplay = true }
        helper.upNext = StandInHelper.UpNext.Account
        val account = remote.upNext()
        assertFalse(account.fromMusic)
        assertTrue(account.lines.none { it.part == UpNextPart.Autoplay }, "The helper does not know what Music picks.")
        assertEquals(UpNextRow.Note(Says.HELPERS_ACCOUNT), UpNextPage.rows(account).first())

        helper.upNext = StandInHelper.UpNext.Refused
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.UpNext)).error
        assertEquals(Errors.UP_NEXT_UNAVAILABLE, refused.code)
        assertEquals("Music did not say what plays next.", refused.message)

        // With Music closed there is nothing to ask, and with no helper that knows the request nothing to show.
        helper.upNext = StandInHelper.UpNext.Music
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, assertIs<Outcome.Refused>(remote.ask(Request.UpNext)).error.code)
        helper.knowsUpNext = false
        val older = assertIs<Outcome.Refused>(remote.ask(Request.UpNext)).error
        assertTrue(older.unknownRequest)
        assertEquals("The helper does not know the request \"upNext\".", older.message)
    }

    @Test
    fun aPasscodeTypedInMusicBringsTheListAndAWrongOneDoesNot() {
        val helper = helper()
        helper.upNext = StandInHelper.UpNext.Unpaired
        val remote = connected(helper)
        val shown = java.util.concurrent.CopyOnWriteArrayList<PasscodeWatch.Shown>()
        val taken = java.util.concurrent.atomic.AtomicInteger()
        lateinit var watch: PasscodeWatch
        remote.timer.ask {
            watch = PasscodeWatch(
                remote.timer,
                send = { asking -> remote.request(Request.MusicPairing(asking.open)) { watch.answered(asking, it) } },
                changed = { shown.add(watch.shown) },
                taken = { taken.incrementAndGet() },
            )
            watch.connected()
            watch.seen(this)
        }
        /** The digits on the screen, once others than `but` are there. */
        fun digits(but: String? = null): String {
            fun now() = (shown.lastOrNull() as? PasscodeWatch.Shown.Digits)?.digits
            remote.await("the digits should be there") { now() != null && now() != but }
            return assertNotNull(now())
        }
        fun wrong(digits: String) = if (digits == "0000") "0001" else "0000"

        // Music does not know the helper, and says so by a code of its own. Nothing waits for a passcode yet.
        assertEquals(Errors.MUSIC_NOT_PAIRED, assertIs<Outcome.Refused>(remote.ask(Request.UpNext)).error.code)
        assertEquals(Passcode(open = false), assertIs<Outcome.Done>(remote.ask(Request.MusicPairing())).reply.passcode)
        assertFalse(helper.typePasscode("0000"))

        remote.timer.ask { watch.begin() }
        val first = digits()
        assertTrue(first.length == 4 && first.all { it in '0'..'9' })
        // Another remote that asks for them has the same ones.
        assertEquals(first, assertIs<Outcome.Done>(remote.ask(Request.MusicPairing(open = true))).reply.passcode?.digits)

        // Typed wrong five times they count no more, and Music does not have the helper from them.
        repeat(StandInHelper.MOST_WRONG_TRIES) { assertFalse(helper.typePasscode(wrong(first))) }
        assertFalse(helper.typePasscode(first))
        remote.await("the digits should have run out") { shown.last() == PasscodeWatch.Shown.RanOut }
        assertEquals(Errors.MUSIC_NOT_PAIRED, assertIs<Outcome.Refused>(remote.ask(Request.UpNext)).error.code)

        // To put the list away ends nothing. A remote can have the helper wait no more, and then these have run out here too.
        remote.timer.ask { watch.begin() }
        val second = digits()
        remote.timer.ask { watch.putAway() }
        assertEquals(second, assertIs<Outcome.Done>(remote.ask(Request.MusicPairing())).reply.passcode?.digits)
        assertEquals(Passcode(open = false), assertIs<Outcome.Done>(remote.ask(Request.MusicPairing(open = false))).reply.passcode)
        assertFalse(helper.typePasscode(second))
        remote.await("the digits should have run out") { shown.last() == PasscodeWatch.Shown.RanOut }

        // Typed right with the list put away, Music has the helper, and says what plays next.
        remote.timer.ask { watch.begin() }
        val third = digits()
        remote.timer.ask { watch.putAway() }
        assertTrue(helper.typePasscode(third))
        remote.await("Music should have taken the helper") { taken.get() == 1 }
        assertEquals(PasscodeWatch.Shown.None, remote.timer.ask { watch.shown })
        assertTrue(remote.upNext().lines.isNotEmpty())
        assertEquals(Passcode(open = false, added = true), assertIs<Outcome.Done>(remote.ask(Request.MusicPairing())).reply.passcode)

        // One nobody types ends when its time is up.
        helper.passcodeLasts = 300
        assertTrue(assertIs<Outcome.Done>(remote.ask(Request.MusicPairing(open = true))).reply.passcode?.open == true)
        Thread.sleep(400)
        assertEquals(Passcode(open = false), assertIs<Outcome.Done>(remote.ask(Request.MusicPairing())).reply.passcode)
    }

    @Test
    fun upNextIsCutAtFiftyLinesAndSaysThatThereAreMore() {
        val helper = helper()
        val remote = connected(helper)
        helper.largeLibrary(true)
        val tracks = helper.change { handOver(World.lined(Shelf.large())) }.let { remote }
        assertIs<Outcome.Done>(tracks.ask(Request.Transport(TransportAction.Play)))
        val long = remote.upNext()
        assertEquals(UpNextListing.MOST, long.lines.size)
        assertTrue(long.more)
        assertEquals(UpNextRow.Last(Says.MORE_UP_NEXT), UpNextPage.rows(long).last())
    }

    @Test
    fun everyLineOfUpNextNamesACoverAndTheHelperLooksForItWhenItIsAskedFor() {
        val helper = helper()
        helper.coverTakes = 0L
        val remote = connected(helper)
        fun ask(name: String?) = remote.ask(Request.Artwork(assertNotNull(name), CoverWatch.LINE))
        fun came(outcome: Outcome) = CoverWatch.came(outcome, (outcome as? Outcome.Done)?.reply?.artworkData != null)
        fun looked() = said.count { it.startsWith("Looked for the cover of") }

        // Tracks of Apple Music, each of another album, as of a station. Every line names a cover of its own, and giving the list looks for none.
        helper.change { handOver(World.lined(Shelf.mixed(), fromCatalog = true)) }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        val lines = remote.upNext().lines
        assertEquals(UpNextListing.MOST, lines.size)
        assertEquals(lines.size, lines.map { assertNotNull(it.artwork) }.toSet().size)
        assertTrue(lines.all { Regex("words-[0-9a-f]{16}").matches(it.artwork!!) })
        assertEquals(0, looked())

        // Twelve are looked for within a minute. The next is told how long to wait, and not that there is none.
        val most = StandInHelper.MOST_SEARCHES - StandInHelper.LEFT_TO_TYPING
        for (line in lines.take(most)) assertEquals(CoverWatch.Came.PICTURE, came(ask(line.artwork)))
        val putOff = ask(lines[most].artwork)
        assertEquals(CoverWatch.Came.LATER, came(putOff))
        assertTrue(assertNotNull(assertIs<Outcome.Refused>(putOff).error.retryAfter) in 50..60)
        // One that was found is given without another search, and there are searches left for whoever types.
        assertEquals(CoverWatch.Came.PICTURE, came(ask(lines[0].artwork)))
        assertEquals(most, looked())
        assertTrue(remote.search("blue").isNotEmpty())
    }

    @Test
    fun oneQuestionHasTheCoversOfAllTheLibrarysAlbumsInUpNext() {
        val helper = helper()
        helper.coverTakes = 0L
        val remote = connected(helper)
        fun hand(tracks: List<Shelf.Owned>): List<UpNextLine> {
            helper.change { handOver(World.lined(tracks)) }
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
            return remote.upNext().lines
        }
        fun ask(name: String?) = remote.ask(Request.Artwork(assertNotNull(name), CoverWatch.LINE))

        // Each line has the number of its album in Apple's store, which Music gives with a track of the library.
        val lines = hand(Shelf.mixed())
        assertEquals(UpNextListing.MOST, lines.size)
        assertEquals(lines.size, lines.map { assertNotNull(it.artwork) }.toSet().size)
        assertTrue(lines.all { Regex("cover-[0-9]+").matches(it.artwork!!) })
        for (line in lines) assertNotNull(assertIs<Outcome.Done>(ask(line.artwork)).reply.artworkData)
        assertEquals(1, said.count { it.startsWith("Looked for the cover") })

        // A helper that was started again gives it the same number, and has the picture for it.
        helper.answerAs(StandInHelper.Built.entries.last())
        assertIs<Outcome.Done>(ask(lines[0].artwork))

        // The tracks of a compilation have one cover, whoever they are by, and it is the album's in the catalog where that is there.
        assertEquals(1, hand(Shelf.library.filter { it.album == "Songs from the Quay" && it.passedOver == null } + Shelf.library.filter { it.album == "Songs from the Quay" }).map { it.artwork }.toSet().size)
        val blue = Shelf.catalog.first { it.title == "Kind of Blue" }
        assertEquals(setOf<String?>("cover-${blue.albumId}"), hand(Shelf.library.filter { it.album == blue.title }).map { it.artwork }.toSet())

        // What the listener recorded has no number there, and names no cover.
        assertTrue(hand(Shelf.library.filter { it.album == "Live at the Boathouse" }).all { it.artwork == null })

        // A helper built before that names none for a track of the library, and has no picture for such a number.
        helper.answerAs(StandInHelper.Built.Editions)
        assertTrue(hand(Shelf.mixed()).all { it.artwork == null })
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(ask(lines[0].artwork)).error.code)
    }

    @Test
    fun theLinesOfAnAlbumNameOneCoverAndOneThatNoCatalogHasIsRefused() {
        val helper = helper()
        helper.coverTakes = 0L
        val remote = connected(helper)
        fun ask(name: String?) = remote.ask(Request.Artwork(assertNotNull(name), CoverWatch.LINE))
        // The tracks of an album as a station would play them: Apple Music's, and of an album the helper never looked up.
        fun hand(tracks: List<Shelf.Owned>): List<UpNextLine> {
            helper.change { handOver(World.lined(tracks, fromCatalog = true)) }
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
            return remote.upNext().lines
        }
        fun looked() = said.count { it.startsWith("Looked for the cover of") }

        val whole = Shelf.large().take(8)
        val lines = hand(whole)
        assertTrue(lines.size > 1)
        val name = lines.map { assertNotNull(it.artwork) }.toSet().single()
        assertIs<Outcome.Done>(ask(name))

        // A helper that was started again gives the album the same name, and knows whose it is from Music's list.
        helper.answerAs(StandInHelper.Built.entries.last())
        assertIs<Outcome.Done>(ask(name))
        assertEquals(name, remote.upNext().lines[0].artwork)

        // The service does not have every album. The helper looks for one once, and has no picture then.
        val own = hand(Shelf.library.filter { it.album == "Live at the Boathouse" })
        val before = looked()
        repeat(2) {
            val refused = assertIs<Outcome.Refused>(ask(own[0].artwork))
            assertEquals(CoverWatch.Came.NONE, CoverWatch.came(refused, picture = false))
            assertEquals("There is no picture for that.", refused.error.message)
        }
        assertEquals(before + 1, looked())

        // A helper built before that names none for such a track, and has no picture for such a name.
        helper.answerAs(StandInHelper.Built.Editions)
        assertTrue(hand(whole).all { it.artwork == null })
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(ask(name)).error.code)
    }

    @Test
    fun aHelperBuiltBeforePlayNextSaysItDoesNotKnowItAndPlaysNothing() {
        val helper = helper()
        val remote = connected(helper)
        helper.knowsPlayNext = false

        val error = assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(remote.search("so what").single().item))).error
        assertEquals(Errors.BAD_REQUEST, error.code)
        assertEquals("The helper does not know the request \"playNext\".", error.message)
        assertTrue(error.unknownRequest)
        assertEquals(Says.NEXT_OLDER_HELPER, Says.notNext(error))
        // The track did not play at once in what plays' place, as it would have had the request been a field of play.
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertTrue(remote.plays.isEmpty())
        // It has the library's lists, as the helper on the Hi-Fi Mac had on Dec 22.
        assertTrue(remote.library(LibraryList.Artists).lines.isNotEmpty())
    }

    @Test
    fun aPlaylistIsPlayedShuffledWithEveryTrackOfItInAnotherOrder() {
        val helper = helper()
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun next() {
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }
        fun listed(item: ItemReference) =
            assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(item))).reply.playlist).page.lines.map { it.title }

        // What the stand-in's Music has lined up, in order.
        fun lined() = helper.change { songs.map { it.title } }
        val own = listed(playlists[1].item)
        assertEquals(7, own.size)

        // Accepted at once, and told of in the events a play has.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[1].item, shuffled = true).map { it.stage })
        val mixed = lined()
        assertEquals(own.sorted(), mixed.sorted(), "Every track of the playlist is lined up, and nothing else.")
        assertNotEquals(own, mixed, "The stand-in's order is never the playlist's own.")
        remote.await("the first of the made-up order should be playing") { remote.state?.track?.title == mixed[0] }
        assertEquals(false, remote.state?.track?.fromCatalog)
        next()
        remote.await("and the second of it after that") { remote.state?.track?.title == mixed[1] }

        // Played from its top after that, the playlist is in its own order again.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[1].item).map { it.stage })
        assertEquals(own, lined())
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == own[0] }

        // One track twice stays twice.
        remote.play(playlists[4].item, shuffled = true)
        assertEquals(listOf("Evening Rain", "Evening Rain", "Ferry Song", "Rehearsal Take"), lined().sorted())

        // It takes the place of a sequence under way, as any choice does.
        helper.pace = 400
        val first = remote.choose(remote.search("pick up sticks").single().item)
        remote.await("the first sequence should have begun") { remote.plays.any { it.request == first } }
        helper.pace = 30
        val boathouse = listed(playlists[2].item)
        assertEquals(PlayStage.Playing, remote.play(playlists[2].item, shuffled = true).last().stage)
        assertEquals(Errors.REPLACED, remote.plays.last { it.request == first }.reason)
        assertEquals(boathouse.reversed(), lined(), "Two tracks have one other order.")
        remote.await("the playlist's second track should be playing first") { remote.state?.track?.title == boathouse[1] }
    }

    @Test
    fun aShuffledPlaylistGoesOnByItselfAndTheLogHasWhatAHandsetAsked() {
        // The stand-in's clock, which the test moves on. A track that ends by itself is one the clock has run past.
        val ahead = java.util.concurrent.atomic.AtomicLong()
        val helper = helper(clock = { System.currentTimeMillis() + ahead.get() })
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun asked() = said.filter { it.startsWith("A remote asked") }
        fun runOut() {
            // The length of the track that plays lands the clock as far into the next one.
            val length = assertNotNull(remote.state?.track?.duration)
            ahead.addAndGet((length * 1000).toLong())
        }

        assertEquals(PlayStage.Playing, remote.play(playlists[1].item, shuffled = true).last().stage)
        val mixed = helper.change { songs.map { it.title } }
        remote.await("the first of the made-up order should be playing") { remote.state?.track?.title == mixed[0] }

        // Two tracks end by themselves, one after the other. Music goes on in the order it made and
        // its shuffle stays on. The handset is told, and has asked for nothing.
        runOut()
        remote.await("the second of the order should follow by itself") { remote.state?.track?.title == mixed[1] }
        runOut()
        remote.await("and the third after it") { remote.state?.track?.title == mixed[2] }
        assertEquals(true, remote.state?.music?.shuffle)
        assertEquals(Player.Playing, remote.state?.music?.player)
        assertEquals(emptyList(), asked())

        // A skip is asked for, and the log has it. So a log without such a line is one with nothing asked.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("a skip should go to the fourth") { remote.state?.track?.title == mixed[3] }
        assertEquals(listOf("A remote asked for next."), asked())

        // A new position and the volume are in it too, and so is what was refused, with why.
        assertIs<Outcome.Done>(remote.ask(Request.Seek(30.0)))
        assertEquals(Errors.VOLUME_LOCKED, assertIs<Outcome.Refused>(remote.ask(Request.MusicVolume(70))).error.code)
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, assertIs<Outcome.Refused>(remote.ask(Request.Transport(TransportAction.Next))).error.code)
        assertEquals(
            listOf(
                "A remote asked for seek to 30.0 s.",
                "A remote asked for Music's volume at 70, and was refused: volumeLocked.",
                "A remote asked for next, and was refused: musicNotRunning.",
            ),
            asked().drop(1),
        )
    }

    @Test
    fun whatCannotBePlayedShuffledIsRefusedInWordsAndMusicIsLeftAsItWas() {
        val helper = helper()
        val remote = connected(helper)
        fun at(item: ItemReference, vararg changed: kotlin.Pair<String, kotlinx.serialization.json.JsonElement>) =
            ItemReference(kotlinx.serialization.json.JsonObject(item.fields + changed))
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.music?.player == Player.Playing }

        // A playlist is what is shuffled: not an album, not a song, not a track of a playlist, and not a part of the library.
        val album = remote.search("kind of blue", kind = SearchKind.Albums).single()
        val song = remote.search("flamenco", SearchScope.Library).single()
        val track = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(playlists[0].item))).reply.playlist).page.lines.first()
        val artist = remote.library(LibraryList.Artists).lines.first()
        for (item in listOf(album.item, song.item, track.item, artist.item)) {
            val error = assertIs<Outcome.Refused>(remote.ask(Request.PlayShuffled(item))).error
            assertEquals(Errors.BAD_REQUEST, error.code, "$item")
            assertEquals("playShuffled needs the reference of a playlist.", error.message)
            assertFalse(error.unknownRequest, "The helper knows the request, and says what it needs.")
            assertEquals(error.message, Says.notShuffled(error))
        }
        assertTrue(remote.plays.isEmpty(), "What is refused when it is read has no events.")

        // Music is asked before it is stopped. With nothing to play the failure is the only event, and what played goes on.
        val empty = remote.play(playlists[3].item, shuffled = true).single()
        assertEquals(listOf(PlayStage.Failed, Errors.PLAY_FAILED, "That playlist has no tracks to play."), listOf(empty.stage, empty.reason, empty.message))
        val gone = remote.play(at(playlists[0].item, "playlistId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FF")), shuffled = true).single()
        assertEquals(listOf(PlayStage.Failed, Errors.PLAY_FAILED, "Music no longer has what was chosen."), listOf(gone.stage, gone.reason, gone.message))
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A Music that cannot be asked is sent nothing, as for a play.
        helper.change { musicAnswers = false }
        assertEquals(Errors.MUSIC_TIMEOUT, remote.play(playlists[0].item, shuffled = true).single().reason)
        helper.change { musicAnswers = true }
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, remote.play(playlists[0].item, shuffled = true).single().reason)
    }

    @Test
    fun theStarIsSaidByTheStateAndSetForTheTrackThatPlaysAndForNoOther() {
        val helper = helper()
        val remote = connected(helper)
        fun star() = remote.state?.track?.favorite
        assertEquals("Take Five", remote.state?.track?.title)
        val first = assertNotNull(remote.state?.track?.artwork)
        assertEquals(false, star())

        // The mark is set for the track that plays, named by its picture. The state that follows says so, and what plays is left as it was.
        assertIs<Outcome.Done>(remote.ask(Request.Favorite(first, true)))
        remote.await("the state should say that the track is a favorite") { star() == true }
        assertEquals(true, helper.change { favorite })
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertTrue(remote.plays.isEmpty())
        assertIs<Outcome.Done>(remote.ask(Request.Favorite(first, false)))
        remote.await("the state should say that the track is not a favorite") { star() == false }

        // A star set at the Mac reaches the handset, and so does one taken off there.
        helper.change { mark(true) }
        remote.await("a star set at the Mac should reach the remote") { star() == true }
        helper.change { mark(false) }
        remote.await("and one taken off there") { star() == false }

        // A Music that does not say leaves it out, and that is not taken for no favorite.
        helper.change { saysFavorites = false }
        remote.await("the state should leave the star out") { remote.state?.track != null && star() == null }
        helper.change { saysFavorites = true }
        remote.await("the state should say the star again") { star() == false }

        // Each track has its own. The one Music goes on to is a favorite already.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("the next track should be current, with its own star") { remote.state?.track?.title == "Three to Get Ready" && star() == true }
        val second = assertNotNull(remote.state?.track?.artwork)
        assertNotEquals(first, second)

        // A tap that arrives after Music has gone on marks nothing: not the track it was for, and not the one that plays.
        val late = assertIs<Outcome.Refused>(remote.ask(Request.Favorite(first, false))).error
        assertEquals(Errors.WRONG_TRACK, late.code)
        assertEquals("Music has gone on to another track. Nothing was marked.", late.message)
        assertEquals(true, helper.change { favorite })

        // The name of a list's cover is not a track's.
        val cover = assertIs<Outcome.Refused>(remote.ask(Request.Favorite("cover-193085545", false))).error
        assertEquals(Errors.BAD_REQUEST, cover.code)
        assertEquals("favorite needs ref, the playing track's name from the state, and on, true or false.", cover.message)
        assertFalse(cover.unknownRequest)
        assertEquals(true, helper.change { favorite })

        // A Music that cannot be asked is sent nothing.
        helper.change { musicAnswers = false }
        assertEquals(Errors.MUSIC_TIMEOUT, assertIs<Outcome.Refused>(remote.ask(Request.Favorite(second, false))).error.code)
        helper.change { musicAnswers = true }
        remote.await("the state should have the track and its star again") { star() == true }

        // With no track there is none to mark.
        helper.change { quitMusic(); musicRunning = true }
        remote.await("Music should have no track") { remote.state != null && remote.state?.track == null }
        val none = assertIs<Outcome.Refused>(remote.ask(Request.Favorite(second, true))).error
        assertEquals(Errors.WRONG_TRACK, none.code)
        assertEquals("Music has no track to mark. Nothing was changed.", none.message)
    }

    @Test
    fun aHelperBuiltBeforeTheStarSaysNothingOfItAndDoesNotKnowTheRequest() {
        val helper = helper()
        helper.knowsStar = false
        val remote = connected(helper)
        val track = assertNotNull(remote.state?.track)
        assertNull(track.favorite, "What is not said is not taken for no favorite.")

        val error = assertIs<Outcome.Refused>(remote.ask(Request.Favorite(assertNotNull(track.artwork), true))).error
        assertEquals(Errors.BAD_REQUEST, error.code)
        assertEquals("The helper does not know the request \"favorite\".", error.message)
        assertTrue(error.unknownRequest)
        assertEquals(false, helper.change { favorite })
    }

    @Test
    fun aMusicThatTakesItsTimeSaysTheOldMarkUntilTheNewOneIsMadeAndTheStarWaitsForIt() {
        val helper = helper()
        // As for a track of the catalog that Music first adds to the library: the answer at once, the mark later.
        helper.starTakes = 600
        val remote = connected(helper)
        fun star() = remote.state?.track?.favorite
        val ref = assertNotNull(remote.state?.track?.artwork)
        assertEquals(false, star())

        val watch = StarWatch()
        assertIs<Outcome.Done>(remote.ask(Request.Favorite(ref, true)))
        // The helper has answered, and the state it holds says the old mark still.
        watch.taken(ref, on = true, now = 0)
        assertFalse(watch.state(remote.state?.track?.artwork, star()), "The star is not open at the answer.")
        assertEquals(false, helper.change { favorite })
        assertTrue(watch.waiting(1))

        remote.await("the state should say the mark once Music has made it") { star() == true }
        assertTrue(watch.state(remote.state?.track?.artwork, star()))
        assertFalse(watch.waiting(2))
        assertEquals(true, helper.change { favorite })
    }

    @Test
    fun theTrackThatPlaysIsAddedToAPlaylistThatTakesOneAndNotTwice() {
        val helper = helper()
        val remote = connected(helper)
        fun playlists() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun listed(item: ItemReference) = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(item, 0, 100))).reply.playlist).page
        fun at(item: ItemReference, vararg changed: kotlin.Pair<String, kotlinx.serialization.json.JsonElement>) =
            ItemReference(kotlinx.serialization.json.JsonObject(item.fields + changed))
        fun refused(ref: String, playlist: ItemReference) = assertIs<Outcome.Refused>(remote.ask(Request.AddToPlaylist(ref, playlist))).error
        assertEquals("Take Five", remote.state?.track?.title)
        val first = assertNotNull(remote.state?.track?.artwork)
        val before = playlists()
        val sunday = before[1]
        assertEquals("Sunday Morning" to 7, sunday.title to sunday.trackCount)
        assertEquals(7, listed(sunday.item).total)

        // The track that plays goes to the end of the playlist. No event follows, and what plays is left as it was.
        assertIs<Outcome.Done>(remote.ask(Request.AddToPlaylist(first, sunday.item)))
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertTrue(remote.plays.isEmpty())
        assertEquals(8, playlists()[1].trackCount)
        // What the helper had read of the playlist was let go, so the next asking has the track.
        val after = listed(sunday.item)
        assertEquals(8, after.total)
        assertEquals("Take Five", after.lines.last().title)

        // A track the playlist has already is not added again: by this handset just now, or by the listener before.
        val twice = refused(first, sunday.item)
        assertEquals(Errors.NOT_ADDED, twice.code)
        assertEquals("The track is in that playlist already. Nothing was added.", twice.message)
        assertEquals("Evening", before[0].title)
        assertEquals(Errors.NOT_ADDED, refused(first, before[0].item).code)
        assertEquals(listOf(12, 8), playlists().take(2).map { it.trackCount })

        // A playlist Music fills by a rule takes none, and one Music no longer has takes none.
        assertFalse(before[6].takesTracks)
        val ruled = refused(first, before[6].item)
        assertEquals(Errors.NOT_ADDED, ruled.code)
        assertEquals("Music fills that playlist by a rule of its own, and it takes no track. Nothing was added.", ruled.message)
        val gone = refused(first, at(sunday.item, "playlistId" to kotlinx.serialization.json.JsonPrimitive("00000000000000FF")))
        assertEquals(Errors.NOT_ADDED, gone.code)
        assertEquals("Music no longer has that playlist. Nothing was added.", gone.message)

        // A Music that will not add says so with its own error.
        helper.change { addsTracks = false }
        val wouldNot = refused(first, before[2].item)
        assertEquals(Errors.NOT_ADDED, wouldNot.code)
        assertEquals("Music did not add the track to the playlist. It gave its error -1728.", wouldNot.message)
        helper.change { addsTracks = true }
        assertEquals(2, playlists()[2].trackCount)

        // The track is named by its picture's name from the state, and the playlist by a playlist's reference.
        val cover = refused("cover-193085545", before[2].item)
        assertEquals(Errors.BAD_REQUEST, cover.code)
        assertEquals("addToPlaylist needs ref, the playing track's name from the state, and playlist, a playlist's reference.", cover.message)
        assertFalse(cover.unknownRequest)
        assertEquals(Errors.BAD_REQUEST, refused(first, at(before[2].item, "source" to kotlinx.serialization.json.JsonPrimitive("library"))).code)

        // A choice that arrives after Music has gone on adds nothing: not the track it was for, and not the one that plays.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("the next track should be current") { remote.state?.track?.title == "Three to Get Ready" }
        val second = assertNotNull(remote.state?.track?.artwork)
        val late = refused(first, before[2].item)
        assertEquals(Errors.WRONG_TRACK, late.code)
        assertEquals("Music has gone on to another track. Nothing was added.", late.message)
        assertEquals(2, playlists()[2].trackCount)

        // The track that plays now is another, and the playlist that has the first takes this one too.
        assertIs<Outcome.Done>(remote.ask(Request.AddToPlaylist(second, sunday.item)))
        assertEquals(listOf("Take Five", "Three to Get Ready"), listed(sunday.item).lines.takeLast(2).map { it.title })
        // The playlist plays with what was added to it, as any other.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(sunday.item).map { it.stage })
        remote.await("the playlist's first track should be current") { remote.state?.track?.fromCatalog == false }

        // A Music that cannot be asked is sent nothing, and with no track there is none to add.
        val third = assertNotNull(remote.state?.track?.artwork)
        helper.change { musicAnswers = false }
        assertEquals(Errors.MUSIC_TIMEOUT, refused(third, before[2].item).code)
        helper.change { musicAnswers = true }
        helper.change { quitMusic(); musicRunning = true }
        remote.await("Music should have no track") { remote.state != null && remote.state?.track == null }
        val none = refused(third, before[2].item)
        assertEquals(Errors.WRONG_TRACK, none.code)
        assertEquals("Music has no track to add. Nothing was changed.", none.message)
    }

    @Test
    fun aTrackFromOutsideTheLibraryGoesIntoTheLibraryFirstAndTheReplySaysSo() {
        val helper = helper()
        helper.libraryTakes = 300
        val remote = connected(helper)
        fun playlists() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun listed(item: ItemReference) = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(item, 0, 100))).reply.playlist).page
        fun add(ref: String, playlist: Entry) = remote.ask(Request.AddToPlaylist(ref, playlist.item))
        val (evening, sunday) = playlists()

        // A track of Apple Music that the library has by its words is added as the library's own, and the reply is `ok` alone.
        assertEquals("Take Five" to true, remote.state?.track?.let { it.title to it.fromCatalog })
        assertFalse(assertIs<Outcome.Done>(add(assertNotNull(remote.state?.track?.artwork), sunday)).reply.addedToLibrary)

        // An album the library has nothing of.
        remote.play(remote.search("blue train", kind = SearchKind.Albums).single().item)
        remote.await("the album's first track should be playing") { remote.state?.track?.title == "Blue Train" }
        val outside = assertNotNull(remote.state?.track?.artwork)

        // Music puts the track in the library, and the reply comes when the playlist has it and says so. What plays goes on.
        val began = System.nanoTime()
        assertTrue(assertIs<Outcome.Done>(add(outside, sunday)).reply.addedToLibrary)
        assertTrue((System.nanoTime() - began) / 1_000_000 >= 250, "The reply waits for Music to have the track in the library.")
        assertEquals("Blue Train" to Player.Playing, remote.state?.track?.title to remote.state?.music?.player)
        assertEquals(listOf("Take Five", "Blue Train"), listed(sunday.item).lines.takeLast(2).map { it.title })

        // Asked again it is there already. For another playlist the track is the library's own by now, and the reply is `ok` alone.
        assertEquals(Errors.NOT_ADDED, assertIs<Outcome.Refused>(add(outside, sunday)).error.code)
        assertFalse(assertIs<Outcome.Done>(add(outside, evening)).reply.addedToLibrary)

        // A Music that is late with it: the helper answers when its own wait has gone, in its words.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("the next track should be current") { remote.state?.track?.title == "Moment's Notice" }
        val next = assertNotNull(remote.state?.track?.artwork)
        helper.libraryWithin = 200
        helper.libraryTakes = 500
        val late = assertIs<Outcome.Refused>(add(next, sunday)).error
        assertEquals(Errors.NOT_ADDED, late.code)
        assertEquals(
            "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it.",
            late.message,
        )
        assertEquals("Blue Train", listed(sunday.item).lines.last().title)
        // Asking again adds it once Music has it, and nothing more goes into the library.
        Thread.sleep(500)
        assertFalse(assertIs<Outcome.Done>(add(next, sunday)).reply.addedToLibrary)
        assertEquals("Moment's Notice", listed(sunday.item).lines.last().title)
    }

    @Test
    fun anAddThatWasCutOffIsDoneAtTheMacAllTheSameAndThePlaylistHasTheTrackOnce() {
        val helper = helper()
        helper.libraryTakes = 700
        val remote = connected(helper)
        fun playlists() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val sunday = playlists()[1]
        assertEquals(7, sunday.trackCount)
        // A track from outside the library, which the helper waits for: the connection has time to go meanwhile.
        remote.play(remote.search("blue train", kind = SearchKind.Albums).single().item)
        remote.await("the album's first track should be playing") { remote.state?.track?.title == "Blue Train" }
        val outside = assertNotNull(remote.state?.track?.artwork)

        val watch = AddWatch()
        val ended = ArrayBlockingQueue<Outcome>(1)
        assertTrue(watch.asks())
        remote.timer.run { remote.request(Request.AddToPlaylist(outside, sunday.item)) { ended.put(it) } }
        remote.await("the helper should have been asked") { said.any { it.startsWith("A remote asked for a track from outside the library.") } }
        helper.cut()
        val cut = assertNotNull(ended.poll(5, TimeUnit.SECONDS))
        assertEquals(Outcome.Lost(connected = false, sent = true), cut)
        assertEquals(Says.ADD_LOST, watch.ended(cut))
        assertTrue(watch.isInDoubt)

        // The helper went on with it, and the remote is connected again by itself. The playlist says what came of it.
        remote.await("the helper should have added the track") { said.any { it.startsWith("A remote added the track") } }
        remote.await("the remote should be connected again") { remote.links.count { it is Link.Connected } == 2 && remote.state != null }
        assertEquals(8, playlists()[1].trackCount)
        val lines = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlist(sunday.item, 0, 100))).reply.playlist).page.lines
        assertEquals(1, lines.count { it.title == "Blue Train" })
        assertEquals("Blue Train", lines.last().title)
    }

    @Test
    fun anAddThatMusicIsLateToShowIsNotConfirmedAndThePlaylistHasTheTrackAfterAll() {
        val helper = helper()
        helper.playlistWithin = 100
        helper.playlistTakes = 500
        val remote = connected(helper)
        fun playlists() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val sunday = playlists()[1]
        assertEquals(7, sunday.trackCount)

        val watch = AddWatch()
        assertTrue(watch.asks())
        val unseen = remote.ask(Request.AddToPlaylist(assertNotNull(remote.state?.track?.artwork), sunday.item))
        val error = assertIs<Outcome.Refused>(unseen).error
        assertEquals(Errors.NOT_CONFIRMED, error.code)
        assertEquals(
            "Music was told to add the track and gave no error, and the playlist does not show it. Look there before adding it again.",
            Says.notAdded(error),
        )
        assertNull(watch.ended(unseen))
        assertTrue(watch.isInDoubt)

        // The playlists say what came of it, once Music has it there. A second try is then told so, and adds nothing.
        remote.await("the playlist should have the track after all") { said.any { it.startsWith("A remote added the track") } }
        assertEquals(8, playlists()[1].trackCount)
        assertEquals(Errors.NOT_ADDED, assertIs<Outcome.Refused>(remote.ask(Request.AddToPlaylist(assertNotNull(remote.state?.track?.artwork), sunday.item))).error.code)
        assertEquals(8, playlists()[1].trackCount)
    }

    @Test
    fun aHelperBuiltBeforeAddToPlaylistNamesNoPlaylistThatTakesATrackAndDoesNotKnowTheRequest() {
        val helper = helper()
        helper.knowsAdding = false
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        assertEquals(7, playlists.size)
        assertTrue(playlists.none { it.takesTracks }, "The app offers none, and so sends nothing.")

        val error = assertIs<Outcome.Refused>(remote.ask(Request.AddToPlaylist(assertNotNull(remote.state?.track?.artwork), playlists[1].item))).error
        assertEquals(Errors.BAD_REQUEST, error.code)
        assertEquals("The helper does not know the request \"addToPlaylist\".", error.message)
        assertTrue(error.unknownRequest)
        assertEquals("The helper on the Mac does not have Add to playlist. Nothing was changed.", Says.notAdded(error))
        assertEquals(7, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)[1].trackCount)
    }

    @Test
    fun theHelperSaysWhatIsReleasedAndWhyItCannot() {
        val helper = helper()
        val remote = connected(helper)
        fun releases(fresh: Boolean = false) = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Updates(fresh))).reply.releases)

        // As it begins: the helper that answers is the newest released, and no app is released.
        val none = releases()
        assertEquals(StandInHelper.VERSION, none.helper?.version)
        assertEquals(StandInHelper.VERSION, none.newestHelper?.version)
        assertFalse(none.helperNewer)
        assertNull(none.newestApp)
        assertEquals(Releases.Standing.NoneReleased, none.app("0.1.0", "a18c304"))
        val looked = assertNotNull(none.lookedAt)

        // What was found answers every asking, and a handset that asks to look now has it looked at again.
        helper.updates = StandInHelper.Updates.Both
        Thread.sleep(5)
        val both = releases()
        assertEquals(looked, both.lookedAt)
        assertTrue(both.helperNewer)
        assertEquals(StandInHelper.NEWER_VERSION, both.newestHelper?.version)
        assertEquals("Dec 24, 2026", Releases.day(both.newestHelper?.published, java.util.TimeZone.getTimeZone("UTC")))
        assertEquals(Releases.Release(StandInHelper.LATER_APP, 12, StandInHelper.LATER_APP_COMMIT, StandInHelper.PUBLISHED), both.newestApp)
        assertEquals(Releases.Standing.Newer, both.app("0.1.0", "a18c304"))
        assertNotEquals(looked, releases(fresh = true).lookedAt)

        // Turned off at the Mac, and a place that cannot be asked, are said in the helper's words and are no fault of the handset's.
        helper.updates = StandInHelper.Updates.Off
        val off = assertIs<Outcome.Refused>(remote.ask(Request.Updates())).error
        assertEquals(Errors.UPDATES_OFF, off.code)
        assertEquals("The check for updates is turned off at the Mac.", Says.noReleases(off))
        helper.updates = StandInHelper.Updates.Limited
        val limited = assertIs<Outcome.Refused>(remote.ask(Request.Updates(fresh = true))).error
        assertEquals(Errors.UPDATES_UNAVAILABLE, limited.code)
        assertEquals("The releases were asked for too often from this network. They can be looked for again within the hour.", limited.message)
        helper.updates = StandInHelper.Updates.Down
        assertEquals("The place the releases are published did not answer.", assertIs<Outcome.Refused>(remote.ask(Request.Updates())).error.message)

        // A helper built before the check does not know the request, and Settings then says nothing of releases.
        helper.knowsUpdates = false
        val older = assertIs<Outcome.Refused>(remote.ask(Request.Updates())).error
        assertTrue(older.unknownRequest)
        assertNull(Says.noReleases(older))
    }

    /** Asks for the words of a track, by the name of its picture, and names the services that may be asked. */
    private fun Remote.words(ref: String, vararg ask: String): Outcome = ask(Request.Lyrics(ref, ask.toList()))

    private fun lyrics(outcome: Outcome): Lyrics = assertNotNull(assertIs<Outcome.Done>(outcome).reply.lyrics)

    @Test
    fun theWordsAreLookedUpForARemoteThatSaysSoAndThenGivenToEveryRemote() {
        val helper = helper()
        val living = connected(helper, "Living room")
        val kitchen = connected(helper, "Kitchen")
        val first = assertNotNull(living.state?.track?.artwork)

        // Without the listener's word nothing is looked up. The name of a service that the helper does not have is no such word.
        for (asked in listOf(kitchen.words(first), kitchen.words(first, "another"))) {
            val refused = assertIs<Outcome.Refused>(asked).error
            assertEquals(Errors.LYRICS_NOT_ALLOWED, refused.code)
            assertFalse(refused.unknownRequest)
        }
        assertEquals(0, helper.lookups)

        // Music stands still, and the words come all the same. Nothing is played for them.
        assertEquals(Player.Paused, living.state?.music?.player)
        val words = lyrics(living.words(first, "another", LyricsWatch.LRCLIB))
        assertEquals("lrclib", words.from)
        assertEquals(StandInHelper.CREDIT, words.credit)
        assertEquals(MadeUpWords.timed(assertNotNull(living.state?.track?.duration)).map { Lyrics.Line(it.at, it.text) }, words.lines)
        assertEquals(MadeUpWords.FIRST_AT, words.lines.first().at)
        assertTrue(assertNotNull(LyricsSheet.of(words)).isTimed)
        assertEquals(1, helper.lookups)
        assertEquals(Player.Paused, living.state?.music?.player)

        // What was looked up for one is there for every one, whether it has said so or not, and is not looked up again.
        assertEquals(words, lyrics(kitchen.words(first)))
        assertEquals(words, lyrics(living.words(first, LyricsWatch.LRCLIB)))
        assertEquals(1, helper.lookups)

        // The words of a track that Music has left are not given. Those of the next one nobody has looked up yet.
        assertIs<Outcome.Done>(living.ask(Request.Transport(TransportAction.Next)))
        kitchen.await("the next track should be there") { kitchen.state?.track?.artwork.let { it != null && it != first } }
        val second = assertNotNull(kitchen.state?.track?.artwork)
        val late = assertIs<Outcome.Refused>(living.words(first, LyricsWatch.LRCLIB)).error
        assertEquals(Errors.WRONG_TRACK, late.code)
        assertEquals("Music has gone on to another track.", late.message)
        assertEquals(Errors.LYRICS_NOT_ALLOWED, assertIs<Outcome.Refused>(kitchen.words(second)).error.code)
        assertEquals(1, helper.lookups)
    }

    @Test
    fun thatATrackHasNoWordsIsAnAnswerAndAServiceThatIsSilentIsLeftAlone() {
        val helper = helper()
        val remote = connected(helper)
        val track = assertNotNull(remote.state?.track?.artwork)
        fun words() = remote.words(track, LyricsWatch.LRCLIB)
        fun has(words: StandInHelper.Words) {
            helper.forgetWords()
            helper.words = words
        }

        has(StandInHelper.Words.Plain)
        val plain = lyrics(words())
        assertTrue(plain.lines.isNotEmpty() && plain.lines.all { it.at == null })
        assertFalse(assertNotNull(LyricsSheet.of(plain)).isTimed)

        has(StandInHelper.Words.None)
        assertEquals(Lyrics(emptyList(), credit = null, from = "lrclib"), lyrics(words()))

        has(StandInHelper.Words.Unsung)
        assertEquals(Lyrics(emptyList(), StandInHelper.CREDIT, "lrclib", nothingSung = true), lyrics(words()))

        // Asked again while it is left alone, the service hears nothing of it.
        has(StandInHelper.Words.Down)
        val before = helper.lookups
        for (time in 1..2) {
            val silent = assertIs<Outcome.Refused>(words()).error
            assertEquals(Errors.LYRICS_UNAVAILABLE, silent.code)
            assertEquals("The lyrics could not be looked up just now.", silent.message)
            assertTrue(assertNotNull(silent.retryAfter) in 9..10)
        }
        assertEquals(before + 1, helper.lookups)

        // Music that goes on while the words are looked up has them given up.
        has(StandInHelper.Words.Timed)
        helper.wordsTake = 400
        val answers = ArrayBlockingQueue<Outcome>(2)
        fun asks() = remote.timer.run { remote.request(Request.Lyrics(track, listOf(LyricsWatch.LRCLIB))) { answers.put(it) } }
        fun answer() = answers.poll(15, TimeUnit.SECONDS) ?: fail("The words were never answered.")
        asks()
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        assertEquals(Errors.WRONG_TRACK, assertIs<Outcome.Refused>(answer()).error.code)

        // Two that ask while the service has not answered yet have one lookup between them.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Previous)))
        remote.await("the first track should be there again") { remote.state?.track?.artwork == track }
        val earlier = helper.lookups
        asks()
        asks()
        assertEquals(lyrics(answer()), lyrics(answer()))
        assertEquals(earlier + 1, helper.lookups)

        // A helper that has nobody to ask says so, and gives no time after which it would be otherwise.
        has(StandInHelper.Words.Nobody)
        val nobody = assertIs<Outcome.Refused>(words()).error
        assertEquals(Errors.LYRICS_UNAVAILABLE, nobody.code)
        assertNull(nobody.retryAfter)

        // The name of a list's cover is no track's, and an older helper does not know the request.
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.words("cover-193085545", LyricsWatch.LRCLIB)).error.code)
        helper.knowsLyrics = false
        assertTrue(assertIs<Outcome.Refused>(words()).error.unknownRequest)
    }

    @Test
    fun thePageAsksItsListenerOnceAndASecondDeviceHasWhatTheFirstOneHadLookedUp() {
        val helper = helper()

        /** A remote with its page of lyrics open, as the app has it. */
        class Page(val remote: Remote) {
            private lateinit var watch: LyricsWatch

            @Volatile
            var shown: LyricsWatch.Shown = LyricsWatch.Shown.Nothing

            init {
                remote.timer.ask {
                    watch = LyricsWatch(
                        remote.timer,
                        send = { asking -> remote.request(Request.Lyrics(asking.ref, asking.ask)) { watch.answered(asking, it) } },
                        changed = { shown = watch.shown },
                    )
                    watch.isOpen = true
                }
            }

            /** Tells the page what Music is on, as each state does. */
            fun looks() = remote.timer.ask {
                val track = remote.state?.track
                watch.track(track?.artwork?.let { PictureWatch.Of(it, track.title, track.artist, track.album) }, remote.state?.music?.player == Player.Playing)
                shown = watch.shown
            }

            fun says(yes: Boolean) = remote.timer.ask { watch.asks = if (yes) listOf(LyricsWatch.LRCLIB) else emptyList() }

            fun hasWords() = shown is LyricsWatch.Shown.Words
        }

        val living = Page(connected(helper, "Living room"))
        val kitchen = Page(connected(helper, "Kitchen"))

        /** Has Music go on, and both remotes know of it. */
        fun next() {
            val before = assertNotNull(living.remote.state?.track?.artwork)
            assertIs<Outcome.Done>(living.remote.ask(Request.Transport(TransportAction.Next)))
            for (page in listOf(living, kitchen)) {
                page.remote.await("the next track should be there") { page.remote.state?.track?.artwork.let { it != null && it != before } }
                page.looks()
            }
        }
        living.looks()
        living.remote.await("the listener should be asked first") { living.shown == LyricsWatch.Shown.Leave }
        assertEquals(0, helper.lookups)
        living.says(yes = true)
        living.remote.await("the words should come after a yes") { living.hasWords() }

        // The other device has said nothing. It has the words of this track, and is asked itself for the next one.
        kitchen.looks()
        kitchen.remote.await("a second device should have the words that are there") { kitchen.hasWords() }
        assertEquals(living.shown, kitchen.shown)

        // The service takes its time, so that the second device asks for the next track before its words are there.
        helper.wordsTake = 1_000
        next()
        kitchen.remote.await("the second listener should be asked") { kitchen.shown == LyricsWatch.Shown.Leave }
        living.remote.await("the first one is not asked again") { living.hasWords() }
        assertEquals(2, helper.lookups)

        // A yes that is taken back: nothing is looked up for this device any more.
        living.says(yes = false)
        next()
        living.remote.await("the listener should be asked again") { living.shown == LyricsWatch.Shown.Leave }
        assertEquals(2, helper.lookups)
    }

    @Test
    fun aHelperBuiltBeforeShuffleSaysItDoesNotKnowItAndPlaysNothing() {
        val helper = helper()
        val remote = connected(helper)
        helper.knowsShuffle = false
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)

        val error = assertIs<Outcome.Refused>(remote.ask(Request.PlayShuffled(playlists[0].item))).error
        assertEquals(Errors.BAD_REQUEST, error.code)
        assertEquals("The helper does not know the request \"playShuffled\".", error.message)
        assertTrue(error.unknownRequest)
        assertEquals(Says.SHUFFLE_OLDER_HELPER, Says.notShuffled(error))
        // The playlist did not play in its own order in what was there, as it would have had the request been a field of play.
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertTrue(remote.plays.isEmpty())

        // What it had before, it still has: the playlist is played from its top.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(playlists[0].item).map { it.stage })
        remote.await("the playlist's first track should be playing") { remote.state?.track?.title == "So What" }

        // It does not know the request that sets Music's shuffle either, and its state does not say how the shuffle stands.
        val setting = assertIs<Outcome.Refused>(remote.ask(Request.Shuffle(true))).error
        assertEquals("The helper does not know the request \"shuffle\".", setting.message)
        assertTrue(setting.unknownRequest)
        val state = assertNotNull(remote.state)
        assertEquals(Player.Playing, state.music.player)
        assertNull(state.music.shuffle, "What is not said is not taken for off.")
    }

    @Test
    fun theStateSaysHowMusicsShuffleStandsAndEveryPlayKeepsItsOrder() {
        val helper = helper()
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun shuffle() = remote.state?.music?.shuffle
        assertEquals(false, shuffle())

        // A playlist played shuffled leaves Music's shuffle on, and the state says so.
        assertEquals(PlayStage.Playing, remote.play(playlists[1].item, shuffled = true).last().stage)
        remote.await("the state should say that Music's shuffle is on") { shuffle() == true }

        // The helper turns it off before it plays what a play chose: a playlist, and a track of a catalog album, which is reached by skipping.
        assertEquals(PlayStage.Playing, remote.play(playlists[1].item).last().stage)
        remote.await("the state should say that Music's shuffle is off") { shuffle() == false }
        helper.change { shuffle = true }
        remote.await("a shuffle turned on at the Mac should reach the remote") { shuffle() == true }
        assertEquals(PlayStage.Playing, remote.play(remote.search("pick up sticks").single().item).last().stage)
        remote.await("the track of the album should be playing") { remote.state?.track?.title == "Pick Up Sticks" }
        remote.await("and Music's shuffle should be off") { shuffle() == false }

        // With an album of Apple Music on, Music says "off" whatever its setting is.
        helper.change { shuffle = true }
        assertEquals(false, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).music.shuffle)

        // A playlist of the library's plays in its order after it all the same, and the state says "off" of that too.
        assertEquals(PlayStage.Playing, remote.play(playlists[1].item).last().stage)
        remote.await("the playlist should be playing") { remote.state?.track?.fromCatalog == false }
        assertEquals(false, helper.change { shuffle })
        val playing = assertNotNull(remote.state?.track?.title)
        assertEquals(playing, helper.change { songs.first().title })

        // The request of its own sets it there and changes nothing else: what plays goes on, and no play event comes of it.
        val events = remote.plays.size
        assertIs<Outcome.Done>(remote.ask(Request.Shuffle(true)))
        remote.await("the state should say that Music's shuffle is on") { shuffle() == true }
        assertEquals(playing, remote.state?.track?.title)
        assertEquals(Player.Playing, remote.state?.music?.player)
        assertEquals(events, remote.plays.size)

        // With nothing to play, Music is sent nothing, and its shuffle is left as it was.
        assertEquals(PlayStage.Failed, remote.play(playlists[3].item).single().stage)
        assertEquals(true, helper.change { shuffle })
        assertIs<Outcome.Done>(remote.ask(Request.Shuffle(false)))
        remote.await("the state should say that Music's shuffle is off") { shuffle() == false }
        assertEquals(PlayStage.Failed, remote.play(playlists[3].item, shuffled = true).single().stage)
        assertEquals(false, helper.change { shuffle })

        // A Music that cannot be asked is sent nothing, and a Music that was not read has no shuffle to say.
        helper.change { musicAnswers = false }
        assertEquals(Errors.MUSIC_TIMEOUT, assertIs<Outcome.Refused>(remote.ask(Request.Shuffle(true))).error.code)
        remote.await("the state should leave Music's shuffle out") { remote.state?.says(Notices.MUSIC_NOT_ANSWERING) == true && shuffle() == null }
        helper.change { musicAnswers = true }
        remote.await("the state should say again that Music's shuffle is off") { shuffle() == false }
    }

    @Test
    fun aShuffleOrARepeatThatMusicLetsGoByIsRefusedInWordsTheAppShows() {
        val helper = helper()
        helper.settingWait = 100
        val remote = connected(helper)
        fun refusal(request: Request): String {
            val error = assertIs<Outcome.Refused>(remote.ask(request)).error
            assertEquals(Errors.PLAY_FAILED, error.code)
            // It is not taken for a helper that does not have the request.
            assertFalse(error.unknownRequest)
            return error.message
        }

        // An album of Apple Music is on. Music says that its shuffle is off, and leaves it so.
        assertEquals("Music leaves its shuffle off while this plays.", refusal(Request.Shuffle(true)))
        assertEquals(false, helper.change { shuffle })
        assertEquals("Take Five", remote.state?.track?.title)
        // Off is what it says, so there is nothing to say of that.
        assertIs<Outcome.Done>(remote.ask(Request.Shuffle(false)))

        // A repeat was not seen to go by, and the helper has words for it.
        assertIs<Outcome.Done>(remote.ask(Request.Repeat(MusicRepeat.All)))
        helper.change { takesRepeat = false }
        assertEquals("Music leaves its repeat as it is while this plays.", refusal(Request.Repeat(MusicRepeat.One)))
        assertIs<Outcome.Done>(remote.ask(Request.Repeat(MusicRepeat.All)))
        assertEquals("all", helper.change { repeat })

        // After a stop nothing is on, and Music says and does the same.
        helper.change { stop() }
        assertEquals("Music leaves its shuffle off while nothing plays.", refusal(Request.Shuffle(true)))

        // The helpers up to 0.3.11 answer that it is done, and the state stays as it was.
        helper.saysWhatGoesBy = false
        assertIs<Outcome.Done>(remote.ask(Request.Shuffle(true)))
        assertEquals(false, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).music.shuffle)
    }

    @Test
    fun aHandsetHasMusicOpenedAndNothingIsPlayedByIt() {
        val helper = helper()
        helper.openingTakes = 100
        helper.startingTakes = 100
        val remote = connected(helper)
        // An open Music is left as it is, and the answer is the same. The state says nothing of the request then.
        assertEquals(false, remote.state?.music?.canOpen)
        val before = helper.change { artworkRef() }
        assertIs<Outcome.Done>(remote.ask(Request.OpenMusic))
        assertEquals(before, helper.change { artworkRef() })

        helper.change { quitMusic() }
        remote.await("the state should say that the helper can open Music") { remote.state?.music?.let { !it.running && it.canOpen } == true }
        // A choice to play is refused, and opens nothing.
        val takeFive = remote.search("take five").first()
        assertEquals(Errors.MUSIC_NOT_RUNNING, remote.play(takeFive.item).single().reason)
        assertEquals(false, helper.change { musicRunning })

        // Two taps have it opened once. The answer comes before Music is there.
        assertIs<Outcome.Done>(remote.ask(Request.OpenMusic))
        assertEquals(false, helper.change { musicRunning })
        assertIs<Outcome.Done>(remote.ask(Request.OpenMusic))
        assertEquals(1, said.count { it == "A remote asked for Music to be opened. macOS was asked." })
        assertEquals(1, said.count { it == "A remote asked for Music to be opened. It is being opened already." })
        // It runs before it answers, and the state says each.
        remote.await("Music should be open and not answering") { remote.state?.let { it.music.running && it.says(Notices.MUSIC_NOT_ANSWERING) } == true }
        remote.await("Music should answer") { remote.state?.let { it.music.running && !it.says(Notices.MUSIC_NOT_ANSWERING) } == true }
        // Nothing plays, and the song that was refused was not kept for later.
        assertNull(remote.state?.track)
        assertEquals(Player.Stopped, remote.state?.music?.player)
        assertEquals(PlayStage.Playing, remote.play(takeFive.item).last().stage)
    }

    @Test
    fun aMusicThatMacOSDoesNotOpenIsSaidInWordsAndAnOlderHelperIsNotAsked() {
        val helper = helper()
        val remote = connected(helper)
        helper.macOpensMusic = false
        helper.change { quitMusic() }
        remote.await("the state should have Music closed") { remote.state?.music?.running == false }
        val refused = assertIs<Outcome.Refused>(remote.ask(Request.OpenMusic)).error
        assertEquals(Errors.MUSIC_NOT_OPENED, refused.code)
        assertEquals("macOS did not open Music. It has to be opened at the Mac.", refused.message)
        assertEquals(false, helper.change { musicRunning })

        // A helper built before the request has nothing of it in its state, which is how the app knows.
        helper.answerAs(StandInHelper.Built.Straight)
        helper.change { }
        remote.await("the state should say nothing of opening Music") { remote.state?.music?.canOpen == false }
        assertTrue(assertIs<Outcome.Refused>(remote.ask(Request.OpenMusic)).error.unknownRequest)
    }

    /** An album that plays from its first track, and the titles of all of them. */
    private fun playing(helper: StandInHelper, remote: Remote): List<String> {
        val titles = helper.change {
            handOver(World.lined(Shelf.timeOut))
            transport("play", null)
            songs.map { it.title }
        }
        remote.await("the album's first track should be playing") { remote.state?.let { it.track?.title == titles.first() && it.music.player == Player.Playing } == true }
        return titles
    }

    /** Whether Music is at that track, as the state has it, and plays or stands. */
    private fun Remote.isAt(title: String, player: Player) = state?.let { it.track?.title == title && it.music.player == player } == true

    @Test
    fun aTrackThatMusicDoesNotPlayIsSaidAndAPlayOrASkipGoesPastIt() {
        val helper = helper()
        val remote = connected(helper)
        val titles = playing(helper, remote)
        assertNull(remote.state?.standstill)
        for ((round, action) in listOf(TransportAction.Play, TransportAction.Next).withIndex()) {
            assertTrue(helper.haltMusic())
            remote.await("Music should stand at the next track") { remote.isAt(titles[2 * round + 1], Player.Paused) }
            // The words come with the pause.
            assertEquals(RemoteState.Standstill(StandInHelper.DOES_NOT_PLAY, over = false), remote.state?.standstill)
            assertEquals(0.0, remote.state?.track?.position)
            assertIs<Outcome.Done>(remote.ask(Request.Transport(action)))
            remote.await("the track after it should be playing after $action") { remote.isAt(titles[2 * round + 2], Player.Playing) }
            assertNull(remote.state?.standstill)
        }

        // A pause that a remote asked for is no such thing, and play goes on with the same track.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Pause)))
        remote.await("the fifth track should be paused") { remote.isAt(titles[4], Player.Paused) }
        assertNull(remote.state?.standstill)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("the fifth track should go on") { remote.isAt(titles[4], Player.Playing) }
    }

    @Test
    fun aPlayAtTheMacHasMusicLetGoOfSuchATrackAndSoHasARemoteWithAnOlderHelper() {
        val helper = helper()
        val remote = connected(helper)
        val titles = playing(helper, remote)
        val takeFive = remote.search("take five").first()
        assertTrue(helper.haltMusic())
        remote.await("Music should stand at the second track") { remote.state?.standstill != null }
        // Play is nothing to go on by any more then, and the words are others.
        helper.change { transport("play", null) }
        remote.await("Music should have stopped") { remote.state?.let { it.music.player == Player.Stopped && it.track == null } == true }
        assertEquals(RemoteState.Standstill(StandInHelper.HAS_STOPPED, over = false), remote.state?.standstill)
        assertEquals(PlayStage.Playing, remote.play(takeFive.item).last().stage)
        remote.await("nothing should be said of it") { remote.state?.let { it.standstill == null && it.music.player == Player.Playing } == true }

        // A helper up to 0.3.16 sends such a Music the play alone, and says nothing of it before or after.
        helper.answerAs(StandInHelper.Built.Matches)
        playing(helper, remote)
        assertTrue(helper.haltMusic())
        remote.await("Music should stand at the second track again") { remote.isAt(titles[1], Player.Paused) }
        assertNull(remote.state?.standstill)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should have stopped again") { remote.state?.let { it.music.player == Player.Stopped && it.track == null } == true }
        assertNull(remote.state?.standstill)
    }

    @Test
    fun whereMusicDoesNotPlayTheTrackAfterItEitherTheWordsComeBack() {
        val helper = helper()
        helper.goingPastTakes = 600
        val remote = connected(helper)
        val titles = playing(helper, remote)
        assertTrue(helper.haltMusic(twice = true))
        remote.await("Music should stand at the second track") { remote.state?.standstill != null }
        // They go with the tap, before anybody knows what comes of it.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("the words should have gone") { remote.state?.standstill == null }
        assertTrue(remote.isAt(titles[1], Player.Paused))
        remote.await("Music should stand at the third track") { remote.state?.standstill != null }
        assertEquals(RemoteState.Standstill(StandInHelper.DOES_NOT_PLAY, over = false), remote.state?.standstill)
        assertTrue(remote.isAt(titles[2], Player.Paused))
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("the fourth track should be playing") { remote.isAt(titles[3], Player.Playing) }
        assertNull(remote.state?.standstill)
    }

    @Test
    fun aLaterHelperMayGoPastSuchATrackByItselfAndSaysSoForAWhile() {
        val helper = helper()
        helper.goesOnByItself = true
        helper.goingPastTakes = 300
        helper.wentOnLasts = 400
        val remote = connected(helper)
        val titles = playing(helper, remote)
        assertTrue(helper.haltMusic())
        remote.await("the third track should be playing") { remote.isAt(titles[2], Player.Playing) }
        assertTrue(remote.states.any { it.standstill == RemoteState.Standstill(StandInHelper.DOES_NOT_PLAY, over = false) })
        assertEquals(RemoteState.Standstill(StandInHelper.WENT_ON, over = true), remote.state?.standstill)
        remote.await("nothing more should be said of it") { remote.state?.standstill == null }
        assertTrue(remote.isAt(titles[2], Player.Playing))
    }

    @Test
    fun everyHelperThereHasBeenHasWhatTheOneBeforeItHadAndOneThingMore() {
        val helper = StandInHelper()
        fun has() = listOf(
            helper.knowsTheLists, helper.knowsShuffle, helper.knowsPlayNext, helper.home == StandInHelper.Home.Given, helper.knowsRepeat, helper.knowsArtists,
            helper.knowsCovers, helper.knowsStar, helper.knowsAdding, helper.knowsUpdates, helper.knowsStations, helper.saysMusicWentOn, helper.knowsUpNext,
            helper.saysWhatGoesBy, helper.goesStraight, helper.opensMusic, helper.knowsEditions, helper.namesEveryCover, helper.passesTheLevelOn,
            helper.passesTheMatchOn, helper.goesPast, helper.passesTheMasterOn, helper.tellsOfStations, helper.knowsLyrics,
        )
        // As it begins, the stand-in is the newest of them.
        assertTrue(has().all { it })
        for ((place, built) in StandInHelper.Built.entries.withIndex()) {
            helper.answerAs(built)
            assertEquals(List(has().size) { it < place }, has(), "helper ${built.word}")
            assertEquals(built >= StandInHelper.Built.Newer, helper.commit != null, "helper ${built.word}")
        }
        assertTrue(has().all { it })
    }

    @Test
    fun aChoiceEndsARepeatOfOneTrackAndTheStateSaysHowMusicsRepeatStands() {
        // The stand-in's clock, which the test moves on. A track that ends by itself is one the clock has run past.
        val ahead = java.util.concurrent.atomic.AtomicLong()
        val helper = helper(clock = { System.currentTimeMillis() + ahead.get() })
        val remote = connected(helper)
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun repeat() = remote.state?.music?.repeat
        fun nowPlaying() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).track?.title
        fun runOut() {
            // The length of the track that plays lands the clock as far into whatever follows it.
            val length = assertNotNull(remote.state?.track?.duration)
            ahead.addAndGet((length * 1000).toLong())
        }
        assertEquals(MusicRepeat.Off, repeat())

        // Somebody at the Mac sets Music to play the one track again and again, and the state says so.
        helper.change { repeat = "one" }
        remote.await("the state should say that Music repeats the one track") { repeat() == MusicRepeat.One }

        // A playlist chosen from the handset ends that before it plays, and goes on to its second track by itself.
        assertEquals(PlayStage.Playing, remote.play(playlists[1].item, shuffled = true).last().stage)
        val mixed = helper.change { songs.map { it.title } }
        remote.await("the state should say that Music's repeat is off") { repeat() == MusicRepeat.Off }
        assertTrue(said.any { it.startsWith("Music's repeat was at one, and was turned off") })
        remote.await("the first of the made-up order should be playing") { remote.state?.track?.title == mixed[0] }
        runOut()
        remote.await("the second of the order should follow by itself") { remote.state?.track?.title == mixed[1] }

        // The request sets it and changes nothing else: what plays goes on.
        assertIs<Outcome.Done>(remote.ask(Request.Repeat(MusicRepeat.All)))
        remote.await("the state should say that Music repeats everything") { repeat() == MusicRepeat.All }
        assertEquals(mixed[1], nowPlaying())
        assertEquals(Player.Playing, remote.state?.music?.player)

        // A repeat of everything is the listener's own, and a choice leaves it. So does a choice with the repeat off.
        assertEquals(PlayStage.Playing, remote.play(playlists[0].item).last().stage)
        assertEquals(MusicRepeat.All, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).music.repeat)

        // An album of the catalog ends a repeat of one too.
        assertIs<Outcome.Done>(remote.ask(Request.Repeat(MusicRepeat.One)))
        remote.await("the state should say One again") { repeat() == MusicRepeat.One }
        val timeOut = remote.search("time out", kind = SearchKind.Albums).single()
        assertEquals(PlayStage.Playing, remote.play(timeOut.item).last().stage)
        remote.await("the album should have ended the repeat of one") { repeat() == MusicRepeat.Off }

        // A Music that is not open is sent nothing, and a Music that was not read has no repeat to say.
        helper.change { quitMusic() }
        assertEquals(Errors.MUSIC_NOT_RUNNING, assertIs<Outcome.Refused>(remote.ask(Request.Repeat(MusicRepeat.One))).error.code)
        remote.await("the state should leave Music's repeat out") { remote.state?.music?.running == false && repeat() == null }
    }

    @Test
    fun aHelperBuiltBeforeItLookedAtRepeatPlaysTheOneTrackAgainAsTheOwnerHeard() {
        val ahead = java.util.concurrent.atomic.AtomicLong()
        val helper = helper(clock = { System.currentTimeMillis() + ahead.get() })
        val remote = connected(helper)
        helper.knowsRepeat = false
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        fun nowPlaying() = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).track?.title
        fun runOut() {
            val length = assertNotNull(remote.state?.track?.duration)
            ahead.addAndGet((length * 1000).toLong())
        }

        // Its state does not say how the repeat stands, and that is not taken for off.
        helper.change { repeat = "one" }
        assertNull(assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.State)).reply.state).music.repeat)
        // It does not know the request that sets it.
        val setting = assertIs<Outcome.Refused>(remote.ask(Request.Repeat(MusicRepeat.Off))).error
        assertEquals(Errors.BAD_REQUEST, setting.code)
        assertEquals("The helper does not know the request \"repeat\".", setting.message)
        assertTrue(setting.unknownRequest)

        // A playlist shuffled from the handset leaves Music's repeat at One. Its first track ends and begins again.
        assertEquals(PlayStage.Playing, remote.play(playlists[1].item, shuffled = true).last().stage)
        val mixed = helper.change { songs.map { it.title } }
        remote.await("the first of the made-up order should be playing") { remote.state?.track?.title == mixed[0] }
        runOut()
        assertEquals(mixed[0], nowPlaying())
        runOut()
        assertEquals(mixed[0], nowPlaying())
        assertEquals("one", helper.change { repeat })
        // A skip goes on to another track, which then plays again and again in its turn.
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        remote.await("a skip should go to the second") { remote.state?.track?.title == mixed[1] }
        runOut()
        assertEquals(mixed[1], nowPlaying())
    }

    @Test
    fun homeIsGivenInItsSectionsAndAnAlbumOfItIsOpenedAndPlayed() {
        val helper = helper()
        val remote = connected(helper)

        // The helper gives the lines it plays, and no section that is left with none. Those are albums of the catalog,
        // which a tap opens, and since helper 0.3.5 stations, which a tap plays.
        val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Picked for You", "Played Lately", "More Like Kind of Blue", "Stations for You"), home.sections.map { it.title })
        assertEquals("Because you played Kind of Blue", home.sections[2].reason)
        assertEquals(8, home.lines)
        assertEquals(8, home.offered)
        for (line in home.sections.flatMap { it.lines }) {
            assertTrue(if (line.kind == HomeKind.Album) line.opens else line.kind == HomeKind.Station && line.offered && !line.opens, line.title)
        }
        assertEquals(listOf(HomeKind.Station, HomeKind.Station), home.sections[3].lines.map { it.kind })
        assertTrue(said.any { it.startsWith("Home was asked for: 4 sections, 8 lines.") })

        // A helper built before stations gives the albums alone, as every helper did until Dec 25, 2026.
        helper.knowsStations = false
        val before = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Picked for You", "Played Lately", "More Like Kind of Blue"), before.sections.map { it.title })
        assertEquals(5, before.lines)
        for (line in before.sections.flatMap { it.lines }) assertTrue(line.kind == HomeKind.Album && line.opens, line.title)
        assertTrue(said.any { it.startsWith("Home was asked for: 3 sections, 5 lines.") })
        helper.knowsStations = true

        // Set to name what it does not play, it gives those lines with no reference: Apple Music's
        // playlists, and an album of the listener's own library.
        helper.home = StandInHelper.Home.Named
        val named = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Picked for You", "Played Lately", "More Like Kind of Blue", "Stations for You"), named.sections.map { it.title })
        assertEquals(11, named.lines)
        assertEquals(8, named.offered)
        assertEquals(listOf(HomeKind.Album, HomeKind.Playlist, HomeKind.Station), named.sections[0].lines.map { it.kind })
        assertEquals("The Stand-in's Editors", named.sections[0].lines[1].by)
        val ofTheLibrary = named.sections[2].lines[2]
        assertEquals("Somethin' Else", ofTheLibrary.title)
        assertEquals(HomeKind.Album, ofTheLibrary.kind)
        assertEquals(5, ofTheLibrary.trackCount)
        assertFalse(ofTheLibrary.offered)
        for (line in named.sections.flatMap { it.lines }) if (line.kind == HomeKind.Playlist) assertFalse(line.offered, line.title)
        assertTrue(said.any { it.startsWith("Home was asked for: 4 sections, 11 lines.") })

        // An album of Home is opened as one found by a search is, with the reference Home gave for it.
        val blueTrain = assertNotNull(home.sections[2].lines[0].album)
        assertEquals("Blue Train", blueTrain.title)
        val listing = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(blueTrain.item))).reply.album)
        assertEquals("John Coltrane", listing.artist)
        assertEquals(5, listing.tracks.size)
        // Its line counts two more than came, as a line does that counts music videos too. Nothing is missing, and nothing is said.
        assertEquals(7, blueTrain.trackCount)
        assertNull(Says.cameShort(listing.tracks.size, blueTrain.trackCount))
        // The next one's counts more than Apple's search service gives of an album, and that is said.
        val long = assertNotNull(home.sections[2].lines[1].album)
        val first = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Album(long.item))).reply.album)
        assertEquals("Apple Music lists 6 of this album's 206 tracks.", Says.cameShort(first.tracks.size, long.trackCount))
        // And it is played from its top, or from one of its tracks.
        assertEquals(PlayStage.Playing, remote.play(listing.item).last().stage)
        remote.await("Blue Train should be playing") { remote.state?.track?.title == "Blue Train" && remote.state?.music?.player == Player.Playing }
        assertEquals(PlayStage.Playing, remote.play(listing.tracks[2].item).last().stage)
        remote.await("the album's third track should be playing") { remote.state?.track?.title == "Locomotion" }

        // Home is Apple Music's to give and not Music's: it comes with Music closed.
        helper.change { quitMusic() }
        assertEquals(4, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home).sections.size)
        helper.home = StandInHelper.Home.Given
        assertEquals(4, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home).sections.size)
    }

    @Test
    fun whatMusicTurnsATrackToByItselfComesWithTheStateAndIsAStationsAlone() {
        val helper = helper()
        val remote = connected(helper)
        helper.stationsKept = true
        fun level(): Int? = remote.state?.music?.soundCheckLevel
        // The stand-in begins with an album, whose tracks Music leaves alone.
        assertEquals(100, level())
        assertNull(remote.state?.turnedTo)

        val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(PlayStage.Playing, remote.play(assertNotNull(home.sections[0].lines.single().item)).last().stage)
        // Each track of a station has a number of its own.
        val levels = ArrayList<Int?>()
        for (track in Shelf.stations.getValue(Shelf.KEPT_STATION).tracks) {
            remote.await("the station should play \"${track.title}\"") { remote.state?.track?.title == track.title }
            levels.add(level())
            assertEquals(level().takeIf { it != 100 }, remote.state?.turnedTo)
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }
        assertTrue(levels.all { it != null } && levels.toSet().size > 2, "$levels")

        // A track put next has Music leave the one that plays alone, at once.
        assertEquals(PlayStage.Playing, remote.play(assertNotNull(home.sections[4].lines[0].item)).last().stage)
        remote.await("the other station should be playing") { remote.state?.track?.album == "Blue Train" }
        while (level() == 100) {
            val before = remote.state?.track?.title
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            remote.await("the station should go on") { remote.state?.track.let { it != null && it.title != before } }
        }
        val title = remote.state?.track?.title
        val found = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Search("take five", SearchScope.Catalog, SearchKind.Songs, 25))).reply.results)
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(assertNotNull(found.first().item))))
        remote.await("the track should be left alone") { level() == 100 }
        assertEquals(title, remote.state?.track?.title)

        // While nothing plays there is no format, and nothing beside it.
        helper.change { levelOfAll = 58 }
        remote.await("the level should be the one that was set") { remote.state?.turnedTo == 58 }
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Pause)))
        remote.await("Music should be paused") { remote.state?.music?.player == Player.Paused }
        assertEquals(58, level())
        assertNull(remote.state?.turnedTo)

        // A RateCue up to 0.10.2 does not say it, and a helper up to 0.3.13 does not pass it on. Neither is a level of 100.
        helper.change { saysLevel = false }
        remote.await("RateCue should not say it") { level() == null }
        helper.change { saysLevel = true }
        remote.await("RateCue should say it") { level() == 58 }
        helper.answerAs(StandInHelper.Built.EveryLine)
        helper.change { volume = 90 }
        remote.await("the helper should not pass it on") { remote.state?.music?.volume == 90 }
        assertNull(level())
    }

    @Test
    fun aSongPutNextWhileAStationPlaysMakesTheMusicLouderByWhatWasSaidBefore() {
        val helper = helper()
        val remote = connected(helper)
        helper.stationsKept = true
        fun state(): RemoteState = assertNotNull(remote.state)
        fun level(): Int? = state().music.soundCheckLevel
        // An album gets no louder, and is not taken for a station.
        assertNull(LouderNext.asks(state()))
        assertNull(state().music.station)

        val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(PlayStage.Playing, remote.play(assertNotNull(home.sections[0].lines.single().item)).last().stage)
        remote.await("the helper should say that a station plays") { state().music.station == true }
        while (LouderNext.asks(state()) == null) {
            val before = state().track?.title
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            remote.await("the station should go on") { remote.state?.track.let { it != null && it.title != before } }
        }
        val asked = assertNotNull(LouderNext.asks(state()))
        assertEquals((20 * log10(100.0 / assertNotNull(level()))).roundToInt(), asked.decibels)

        // Nobody has read the level yet, as in a track's first moments. The station is what there is to go by.
        helper.change { saysLevel = false }
        remote.await("the level should not be known") { level() == null }
        val unknown = assertNotNull(LouderNext.asksAgain(asked, state()))
        assertNull(unknown.decibels)
        assertNull(LouderNext.asksAgain(unknown, state()))
        helper.change { saysLevel = true }
        remote.await("the level should be known") { level() != null }

        // It gets louder by as much as was said, and by no more for a second song.
        val song = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Search("take five", SearchScope.Catalog, SearchKind.Songs, 25))).reply.results).first()
        assertIs<Outcome.Done>(remote.ask(Request.PlayNext(assertNotNull(song.item))))
        remote.await("the track should be left alone") { level() == 100 }
        assertNull(LouderNext.asks(state()))
        assertNull(LouderNext.asksAgain(asked, state()))

        // Something else is chosen, and no station plays any more.
        assertEquals(PlayStage.Playing, remote.play(assertNotNull(song.item)).last().stage)
        remote.await("no station should be said to play") { state().track != null && state().music.station == null }
    }

    @Test
    fun howATrackWasMasteredComesWithTheStateForAnAlbumToo() {
        val helper = helper()
        val remote = connected(helper)
        helper.stationsKept = true
        // It is there for the track at once, and counts while Music plays, as the level does.
        assertNotNull(remote.state?.master)
        assertNull(remote.state?.mastered)
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("the album should be playing") { remote.state?.mastered != null }
        assertEquals(100, remote.state?.music?.soundCheckLevel)

        // Music brings the tracks of a station to one loudness, so what it turns each of them to goes with its master.
        val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(PlayStage.Playing, remote.play(assertNotNull(home.sections[0].lines.single().item)).last().stage)
        val praised = ArrayList<Boolean>()
        val tracks = Shelf.stations.getValue(Shelf.KEPT_STATION).tracks
        for (track in tracks) {
            remote.await("the station should play \"${track.title}\"") { remote.state?.track?.title == track.title }
            val state = assertNotNull(remote.state)
            val turned = 20 * log10(assertNotNull(state.music.soundCheckLevel) / 100.0)
            assertEquals(-16.0, assertNotNull(state.mastered).loudness + turned, 0.1, track.title)
            praised.add(Loudness.praises(state))
            if (track !== tracks.last()) assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
        }
        // Some of them are dynamic masters, and some are not.
        assertEquals(setOf(true, false), praised.toSet(), "$praised")

        // The numbers are RateCue's. A master as loud as this one has Music turn it down to 32%.
        helper.change { masterOfAll = World.Master(-6.0, 0.84375, -2.5) }
        remote.await("the master should be the one that was set") { remote.state?.master == RemoteState.Master(-6.0, 0.84375, -2.5) }
        assertEquals(32, remote.state?.turnedTo)
        assertEquals("Loudness war: −6 LUFS · 22.3 of 24 bits", Loudness.callOut(assertNotNull(remote.state)))
        // The peaks may be missing.
        helper.change { masterOfAll = World.Master(-23.0) }
        remote.await("the master should have no peaks") { remote.state?.master == RemoteState.Master(-23.0, null, null) }

        // A RateCue up to 0.11.3 does not say it, and a helper up to 0.3.17 does not pass it on.
        helper.change { saysMaster = false }
        remote.await("RateCue should not say it") { remote.state?.master == null }
        helper.change { saysMaster = true }
        remote.await("RateCue should say it") { remote.state?.master != null }
        helper.answerAs(StandInHelper.Built.GoesPast)
        helper.change { volume = 90 }
        remote.await("the helper should not pass it on") { remote.state?.music?.volume == 90 }
        assertNull(remote.state?.master)
        assertNotNull(remote.state?.music?.soundCheckLevel)
    }

    @Test
    fun whetherTheDeviceHasTheTracksFormatIsRateCuesWord() {
        val helper = helper()
        val remote = connected(helper)
        fun device(): RemoteState.Device? = remote.state?.device
        // While nothing plays RateCue does not say.
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertNull(device()?.match)
        assertNull(device()?.matchText)

        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("the device should have the track's format") { device()?.match == DeviceMatch.Matches }
        assertEquals("Device matches the track format", device()?.matchText)
        val format = assertNotNull(remote.state?.format?.text)
        assertEquals(format, device()?.let(FormatWords::device))

        // A device that stays where it is while the tracks go on to another format.
        helper.change { deviceStays = true }
        helper.change { handOver(World.lined(Shelf.mixed())); transport("play", null) }
        remote.await("the first of the sixty should be playing") { remote.state?.track?.title == Shelf.mixed().first().title }
        while (remote.state?.format?.rateHz == device()?.rateHz) {
            val before = remote.state?.track?.title
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            remote.await("the next track should be there") { remote.state?.track.let { it != null && it.title != before } }
        }
        assertEquals(DeviceMatch.Differs, device()?.match)
        assertEquals("Device is at $format; track is ${remote.state?.format?.text}", device()?.matchText)
        assertEquals(DeviceWatch.Said(null, device()?.matchText), DeviceWatch.behindTheTap(assertNotNull(remote.state), false))
        helper.change { deviceStays = false }
        remote.await("the device should follow") { device()?.match == DeviceMatch.Matches }

        // An estimate is not held against the device.
        helper.change { report = World.Report.Estimated }
        remote.await("RateCue should not be sure") { remote.state?.format?.confirmed == false }
        assertNull(device()?.match)
        helper.change { report = World.Report.DecoderConfirmed }
        remote.await("RateCue should be sure again") { device()?.match == DeviceMatch.Matches }

        // A device that offers one depth alone is at the track's rate with it, and RateCue has nothing to change.
        // From its 0.11.5 its words say what the device has. The app shows them as they come, with the device's format before them.
        val depth = assertNotNull(remote.state?.format?.bitDepth)
        val offered = if (depth == 16) 24 else 16
        helper.change { deviceOffers = offered }
        remote.await("the device should have its own depth") { device()?.bitDepth == offered }
        assertEquals(DeviceMatch.Matches, device()?.match)
        assertEquals("Device has the track's sample rate, with $offered bits for the track's $depth", device()?.matchText)
        assertEquals(
            DeviceWatch.Said(device()?.let(FormatWords::device), device()?.matchText),
            DeviceWatch.behindTheTap(assertNotNull(remote.state), false),
        )
        // One that does not say its depth has none in the state, and the words say that it is not known.
        helper.change { deviceSaysDepth = false }
        remote.await("the device should say no depth") { device().let { it != null && it.bitDepth == null } }
        assertEquals(DeviceMatch.Matches, device()?.match)
        assertEquals("Device has the track's sample rate; its bit depth is not known", device()?.matchText)
        helper.change { deviceOffers = null; deviceSaysDepth = true }
        remote.await("the device should have the track's format again") { device()?.matchText == "Device matches the track format" }

        // With the option for it on, a track that Music turns down has the device at 24 bits, which RateCue means.
        while (remote.state?.format?.bitDepth != 16) {
            val before = remote.state?.track?.title
            assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Next)))
            remote.await("the next track should be there") { remote.state?.track.let { it != null && it.title != before } }
        }
        helper.change { levelOfAll = 58 }
        remote.await("Music should turn the track down") { remote.state?.turnedTo == 58 }
        assertEquals(DeviceMatch.Matches, device()?.match)
        helper.change { makesRoom = true }
        remote.await("the device should have room") { device()?.match == DeviceMatch.OnPurpose }
        assertEquals(24, device()?.bitDepth)
        assertEquals(
            "Device is at ${device()?.let(FormatWords::device)}, with room for Music's changes of level; track is ${remote.state?.format?.text}",
            device()?.matchText,
        )
        helper.change { makesRoom = false }
        remote.await("the device should have the track's own depth") { device()?.match == DeviceMatch.Matches }

        // A RateCue up to 0.11.0 does not say it, and a helper up to 0.3.14 does not pass it on. Neither is a match.
        helper.change { saysMatch = false }
        remote.await("RateCue should not say it") { device()?.match == null }
        assertNull(device()?.matchText)
        helper.change { saysMatch = true }
        remote.await("RateCue should say it") { device()?.match == DeviceMatch.Matches }
        helper.answerAs(StandInHelper.Built.Levels)
        helper.change { volume = 90 }
        remote.await("the helper should not pass it on") { remote.state?.music?.volume == 90 }
        assertNull(device()?.match)
        assertEquals(58, remote.state?.turnedTo)
    }

    @Test
    fun aStationKeptAtTheMacComesFirstAndIsPlayedByItsReferenceInTwoStages() {
        val helper = helper()
        val remote = connected(helper)
        helper.stationsKept = true

        // The helper's own section stands before Apple Music's, under the helper's title for it.
        val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Your stations", "Picked for You", "Played Lately", "More Like Kind of Blue", "Stations for You"), home.sections.map { it.title })
        assertNull(home.note)
        val kept = home.sections[0].lines.single()
        assertEquals(HomeKind.Station, kept.kind)
        assertEquals("The Stand-in's Station", kept.title)
        val station = assertNotNull(kept.item)

        // Nothing is looked up for a station, so there is no `opening`: it starts, and it plays.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(station).map { it.stage })
        remote.await("the station should be playing") { remote.state?.track?.album == "Kind of Blue" && remote.state?.music?.player == Player.Playing }
        assertTrue(said.any { it == "A station was chosen." })
        // The log does not say which: a listener's own station stands for the listener.
        assertFalse(said.any { "ra." in it || kept.title in it })

        // For the station that is on already Music starts nothing anew. The helper waits for a change, and then says so in its own words,
        // with a reason of its own, since nothing went wrong.
        helper.stationWait = 300
        val again = remote.play(station)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Failed), again.map { it.stage })
        val failed = again.last()
        assertEquals(Errors.MUSIC_WENT_ON, failed.reason)
        assertEquals("Music goes on with what it was playing. It does that when the station chosen is on already.", failed.message)
        assertEquals("Kind of Blue", failed.playingInstead?.album)
        assertEquals(Player.Playing, remote.state?.music?.player)

        // Helper 0.3.5, the first with stations, says the same words with the reason of every other failure.
        helper.saysMusicWentOn = false
        val asFailure = remote.play(station).last()
        assertEquals(listOf(PlayStage.Failed, Errors.PLAY_FAILED, StandInHelper.STATION_IS_ON), listOf(asFailure.stage, asFailure.reason, asFailure.message))
        assertEquals(Player.Playing, remote.state?.music?.player)
        helper.saysMusicWentOn = true

        // Another station takes its place, and so does the first one after that.
        val other = assertNotNull(home.sections[4].lines[0].item)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(other).map { it.stage })
        remote.await("the other station should be playing") { remote.state?.track?.album == "Blue Train" }
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(station).map { it.stage })

        // An album chosen ends the station, so the station chosen after it starts anew.
        val album = assertNotNull(home.sections[1].lines[0].album)
        assertEquals(PlayStage.Playing, remote.play(album.item).last().stage)
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(station).map { it.stage })

        // A station is no one track, and has neither an order nor a list.
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.PlayNext(station))).error.code)
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.PlayShuffled(station))).error.code)
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.Album(station))).error.code)

        // Music's shuffle is left as it is, and a repeat of one track is ended, as for every choice.
        // While the station plays, Music says that its shuffle is off.
        helper.change { shuffle = true; repeat = "one" }
        assertEquals(PlayStage.Playing, remote.play(other).last().stage)
        remote.await("the repeat should be off") { remote.state?.music?.repeat == MusicRepeat.Off }
        assertEquals(true, helper.change { shuffle })
        assertEquals(false, remote.state?.music?.shuffle)

        // A helper built before stations keeps none, and refuses a play that names one.
        helper.knowsStations = false
        val before = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Picked for You", "Played Lately", "More Like Kind of Blue"), before.sections.map { it.title })
        assertEquals(Errors.BAD_REQUEST, assertIs<Outcome.Refused>(remote.ask(Request.Play(station))).error.code)
    }

    @Test
    fun whereApplesPartIsMissingTheStationKeptAtTheMacIsGivenAloneWithANoteOfWhy() {
        val helper = helper()
        val remote = connected(helper)
        helper.stationsKept = true

        fun alone(): HomeListing {
            val home = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
            assertEquals(listOf("Your stations"), home.sections.map { it.title })
            assertEquals(1, home.offered)
            return home
        }

        // Each refusal comes as the note, in the refusal's words.
        helper.home = StandInHelper.Home.Off
        assertEquals("Apple Music's Home is off at the Mac. A search needs none of it.", alone().note)
        helper.home = StandInHelper.Home.NotAllowed
        assertEquals("macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music.", alone().note)
        helper.home = StandInHelper.Home.NoAnswer
        assertEquals("Apple Music did not answer.", alone().note)
        // But for a helper Apple does not know: the refusal says that there is no Home at all, and here there is some.
        helper.home = StandInHelper.Home.NotKnownToApple
        val notKnown = alone()
        assertEquals("Apple Music's own picks are not here yet: Apple does not know this helper. Nothing is wrong at the Mac.", notKnown.note)

        // The start page has the station first, the playlists after it, and the note at its end, where a tap asks again.
        val playlists = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Playlists)).reply.playlists)
        val page = StartPage.rows(notKnown, playlists, "Playlists", notKnown.note, asks = true)
        assertEquals(StartRow.Title("Your stations", null), page[0])
        assertEquals("The Stand-in's Station", assertIs<StartRow.Line>(page[1]).line.title)
        assertEquals(StartRow.Title("Playlists", null), page[2])
        assertEquals(StartRow.Last(assertNotNull(notKnown.note), asks = true), page.last())

        // The station plays all the same: it takes nothing of Apple that the helper asks for.
        assertEquals(listOf(PlayStage.Starting, PlayStage.Playing), remote.play(assertNotNull(notKnown.sections[0].lines[0].item)).map { it.stage })

        // With nothing in Apple Music's part the station stands alone, and nothing is said of it.
        helper.home = StandInHelper.Home.Empty
        val empty = assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home)
        assertEquals(listOf("Your stations"), empty.sections.map { it.title })
        assertNull(empty.note)

        // With none kept the refusals are the answer, as they were.
        helper.stationsKept = false
        helper.home = StandInHelper.Home.Off
        assertEquals(Errors.HOME_NOT_ALLOWED, assertIs<Outcome.Refused>(remote.ask(Request.Home)).error.code)
    }

    @Test
    fun aHelperBuiltBeforeHomeSaysItDoesNotKnowItAndOneThatCannotGiveItSaysWhy() {
        val helper = helper()
        val remote = connected(helper)

        helper.home = StandInHelper.Home.Unknown
        val unknown = assertIs<Outcome.Refused>(remote.ask(Request.Home)).error
        assertEquals(Errors.BAD_REQUEST, unknown.code)
        assertTrue(unknown.unknownRequest)
        // The app then says how to search, and that Home is not there.
        assertEquals("Search for songs, albums or artists. Home is not here: the helper on the Mac does not have it yet.", Says.noHome(older = true))

        // Home is off until it is turned on at the Mac. The helper says so, and the app says it after the words for searching.
        helper.home = StandInHelper.Home.Off
        val off = assertIs<Outcome.Refused>(remote.ask(Request.Home)).error
        assertEquals(Errors.HOME_NOT_ALLOWED, off.code)
        assertFalse(off.unknownRequest)
        assertEquals("Apple Music's Home is off at the Mac. A search needs none of it.", off.message)
        assertEquals(
            "Search for songs, albums or artists. Apple Music's Home is off at the Mac. A search needs none of it.",
            Says.noHome(off.message),
        )

        // Turned on, it still waits for macOS to let the helper use Apple Music.
        helper.home = StandInHelper.Home.NotAllowed
        val notAllowed = assertIs<Outcome.Refused>(remote.ask(Request.Home)).error
        assertEquals(Errors.HOME_NOT_ALLOWED, notAllowed.code)
        assertEquals("macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music.", notAllowed.message)

        // Apple does not know the helper yet, as on the Hi-Fi Mac on Dec 23, 2026: no Home, and nothing to be done about it at the Mac.
        helper.home = StandInHelper.Home.NotKnownToApple
        val notKnown = assertIs<Outcome.Refused>(remote.ask(Request.Home)).error
        // The helper says it as it says a Home that is off, and not as a failure: a search needs none of it.
        assertEquals(Errors.HOME_NOT_ALLOWED, notKnown.code)
        assertEquals("Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac.", notKnown.message)
        assertEquals("Search for songs, albums or artists. ${notKnown.message}", Says.noHome(notKnown.message))

        helper.home = StandInHelper.Home.NoAnswer
        val noAnswer = assertIs<Outcome.Refused>(remote.ask(Request.Home)).error
        assertEquals(Errors.HOME_UNAVAILABLE, noAnswer.code)
        assertEquals("Apple Music did not answer.", noAnswer.message)

        // The helper's words for Home are for a phone's screen: 135 letters at most, and no command in them.
        for (words in listOf(off.message, notAllowed.message, notKnown.message, noAnswer.message)) {
            assertTrue(words.length <= 135, words)
            assertFalse("--" in words || "ratecue-remote-helper" in words, words)
        }

        helper.home = StandInHelper.Home.Empty
        assertEquals(emptyList(), assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home).sections)

        // None of it touched Music, and searching goes on as before.
        assertEquals("Take Five", remote.state?.track?.title)
        assertEquals(Player.Paused, remote.state?.music?.player)
        assertEquals(1, remote.search("take five").size)
        helper.home = StandInHelper.Home.Given
        assertEquals(8, assertNotNull(assertIs<Outcome.Done>(remote.ask(Request.Home)).reply.home).lines)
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
        assertEquals(0, helper.connected(), "The token was never sent: no remote said hello.")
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
        assertEquals(pairing.check, shown.checkNumber, "The remote shows the number the Mac shows.")
    }

    /** What becomes of digits typed in the app, where helpers may be at any of these places. */
    private fun typed(digits: String, vararg places: Endpoint): PairingRound.Ended {
        val typed = assertNotNull(TypedCode.read(digits), digits)
        val timer = SerialTimer()
        try {
            val came = ArrayBlockingQueue<PairingRound.Ended>(1)
            val tried = places.map { PairingRound.Place(it.copy(certificate = null, typed = typed)) }
            timer.run { PairingRound(tried, { to -> HelperLine({ to }, timer::run, timer::tick) }, timer, Proof.Code(typed.code), "Test remote") { came.put(it) }.start() }
            return came.poll(15, TimeUnit.SECONDS) ?: fail("The pairing never ended.")
        } finally {
            timer.shutDown()
        }
    }

    /** A place on this computer where nothing answers. */
    private fun nobody(): Endpoint = java.net.ServerSocket(0).use { Endpoint("127.0.0.1", it.localPort, null) }

    @Test
    fun twelveTypedDigitsNameTheHelperAndLeaveNothingToCompare() {
        val helper = helper()
        val pairing = helper.openPairing()
        assertEquals(12, pairing.digits.length)
        assertTrue(pairing.digits.startsWith(pairing.code))
        val ended = typed(pairing.digits, endpoint(helper))
        assertIs<PairingAttempt.Result.Paired>(ended.result)
        assertEquals(helper.fingerprint, ended.shown)
        assertEquals(listOf("Test remote"), helper.handsets().map { it.name })
        // The code is good once, and no digit of it can be mistyped where the last six fit.
        assertEquals(PairingAttempt.Result.Refused(Errors.UNAUTHORIZED, "No pairing is open for this."), typed(pairing.digits, endpoint(helper)).result)
    }

    @Test
    fun whateverTheDigitsDoNotNameIsSentNothing() {
        val helper = helper()
        val pairing = helper.openPairing()
        // Another that answers in the helper's place and has a pairing open too, which five wrong tries would end.
        val another = helper()
        val its = another.openPairing()
        repeat(6) {
            val ended = typed(pairing.digits, endpoint(another))
            assertEquals(PairingAttempt.Result.Failed(HelperLine.NOT_THE_NAMED_HELPER), ended.result)
            assertNull(ended.shown, "Its certificate was not taken.")
        }
        // A digit mistyped, in either half, is found before anything is sent, and is no wrong try at the right helper.
        for (at in listOf(0, 2, 5, 6, 8, 11)) {
            val mistyped = pairing.digits.replaceRange(at, at + 1, if (pairing.digits[at] == '9') "0" else "9")
            assertEquals(PairingAttempt.Result.Failed(HelperLine.NOT_THE_NAMED_HELPER), typed(mistyped, endpoint(helper)).result, "The digit ${at + 1}.")
        }
        assertEquals(emptyList(), helper.handsets() + another.handsets())
        assertIs<PairingAttempt.Result.Paired>(typed(its.digits, endpoint(another)).result)
        assertIs<PairingAttempt.Result.Paired>(typed(pairing.digits, endpoint(helper)).result)
    }

    @Test
    fun ofSeveralHelpersTheOneThatTheDigitsNameIsPairedWith() {
        val first = helper()
        val second = helper()
        first.openPairing()
        val pairing = second.openPairing()
        val ended = typed(pairing.digits, nobody(), endpoint(first), endpoint(second))
        assertIs<PairingAttempt.Result.Paired>(ended.result)
        assertEquals(second.port, ended.with.at.port)
        assertEquals(second.fingerprint, ended.shown)
        assertEquals(emptyList(), first.handsets())
        // What the named one answers is the end, whatever the others say.
        val again = typed(pairing.digits, endpoint(second), endpoint(first), nobody())
        assertEquals(PairingAttempt.Result.Refused(Errors.UNAUTHORIZED, "No pairing is open for this."), again.result)
        assertEquals(second.port, again.with.at.port)
        assertEquals(emptyList(), again.away)
    }

    @Test
    fun aHelperThatGivesNoAnswerCostsNoTime() {
        val helper = helper()
        // As a Mac that sleeps: the connection is made, and nothing is said over it.
        java.net.ServerSocket(0, 50, java.net.InetAddress.getByName("127.0.0.1")).use { sleeper ->
            val silent = Endpoint("127.0.0.1", sleeper.localPort, null)
            val pairing = helper.openPairing()
            val before = System.nanoTime()
            val ended = typed(pairing.digits, silent, silent, silent, endpoint(helper))
            assertIs<PairingAttempt.Result.Paired>(ended.result)
            assertTrue(System.nanoTime() - before < HelperLine.CONNECT_WITHIN * 1_000_000, "The three that do not answer were not waited for.")
        }
    }

    @Test
    fun aHelperThatWasFoundTwiceIsSentTheCodeOnce() {
        val helper = helper()
        repeat(8) {
            val pairing = helper.openPairing()
            assertIs<PairingAttempt.Result.Paired>(typed(pairing.digits, endpoint(helper), endpoint(helper), endpoint(helper)).result)
        }
        assertEquals(8, helper.handsets().size)
        assertEquals(0, said.count { it == "A pairing was refused." }, "The code came a second time.")
    }

    @Test
    fun whereTheNamedHelperIsNotAmongThemItIsSaidOfOneThatAnsweredAndWhichDidNot() {
        val another = helper()
        val away = nobody()
        val digits = TypedCode("123456", Fingerprint.of(StandInHelper.newIdentity().certificate.encoded)).digits
        for (places in listOf(arrayOf(endpoint(another), away), arrayOf(away, endpoint(another)))) {
            val ended = typed(digits, *places)
            assertEquals(PairingAttempt.Result.Failed(HelperLine.NOT_THE_NAMED_HELPER), ended.result)
            assertEquals(listOf(away.port), ended.away.map { it.at.port })
        }
        assertEquals(PairingAttempt.Result.Failed(HelperLine.CANNOT_BE_REACHED), typed(digits, away, nobody()).result)
    }

    /** Something with a helper's certificate that is connected to, reads what it is asked, says `words` and hangs up. */
    private fun <T> saying(words: String, then: (at: Endpoint, certificate: Fingerprint) -> T): T {
        val identity = StandInHelper.newIdentity()
        val tls = HandshakeCertificates.Builder().heldCertificate(identity).build().sslContext().serverSocketFactory
        return tls.createServerSocket(0, 50, java.net.InetAddress.getByName("127.0.0.1")).use { there ->
            thread(isDaemon = true) {
                there.accept().use {
                    val asked = it.getInputStream().bufferedReader()
                    while (!asked.readLine().isNullOrEmpty()) Unit
                    it.getOutputStream().write(words.toByteArray())
                }
            }
            then(Endpoint("127.0.0.1", there.localPort, null), Fingerprint.of(identity.certificate.encoded))
        }
    }

    @Test
    fun theNamedHelperThatRefusesTheConnectionIsNoMistypedDigit() {
        saying("HTTP/1.1 503 Service Unavailable\r\nContent-Length: 0\r\n\r\n") { full, certificate ->
            val ended = typed(TypedCode("123456", certificate).digits, endpoint(helper()), full)
            assertEquals(PairingAttempt.Result.Failed(HelperLine.REFUSED_THE_CONNECTION), ended.result)
            assertEquals(full.port, ended.with.at.port)
        }
    }

    @Test
    fun aHelperThatWasReachedAndThenLostIsToldFromOneThatCouldNotBeReached() {
        // The words are the same, and only of the second is the network the first thing to look at.
        saying("") { lost, certificate ->
            val digits = TypedCode("123456", certificate).digits
            val ended = typed(digits, lost)
            assertEquals(PairingAttempt.Result.Failed(HelperLine.CANNOT_BE_REACHED), ended.result)
            assertEquals(certificate, ended.shown)
            val never = typed(digits, nobody())
            assertEquals(PairingAttempt.Result.Failed(HelperLine.CANNOT_BE_REACHED), never.result)
            assertNull(never.shown)
        }
    }

    @Test
    fun sixTypedDigitsGoTheOldWayWithTheCheckNumberToCompare() {
        val helper = helper()
        val pairing = helper.openPairing()
        val ended = typed(pairing.code, endpoint(helper))
        assertIs<PairingAttempt.Result.Paired>(ended.result)
        assertEquals(pairing.check, assertNotNull(ended.shown).checkNumber)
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
    fun aHelperThatCannotReadItsListOfRemotesIsAskedAgainWithThePairingThereIs() {
        val helper = helper()
        val remote = connected(helper)
        helper.readsItsList = false
        helper.cut()
        remote.await("the remote should have been told why it is not let in") { (remote.link as? Link.Looking)?.why == StandInHelper.LIST_NOT_READ }
        assertNull(remote.state)
        assertEquals("${StandInHelper.LIST_NOT_READ} Looking for it…", Says.link(remote.link, "the helper"))
        assertFalse(Link.Removed in remote.links, "It was not removed, and is not told so.")

        // The helper can read it again, and lets the remote in at one of its next tries.
        helper.readsItsList = true
        remote.await("the remote should be connected again", within = 10_000) { remote.link is Link.Connected && remote.state != null }
        assertEquals(1, helper.handsets().size, "Nobody had to pair again.")
    }

    @Test
    fun aHelperThatCannotWriteItsListOfRemotesPairsNoneAndSaysWhy() {
        val helper = helper()
        helper.writesItsList = false
        val secret = Proof.Secret(helper.openPairing().secret)
        val refused = assertIs<PairingAttempt.Result.Refused>(pair(endpoint(helper), secret).result)
        // Under any name but "unauthorized" the app says the helper's words alone, and nothing of a code that may be mistyped.
        assertEquals(Errors.HANDSETS_UNAVAILABLE, refused.code)
        assertEquals(StandInHelper.LIST_NOT_WRITTEN, refused.message)
        assertEquals(0, helper.handsets().size)

        // That pairing is over, and one opened once the list can be written goes through.
        helper.writesItsList = true
        assertEquals(Errors.UNAUTHORIZED, assertIs<PairingAttempt.Result.Refused>(pair(endpoint(helper), secret).result).code)
        assertIs<PairingAttempt.Result.Paired>(pair(endpoint(helper), Proof.Secret(helper.openPairing().secret)).result)
        assertEquals(1, helper.handsets().size)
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

    /**
     * As an update puts a new helper on the Mac while a remote waits for an answer. The question is
     * over with the old one and is said to be so once, and the new one is found with nobody's help.
     * The music went on meanwhile, and the remote has it where it is.
     */
    @Test
    fun aHelperThatIsReplacedInTheMiddleOfAQuestionIsFoundAgainAndTheMusicIsWhereItIs() {
        val helper = helper()
        val remote = connected(helper)
        assertIs<Outcome.Done>(remote.ask(Request.Seek(100.0)))
        assertIs<Outcome.Done>(remote.ask(Request.Transport(TransportAction.Play)))
        remote.await("Music should be playing") { remote.state?.music?.player == Player.Playing }
        val from = assertNotNull(remote.position())
        val began = System.nanoTime()

        // The service has the words after five seconds, and the old helper is not there any more by then.
        helper.wordsTake = 5_000
        val track = assertNotNull(remote.state?.track?.artwork)
        val ended = java.util.concurrent.CopyOnWriteArrayList<Outcome>()
        remote.timer.run { remote.request(Request.Lyrics(track, listOf(LyricsWatch.LRCLIB))) { ended.add(it) } }
        remote.await("the service should have been asked") { helper.lookups == 1 }
        helper.replace(away = 700)
        remote.await("the new helper should have been found") { remote.links.count { it is Link.Connected } == 2 && remote.state != null }
        assertEquals(Link.Looking(1, "The helper has stopped."), remote.links.dropWhile { it !is Link.Connected }.first { it is Link.Looking })

        val position = assertNotNull(remote.position())
        val gone = (System.nanoTime() - began) / 1e9
        assertTrue(position - from - gone in -0.25..0.25, "The music went on for $gone s, from $from, and the remote has it at $position.")
        assertEquals(track, remote.state?.track?.artwork)

        // The new one was asked nothing yet, and looks the words up itself.
        assertEquals(1, helper.lookups)
        helper.wordsTake = 50
        assertIs<Outcome.Done>(remote.ask(Request.Lyrics(track, listOf(LyricsWatch.LRCLIB))))
        assertEquals(2, helper.lookups)
        assertEquals<List<Outcome>>(listOf(Outcome.Lost(connected = false, sent = true)), ended)
    }

    /**
     * A helper that falls over says no goodbye, and neither does one that macOS ends because what it
     * is in the middle of takes too long. Another is started then. The remote finds it as it finds
     * any, and the choice that the old one had begun with is not begun again by anybody.
     */
    @Test
    fun aHelperThatFallsInTheMiddleOfAChoiceIsFoundAgainAndTheChoiceIsNotMadeAgain() {
        val helper = helper()
        val remote = connected(helper)
        val album = remote.search("blue train", kind = SearchKind.Albums).single()
        helper.pace = 600
        remote.choose(album.item)
        remote.await("the helper should have begun with it") { remote.plays.isNotEmpty() }
        helper.replace(away = 700, falls = true)
        remote.await("the new helper should have been found") { remote.links.count { it is Link.Connected } == 2 && remote.state != null }
        assertEquals(Link.Looking(1, HelperLine.CANNOT_BE_REACHED), remote.links.dropWhile { it !is Link.Connected }.first { it is Link.Looking })

        // Time enough for every step that the old one had left to do.
        Thread.sleep(2_500)
        assertEquals("Take Five", remote.state?.track?.title)
        assertFalse(remote.plays.any { it.ends }, "Nobody says how it ended: ${remote.plays}")
        assertEquals(1, said.count { Regex("Play \\d+: opening\\.") in it }, "It is not begun again: $said")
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
    fun noNameIsLookedUpAndNoAddressOutsideTheHomeNetworkIsGoneTo() {
        val helper = helper()
        val pairing = helper.openPairing()
        // The second is this computer's address with an escape after it: undone, the whole is a name.
        for (host in listOf("localhost", "127.0.0.1%2elocalhost", "127.0.0.1%2eevil.example", "Hi-Fi-Mac.local", "203.0.113.9", "")) {
            val began = System.nanoTime()
            val refused = pair(Endpoint(host, helper.port, null), Proof.Code(pairing.code))
            assertEquals(PairingAttempt.Result.Failed(HelperLine.ADDRESS_NOT_KNOWN), refused.result, host)
            assertTrue(System.nanoTime() - began < 1_000_000_000, "$host was refused with nothing asked of the network.")
        }
        assertEquals(emptyList(), helper.handsets())
        assertIs<PairingAttempt.Result.Paired>(pair(Endpoint("127.0.0.1", helper.port, null), Proof.Code(pairing.code)).result)
    }

    @Test
    fun aFailureIsPutInWordsForTheScreen() {
        assertEquals(HelperLine.CANNOT_BE_REACHED, HelperLine.words(java.net.ConnectException("refused"), null))
        assertEquals(HelperLine.CANNOT_BE_REACHED, HelperLine.words(java.net.SocketTimeoutException("timeout"), null))
        assertEquals(HelperLine.NOT_SECURE, HelperLine.words(javax.net.ssl.SSLHandshakeException("no cipher"), null))
        val notTheHelper = javax.net.ssl.SSLHandshakeException("handshake")
        notTheHelper.initCause(java.security.cert.CertificateException(HelperTrust.NOT_THE_HELPER))
        assertEquals(HelperLine.NOT_THE_PAIRED_HELPER, HelperLine.words(notTheHelper, null))
        val notNamed = javax.net.ssl.SSLHandshakeException("handshake")
        notNamed.initCause(java.security.cert.CertificateException(HelperTrust.NOT_NAMED))
        assertEquals(HelperLine.NOT_THE_NAMED_HELPER, HelperLine.words(notNamed, null))
    }

    @Test
    fun aTryThatNeverLeftTheDeviceIsKnownByTheSystemsWords() {
        // As an Android whose routes are gone has it, with the library's own words around it.
        val inside = java.net.ConnectException("failed to connect to /192.168.7.20 (port 47826) after 4000ms: connect failed: ENETUNREACH (Network is unreachable)")
        val around = java.net.ConnectException("Failed to connect to /192.168.7.20:47826").apply { initCause(inside) }
        assertTrue(HelperLine.staysHere(around))
        assertTrue(HelperLine.staysHere(java.net.SocketException("Network is unreachable: connect")))
        assertFalse(HelperLine.staysHere(java.net.ConnectException("Connection refused")))
        assertFalse(HelperLine.staysHere(java.net.SocketTimeoutException()))
        // Here it did leave, and nobody was there to take it.
        assertFalse(HelperLine.staysHere(java.net.NoRouteToHostException("connect failed: EHOSTUNREACH (No route to host)")))
    }

    /** One try on a line of its own: what it says when it is closed, and what it was told of who was reached. */
    private fun tried(to: Endpoint, better: String?): kotlin.Pair<String?, List<Boolean>> {
        val timer = SerialTimer()
        val told = java.util.concurrent.CopyOnWriteArrayList<Boolean>()
        val line = HelperLine({ to }, timer::run, timer::tick, { stayed -> better.also { told.add(stayed) } })
        try {
            val closed = ArrayBlockingQueue<String>(1)
            timer.run {
                line.open(object : org.ratecue.remote.core.Line.Events {
                    override fun opened() = fail("Nobody was to be reached.")

                    override fun text(message: String, at: Long?) = Unit

                    override fun closed(why: String?) {
                        closed.put(why.orEmpty())
                    }
                })
            }
            return (closed.poll(10, TimeUnit.SECONDS) ?: fail("The try never ended.")) to told
        } finally {
            timer.ask { line.shutDown() }
            timer.shutDown()
        }
    }

    @Test
    fun whatIsKnownOfThisDevicesNetworkIsSaidWhereNobodyIsReachedAndNowhereElse() {
        val helper = helper()
        val nobody = java.net.ServerSocket(0).use { Endpoint("127.0.0.1", it.localPort, helper.fingerprint) }
        assertEquals("Not on Wi-Fi." to listOf(false), tried(nobody, "Not on Wi-Fi."))
        assertEquals(HelperLine.CANNOT_BE_REACHED to listOf(false), tried(nobody, null))
        // Where somebody answers the network does what it should, and it is said who that was not.
        val another = StandInHelper.newIdentity().let { helper(it).fingerprint }
        assertEquals(HelperLine.NOT_THE_PAIRED_HELPER to listOf(false), tried(endpoint(helper, another), "Not on Wi-Fi."))
    }
}
