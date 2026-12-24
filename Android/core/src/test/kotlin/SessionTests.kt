// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class SessionTests {
    private val line = FakeLine()
    private val timer = FakeTimer()
    private val links = ArrayList<Link>()
    private val states = ArrayList<RemoteState?>()
    private val plays = ArrayList<PlayEvent>()
    private val session = Session(line, timer, "0.1.0 (1)", object : Session.Listener {
        override fun linkChanged(link: Link) {
            links.add(link)
        }

        override fun stateChanged(state: RemoteState?) {
            states.add(state)
        }

        override fun played(event: PlayEvent) {
            plays.add(event)
        }
    })

    private val helloReply = Fixtures.read("replies.json").getValue("hello").toString()
    private val events = Fixtures.read("events.json")

    /** Plays the helper's part up to a good hello. The id is the session's own, so the reply is made to match. */
    private fun connect() {
        session.start("token")
        assertNotNull(line.events).opened()
        val id = line.last().whole("id")
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":$id"))
    }

    @Test
    fun itSaysHelloWithTheTokenAndIsConnectedWhenTheHelperAnswers() {
        session.start("the token")
        assertEquals(Link.Looking(0, null), session.link)
        assertEquals(1, line.opens)
        assertTrue(line.sent.isEmpty(), "Nothing is sent before the connection is open.")

        line.events!!.opened()
        val hello = line.last()
        assertEquals("hello", hello.text("type"))
        assertEquals("the token", hello.text("token"))
        assertEquals(0, hello.whole("protocol"))
        assertEquals("0.1.0 (1)", hello.text("app"))

        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${hello.whole("id")}"))
        assertEquals(Link.Connected("0.1.0"), session.link)
        assertEquals("Take Five", session.state?.track?.title)
        assertEquals(listOf(Link.Looking(0, null), Link.Connected("0.1.0")), links)
        assertEquals(1, states.size)
    }

    @Test
    fun aStateEventReplacesTheStateAndTheSameStateIsNotToldTwice() {
        connect()
        line.events!!.text(events.getValue("stateWithoutRateCue").toString())
        assertEquals(Player.Paused, session.state?.music?.player)
        assertFalse(session.state!!.format.available)
        line.events!!.text(events.getValue("stateWithoutRateCue").toString())
        assertEquals(2, states.size)
    }

    @Test
    fun aHandsetTheHelperDoesNotKnowIsToldSoAndDoesNotTryAgain() {
        session.start("an old token")
        line.events!!.opened()
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":false,"error":"unauthorized","message":"The helper does not know this handset."}""")
        assertEquals(Link.Removed, session.link)
        timer.pass(60_000)
        assertEquals(1, line.opens)
        assertEquals(Link.Removed, session.link)
    }

    @Test
    fun aHelperOfAnotherProtocolIsToldSoAndNotTriedAgain() {
        session.start("token")
        line.events!!.opened()
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":false,"error":"unsupportedProtocol","message":"The helper speaks protocol 1.","protocols":[1,2]}""")
        assertEquals(Link.Unsupported(listOf(1, 2)), session.link)
        timer.pass(60_000)
        assertEquals(1, line.opens)
    }

    @Test
    fun aLostConnectionIsLookedForAgainAndNeverLongerThanFiveSecondsApart() {
        connect()
        line.events!!.closed("The network is gone.")
        assertEquals(Link.Looking(1, "The network is gone."), session.link)
        assertNull(session.state, "An old state is not shown as the present one.")
        assertNull(states.last())

        var last = timer.now
        val gaps = ArrayList<Long>()
        repeat(8) {
            val before = line.opens
            while (line.opens == before) timer.pass(100)
            gaps.add(timer.now - last)
            last = timer.now
            line.events!!.closed(null)
        }
        assertEquals(listOf(500L, 1_000L, 2_000L, 4_000L, 5_000L, 5_000L, 5_000L, 5_000L), gaps)
    }

    @Test
    fun theCommitTheHelperWasBuiltFromIsKeptWhenItsHelloSaysIt() {
        session.start("token")
        line.events!!.opened()
        val said = helloReply
            .replace("\"id\":1", "\"id\":${line.last().whole("id")}")
            .replace("\"helper\":\"0.1.0\"", "\"helper\":\"0.1.0\",\"commit\":\"77c95fa-dirty\"")
        assertTrue("\"commit\"" in said, "The example reply is written as this test takes it to be.")
        line.events!!.text(said)
        assertEquals(Link.Connected("0.1.0", "77c95fa-dirty"), session.link)

        // The helper is changed for one whose build does not say, and the commit of the other is not kept.
        line.events!!.closed(null)
        timer.pass(500)
        line.events!!.opened()
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
        assertEquals(Link.Connected("0.1.0"), session.link)
        assertNull((session.link as Link.Connected).helperCommit)
    }

    @Test
    fun aHelperThatComesBackIsFoundAndTheCountStartsOver() {
        connect()
        line.events!!.closed(null)
        timer.pass(500)
        assertEquals(2, line.opens)
        line.events!!.opened()
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
        assertEquals(Link.Connected("0.1.0"), session.link)
        line.events!!.closed(null)
        assertEquals(Link.Looking(1, null), session.link)
    }

    @Test
    fun aConnectionThatIsNeverGreetedIsGivenUpAfterFiveSeconds() {
        session.start("token")
        line.events!!.opened()
        timer.pass(4_999)
        assertEquals(Link.Looking(0, null), session.link)
        timer.pass(1)
        assertEquals(Link.Looking(1, "The helper did not answer."), session.link)
        assertEquals(1, line.closes)
    }

    @Test
    fun whatAnEarlierConnectionSaysIsDropped() {
        session.start("token")
        val first = line.events!!
        first.closed(null)
        timer.pass(500)
        assertEquals(2, line.opens)
        first.opened()
        first.text(helloReply)
        assertIs<Link.Looking>(session.link)
        assertTrue(line.sent.isEmpty(), "A hello is not sent because a dead connection said it was open.")
    }

    @Test
    fun aRequestIsAnsweredByTheReplyWithItsId() {
        connect()
        val outcomes = ArrayList<Outcome>()
        session.request(Request.Transport(TransportAction.Next)) { outcomes.add(it) }
        session.request(Request.MusicVolume(60)) { outcomes.add(it) }
        val volume = line.last().whole("id")!!
        val next = volume - 1
        line.events!!.text("""{"id":$volume,"ok":false,"error":"volumeLocked","message":"Only 100."}""")
        line.events!!.text("""{"id":$next,"ok":true}""")
        assertEquals(Errors.VOLUME_LOCKED, assertIs<Outcome.Refused>(outcomes[0]).error.code)
        assertIs<Outcome.Done>(outcomes[1])
        // A second reply with the same id has no request left to answer.
        line.events!!.text("""{"id":$next,"ok":true}""")
        assertEquals(2, outcomes.size)
    }

    @Test
    fun aRequestWithNoReplyIsToldSoOnceTheHelperWouldHaveAnswered() {
        connect()
        var outcome: Outcome? = null
        session.request(Request.State) { outcome = it }
        // The helper answers `musicTimeout` at ten seconds. The handset waits for that answer.
        assertTrue(Session.ANSWER_WITHIN > 10_000)
        timer.pass(Session.ANSWER_WITHIN - 1)
        assertNull(outcome)
        timer.pass(1)
        assertEquals(Outcome.Lost(connected = true), outcome)
    }

    @Test
    fun homeIsWaitedForLongerThanTheHelperWaitsForApple() {
        connect()
        var outcome: Outcome? = null
        session.request(Request.Home) { outcome = it }
        val id = line.last().whole("id")!!
        // The helper waits twenty seconds for Apple. An answer that comes in the nineteenth is taken, where other requests are given up at thirteen.
        assertTrue(Session.HOME_WITHIN > 20_000)
        timer.pass(19_000)
        assertNull(outcome)
        line.events!!.text("""{"id":$id,"ok":true,"home":{"sections":[]}}""")
        assertEquals(emptyList(), assertNotNull(assertIs<Outcome.Done>(outcome).reply.home).sections)

        // With no answer at all it is told so, once the helper would have said that Apple Music did not answer.
        var second: Outcome? = null
        session.request(Request.Home) { second = it }
        timer.pass(Session.HOME_WITHIN - 1)
        assertNull(second)
        timer.pass(1)
        assertEquals(Outcome.Lost(connected = true), second)
    }

    @Test
    fun aRequestIsNotSentWithoutAConnectionAndOneInFlightIsToldWhenItIsLost() {
        var outcome: Outcome? = null
        session.request(Request.State) { outcome = it }
        assertEquals(Outcome.Lost(connected = false), outcome)
        assertTrue(line.sent.isEmpty())

        connect()
        outcome = null
        session.request(Request.Transport(TransportAction.Play)) { outcome = it }
        line.events!!.closed(null)
        assertEquals(Outcome.Lost(connected = false), outcome)
    }

    @Test
    fun byeSaysWhetherToLookAgain() {
        connect()
        line.events!!.text(events.getValue("bye").toString())
        assertEquals(Link.Looking(1, "The helper has stopped."), session.link)

        connect()
        line.events!!.text("""{"type":"bye","reason":"removed"}""")
        assertEquals(Link.Removed, session.link)
        timer.pass(60_000)
        assertEquals(Link.Removed, session.link)
    }

    @Test
    fun aPlayEventIsPassedOn() {
        connect()
        line.events!!.text(events.getValue("playSkipping").toString())
        assertEquals(listOf(PlayEvent(7, PlayStage.Skipping, track = 2, of = 3)), plays)
    }

    @Test
    fun stoppingClosesTheConnectionAndLooksNoMore() {
        connect()
        session.stop()
        assertEquals(Link.Idle, session.link)
        assertEquals(1, line.closes)
        assertNull(session.state)
        line.events!!.text(events.getValue("state").toString())
        assertNull(session.state)
        timer.pass(60_000)
        assertEquals(1, line.opens)
    }

    @Test
    fun tryNowDoesNotWaitOutTheDelay() {
        connect()
        repeat(5) {
            line.events!!.closed(null)
            timer.pass(5_000)
        }
        line.events!!.closed(null)
        val opens = line.opens
        session.tryNow()
        assertEquals(opens + 1, line.opens)
        // And it does nothing while a try is already under way.
        session.tryNow()
        assertEquals(opens + 1, line.opens)
    }

    @Test
    fun pairingSendsTheSecretAndIsGivenAToken() {
        var result: PairingAttempt.Result? = null
        val secret = "0123456789abcdef0123456789abcdef"
        PairingAttempt(line, timer, Proof.Secret(secret), "Living room remote") { result = it }.start()
        line.events!!.opened()
        val pair = line.last()
        assertEquals("pair", pair.text("type"))
        assertEquals(1, pair.whole("id"))
        assertEquals(secret, pair.text("secret"))
        assertNull(pair.text("code"))
        assertEquals("Living room remote", pair.text("name"))
        line.events!!.text(Fixtures.read("replies.json").getValue("paired").toString())
        assertEquals(
            PairingAttempt.Result.Paired("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", "Hi-Fi Mac", "5a1b2c3d"),
            result,
        )
        assertEquals(1, line.closes, "The pairing's connection is closed. The session opens its own.")
    }

    @Test
    fun pairingByTheTypedCodeSendsTheCodeAndNoSecret() {
        var result: PairingAttempt.Result? = null
        PairingAttempt(line, timer, Proof.Code("123456"), "Remote") { result = it }.start()
        line.events!!.opened()
        assertEquals("123456", line.last().text("code"))
        assertNull(line.last().text("secret"))
        line.events!!.text("""{"id":1,"ok":true,"token":"abc","helper":"Hi-Fi Mac","handset":"5a1b2c3d"}""")
        assertEquals(PairingAttempt.Result.Paired("abc", "Hi-Fi Mac", "5a1b2c3d"), result)
    }

    @Test
    fun pairingThatIsRefusedOrUnansweredSaysWhich() {
        var result: PairingAttempt.Result? = null
        PairingAttempt(line, timer, Proof.Code("000000"), "Remote") { result = it }.start()
        line.events!!.opened()
        line.events!!.text(Fixtures.read("replies.json").getValue("refusedPairing").toString())
        assertEquals(PairingAttempt.Result.Refused(Errors.UNAUTHORIZED, "No pairing is open for this."), result)

        result = null
        PairingAttempt(line, timer, Proof.Code("000000"), "Remote") { result = it }.start()
        line.events!!.opened()
        timer.pass(Session.ANSWER_WITHIN)
        assertEquals(PairingAttempt.Result.Failed("The helper did not answer."), result)

        result = null
        PairingAttempt(line, timer, Proof.Code("000000"), "Remote") { result = it }.start()
        line.events!!.closed("The helper cannot be reached.")
        assertEquals(PairingAttempt.Result.Failed("The helper cannot be reached."), result)
    }

    @Test
    fun aPairingThatWasCancelledSaysNothingMore() {
        var result: PairingAttempt.Result? = null
        val attempt = PairingAttempt(line, timer, Proof.Code("123456"), "Remote") { result = it }
        attempt.start()
        line.events!!.opened()
        attempt.cancel()
        line.events!!.text("""{"id":1,"ok":true,"token":"abc","helper":"Hi-Fi Mac","handset":"5a1b2c3d"}""")
        timer.pass(20_000)
        assertNull(result)
    }
}
