// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.JsonObject
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.test.fail

class SessionTests {
    private val line = FakeLine()
    private val timer = FakeTimer()
    private val links = ArrayList<Link>()
    private val states = ArrayList<RemoteState?>()
    private val plays = ArrayList<PlayEvent>()

    /** What the app does as it hears of its connection. */
    private var asTheLinkChanges: () -> Unit = {}
    private val session = Session(line, timer, "0.1.0 (1)", object : Session.Listener {
        override fun linkChanged(link: Link) {
            links.add(link)
            asTheLinkChanges()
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
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":false,"error":"unauthorized","message":"The helper does not know this remote."}""")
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

    /**
     * A connection that is lost and made again finds the same track playing, and the helper has
     * nothing new to tell: it hands over what it read when the track began, with the time of now.
     * The session forgot the helper's clock with the old connection, so that time is all it has to
     * go by, and with it the track is where Music has it. A helper up to 0.3.10 gave such a state
     * the time of then, and the position was behind by as much.
     */
    @Test
    fun aStateOfAMinuteAgoToldWithTheTimeOfNowHasTheTrackWhereItIs() {
        connect()
        val first = assertNotNull(session.state)
        val connected = timer.now
        timer.pass(95_000)
        line.events!!.closed("The network is gone.")
        while (line.opens == 1) timer.pass(50)
        line.events!!.opened()

        val since = timer.now - connected
        val made = Instant.ofEpochMilli(first.atMillis!! + since)
        val again = helloReply.replace("\"at\":\"${Instant.ofEpochMilli(first.atMillis!!)}\"", "\"at\":\"$made\"")
        line.events!!.text(again.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))

        val now = assertNotNull(session.state)
        assertEquals(first.track, now.track, "Nothing about the track is new.")
        assertEquals(12.5 + since / 1_000.0, assertNotNull(now.positionAt(timer.tick(), session.clock)), 0.001)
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
    fun aCoverThatTheHelperHasToLookForIsWaitedForLonger() {
        connect()
        var outcome: Outcome? = null
        session.request(Request.Artwork("words-a095e9867329d74a", CoverWatch.LINE)) { outcome = it }
        val id = line.last().whole("id")!!
        // It stood behind the covers that another handset asked for.
        timer.pass(20_000)
        assertNull(outcome)
        line.events!!.text("""{"id":$id,"ok":true,"mime":"image/jpeg","data":"/9j/4AAQ"}""")
        assertEquals("/9j/4AAQ", assertIs<Outcome.Done>(outcome).reply.artworkData)

        var second: Outcome? = null
        session.request(Request.Artwork("words-a095e9867329d74a", CoverWatch.LINE)) { second = it }
        timer.pass(Session.ARTWORK_WITHIN - 1)
        assertNull(second)
        timer.pass(1)
        assertEquals(Outcome.Lost(connected = true), second)
    }

    @Test
    fun aRequestIsNotSentWithoutAConnectionAndOneInFlightIsToldWhenItIsLost() {
        var outcome: Outcome? = null
        session.request(Request.State) { outcome = it }
        assertEquals(Outcome.Lost(connected = false, sent = false), outcome)
        assertTrue(line.sent.isEmpty())

        // The one in flight was sent, and may have been done. That is told apart from one that never went out.
        connect()
        outcome = null
        session.request(Request.Transport(TransportAction.Play)) { outcome = it }
        line.events!!.closed(null)
        assertEquals(Outcome.Lost(connected = false, sent = true), outcome)

        // So is one that the app itself no longer waits for, when it goes out of sight.
        connect()
        outcome = null
        session.request(Request.Transport(TransportAction.Pause)) { outcome = it }
        session.stop()
        assertEquals(Outcome.Lost(connected = false, sent = true, letGo = true), outcome)
    }

    @Test
    fun aTapThatTheMacMayNotHaveIsSaidAndNoOther() {
        fun said(outcome: Outcome?) = Says.tapUnanswered(outcome as Outcome.Lost)
        var outcome: Outcome? = null
        fun tap() = session.request(Request.Transport(TransportAction.Play)) { outcome = it }

        // With no connection the line at the top has said so already.
        tap()
        assertNull(said(outcome))

        // The Mac has gone to sleep, and that is noticed only after the tap. It is said, and the tap is not sent again.
        connect()
        tap()
        line.events!!.closed(null)
        assertEquals(Says.TAP_LOST, said(outcome))
        connect()
        assertEquals("hello", line.last().text("type"))

        // The helper stops with the tap unanswered.
        tap()
        line.events!!.text("""{"type":"bye","reason":"stopping"}""")
        assertEquals(Says.TAP_LOST, said(outcome))

        // The app has gone out of sight, and has let the connection go itself.
        connect()
        tap()
        session.stop()
        assertNull(said(outcome))

        // The remote was removed at the Mac. The screen says that.
        connect()
        tap()
        line.events!!.text("""{"type":"bye","reason":"removed"}""")
        assertNull(said(outcome))

        // The connection holds, and no answer comes.
        connect()
        tap()
        timer.pass(Session.ANSWER_WITHIN)
        assertEquals("The helper did not answer.", said(outcome))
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
    fun stoppingWhileItLooksClosesTheConnectionBeingMade() {
        session.start("token")
        session.stop()
        assertEquals(1, line.closes)
        line.events!!.opened()
        assertTrue(line.sent.isEmpty())
        timer.pass(60_000)
        assertEquals(Link.Idle, session.link)
        assertEquals(1, line.opens)
    }

    @Test
    fun whoStopsOrStartsItAsItTellsOfALossIsHeard() {
        // The three ways a loss is told: the state is gone, a request has no answer, the helper is looked for.
        for (told in listOf("state", "request", "link")) {
            for (starts in listOf(false, true)) {
                val case = "$told, ${if (starts) "started" else "stopped"}"
                val line = FakeLine()
                val timer = FakeTimer()
                var due = ""
                lateinit var session: Session
                fun act(by: String) {
                    if (by != due) return
                    due = ""
                    if (starts) session.start("another") else session.stop()
                }
                session = Session(line, timer, "0.1.0 (1)", object : Session.Listener {
                    override fun linkChanged(link: Link) {
                        if (link is Link.Looking && link.failures == 1) act("link")
                    }

                    override fun stateChanged(state: RemoteState?) {
                        if (state == null) act("state")
                    }
                })
                session.start("token")
                line.events!!.opened()
                line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
                session.request(Request.UpNext) { act("request") }
                due = told
                val opens = line.opens
                line.events!!.closed(null)
                assertEquals("", due, "$case: it was told.")
                // A connection that is not greeted is given up after five seconds, and another is made.
                timer.pass(if (starts) 4_000 else 60_000)
                assertEquals(opens + (if (starts) 1 else 0), line.opens, case)
                assertEquals(if (starts) Link.Looking(0, null) else Link.Idle, session.link, case)
            }
        }
    }

    @Test
    fun whoStopsItAsItTellsWhereItIsIsHeard() {
        // As it begins to look, and as it is connected.
        for (at in listOf(Link.Looking(0, null), Link.Connected("0.1.0"))) {
            val line = FakeLine()
            val timer = FakeTimer()
            val states = ArrayList<RemoteState?>()
            lateinit var session: Session
            session = Session(line, timer, "0.1.0 (1)", object : Session.Listener {
                override fun linkChanged(link: Link) {
                    if (link == at) session.stop()
                }

                override fun stateChanged(state: RemoteState?) {
                    states.add(state)
                }
            })
            session.start("token")
            line.events?.opened()
            line.sent.lastOrNull()?.let { line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}")) }
            timer.pass(60_000)
            assertEquals(Link.Idle, session.link, "$at")
            assertEquals(if (at is Link.Connected) 1 else 0, line.opens, "$at")
            assertTrue(states.isEmpty(), "$at: a session that was stopped has no state to tell.")
            assertNull(session.state)
            assertEquals(0, timer.waiting)
        }
    }

    @Test
    fun whatComesBeforeHelloIsAnsweredIsPassedOver() {
        session.start("token")
        line.events!!.opened()
        val hello = line.last().whole("id")!!
        line.events!!.text(events.getValue("state").toString())
        line.events!!.text(events.getValue("playSkipping").toString())
        line.events!!.text("""{"id":${hello + 1},"ok":true,"helper":"0.1.0"}""")
        assertEquals(Link.Looking(0, null), session.link)
        assertNull(session.state)
        assertTrue(states.isEmpty())
        assertTrue(plays.isEmpty())
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":$hello"))
        assertIs<Link.Connected>(session.link)
    }

    @Test
    fun eachRequestIsWaitedForAsLongAsTheHelperMayTakeOverIt() {
        connect()
        val nothing = ItemReference(JsonObject(emptyMap()))
        for ((request, within) in listOf(
            Request.Home to 23_000L, Request.Updates() to 18_000L, Request.AddToPlaylist("track-4102", nothing) to 17_000L,
            Request.PlayNext(nothing) to 13_000L,
        )) {
            var outcome: Outcome? = null
            session.request(request) { outcome = it }
            timer.pass(within - 1)
            assertNull(outcome, "$request")
            timer.pass(1)
            assertEquals(Outcome.Lost(connected = true), outcome, "$request")
        }
    }

    /**
     * An app that was just opened draws its first page as the helper answers, and the answer waits
     * for its turn. It counts from when it came. By the time of its turn the track was behind the
     * music by the wait, and every line of the lyrics as late, until the next state came.
     */
    @Test
    fun aStateCountsFromWhenItCameAndNotFromWhenItsTurnCame() {
        session.start("token")
        line.events!!.opened()
        val came = timer.now
        timer.pass(180)
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"), came)
        assertEquals(1_797_871_325_120L + 180, session.clock.millis(timer.now))

        timer.pass(5_000)
        val next = timer.now
        timer.pass(90)
        line.events!!.text("""{"type":"state","at":"2026-12-21T16:42:10.400Z","music":{"running":true}}""", next)
        assertEquals(Instant.parse("2026-12-21T16:42:10.400Z").toEpochMilli() + 90, session.clock.millis(timer.now), "It was the quicker of the two.")
    }

    /** The app hears that it is connected before it has the state, and fills its page with what it has by then. */
    @Test
    fun whatTheAppDoesAsItHearsOfTheConnectionIsNotHeldAgainstTheState() {
        asTheLinkChanges = { if (links.last() is Link.Connected) timer.pass(70) }
        connect()
        assertEquals(1_797_871_325_120L + 70, session.clock.millis(timer.now))
    }

    @Test
    fun theHelpersClockIsKnownFromItsStatesForAsLongAsItIsConnected() {
        connect()
        val made = 1_797_871_325_120L
        assertEquals(made, session.clock.millis(timer.now))
        // One made a second later that took a second and a half to come says nothing better.
        timer.pass(2_500)
        line.events!!.text("""{"type":"state","at":"2026-12-21T16:42:06.120Z","music":{"running":true}}""")
        assertEquals(made + 2_500, session.clock.millis(timer.now))
        line.events!!.closed(null)
        assertNull(session.clock.millis(timer.now))
    }

    @Test
    fun whyThereIsNoConnectionIsSaidUntilTheNextTryHasEnded() {
        session.start("token")
        line.events!!.opened()
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":false,"error":"badRequest","message":"Not now."}""")
        assertEquals(Link.Looking(1, "Not now."), session.link)
        timer.pass(500)
        assertEquals(2, line.opens)
        assertEquals(Link.Looking(1, "Not now."), session.link)
        session.tryNow()
        assertEquals(2, line.opens, "A try is under way already.")
        line.events!!.closed("The network is gone.")
        session.tryNow()
        assertEquals(3, line.opens)
        assertEquals(Link.Looking(2, "The network is gone."), session.link)
        // The try that was waited for is not made as well.
        timer.pass(4_999)
        assertEquals(3, line.opens)
        // A bye for a reason this build does not know is a connection lost, and there is nothing to say of it.
        line.events!!.opened()
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
        line.events!!.text("""{"type":"bye","reason":"protocol"}""")
        assertEquals(Link.Looking(1, null), session.link)
    }

    @Test
    fun whatTheLineDoesNotTakeIsLostAtOnce() {
        connect()
        line.broken = true
        val outcomes = ArrayList<Outcome>()
        assertNull(session.request(Request.State) { outcomes.add(it) })
        assertEquals(listOf<Outcome>(Outcome.Lost(connected = false)), outcomes)
        timer.pass(60_000)
        assertEquals(1, outcomes.size)
        // A hello that is not taken is a try that has failed, and the line is closed.
        line.events!!.closed(null)
        timer.pass(500)
        val closes = line.closes
        line.events!!.opened()
        assertEquals(Link.Looking(2, null), session.link)
        assertEquals(closes + 1, line.closes)
    }

    @Test
    fun nothingIsWaitedForOnceItHasEnded() {
        connect()
        assertEquals(0, timer.waiting, "The hello was answered.")
        session.request(Request.State)
        assertEquals(1, timer.waiting)
        line.events!!.text("""{"id":${line.last().whole("id")},"ok":true}""")
        assertEquals(0, timer.waiting)
        session.request(Request.State)
        session.stop()
        assertEquals(0, timer.waiting)
    }

    @Test
    fun theStateInAReplyIsToldBeforeTheRequestEnds() {
        connect()
        var player: Player? = null
        val id = session.request(Request.State) { player = session.state?.music?.player }
        assertEquals(line.last().whole("id"), id)
        line.events!!.text("""{"id":$id,"ok":true,"state":{"music":{"running":true,"player":"paused"}}}""")
        assertEquals(Player.Paused, player)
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
        // And it begins no other while a try is already under way.
        session.tryNow()
        assertEquals(opens + 1, line.opens)
    }

    @Test
    fun whatChangesDuringATryIsTriedAsSoonAsThatOneHasFailed() {
        connect()
        repeat(5) {
            line.events!!.closed(null)
            timer.pass(5_000)
        }
        // Bonjour shows the helper at another address while a try is under way at the old one.
        val opens = line.opens
        session.tryNow()
        assertEquals(opens, line.opens)
        line.events!!.closed("No route to host")
        timer.pass(1)
        assertEquals(opens + 1, line.opens)
        // Once for what has changed. After that the delay is what it was.
        line.events!!.closed("No route to host")
        timer.pass(4_999)
        assertEquals(opens + 1, line.opens)
        timer.pass(1)
        assertEquals(opens + 2, line.opens)
    }

    @Test
    fun whatChangedDuringATryThatGotThroughHastensNothingLater() {
        session.start("token")
        session.tryNow()
        line.events!!.opened()
        line.events!!.text(helloReply.replace("\"id\":1", "\"id\":${line.last().whole("id")}"))
        assertIs<Link.Connected>(session.link)
        line.events!!.closed(null)
        timer.pass(499)
        assertEquals(1, line.opens)
        timer.pass(1)
        assertEquals(2, line.opens)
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
    fun pairingTakesTheReplyToItsOwnRequestAndNoneWithoutAToken() {
        var result: PairingAttempt.Result? = null
        PairingAttempt(line, timer, Proof.Code("123456"), "Remote") { result = it }.start()
        line.events!!.opened()
        line.events!!.text("""{"id":2,"ok":true,"token":"abc"}""")
        assertNull(result)
        line.events!!.text("""{"id":1,"ok":true,"token":""}""")
        assertEquals(PairingAttempt.Result.Refused(Errors.BAD_REQUEST, "The helper gave no token."), result)

        result = null
        line.broken = true
        PairingAttempt(line, timer, Proof.Code("123456"), "Remote") { result = it }.start()
        line.events!!.opened()
        assertEquals(PairingAttempt.Result.Failed(null), result)
    }

    @Test
    fun aPairingTellsOfItsConnectionBeforeItSendsAnything() {
        var sentBefore: Int? = null
        PairingAttempt(line, timer, Proof.Code("123456"), "Remote", connected = { sentBefore = line.sent.size }) {}.start()
        assertNull(sentBefore)
        line.events!!.opened()
        assertEquals(0, sentBefore)
        assertEquals("pair", line.last().text("type"))
    }

    @Test
    fun aPairingThatWasCancelledFirstMakesNoConnectionAndSendsNothing() {
        val attempt = PairingAttempt(line, timer, Proof.Code("123456"), "Remote", connected = { fail("It is over.") }) { fail("It is over.") }
        attempt.start()
        attempt.cancel()
        line.events!!.opened()
        assertEquals(0, line.sent.size)
        val opens = line.opens
        attempt.start()
        assertEquals(opens, line.opens)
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
