// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Errors
import org.ratecue.remote.core.Fingerprint
import org.ratecue.remote.core.Link
import org.ratecue.remote.core.Notices
import org.ratecue.remote.core.Outcome
import org.ratecue.remote.core.PairingAttempt
import org.ratecue.remote.core.PairingLink
import org.ratecue.remote.core.Player
import org.ratecue.remote.core.Proof
import org.ratecue.remote.core.RemoteState
import org.ratecue.remote.core.Request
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

        fun start(token: String) = timer.run { session.start(token) }

        fun moveTo(endpoint: Endpoint?) = timer.ask { to = endpoint }

        fun ask(request: Request): Outcome {
            val outcomes = ArrayBlockingQueue<Outcome>(1)
            timer.run { session.request(request) { outcomes.put(it) } }
            return outcomes.poll(15, TimeUnit.SECONDS) ?: fail("The request was never answered: $request")
        }

        /** Where the track is now, as the screen would show it. */
        fun position(): Double? = timer.ask { session.state?.positionAt(timer.tick(), session.clock) }

        fun await(what: String, within: Long = 10_000, met: () -> Boolean) {
            val until = System.nanoTime() + within * 1_000_000
            while (System.nanoTime() < until) {
                if (met()) return
                Thread.sleep(15)
            }
            fail("After $within ms: $what. The link is $link, after $links. The state is $state.")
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
