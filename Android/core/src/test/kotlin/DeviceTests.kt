// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull

/** A device that does not have the playing track's format, and what is seen of it without a tap. */
class DeviceTests {
    private val timer = FakeTimer()
    private var changes = 0
    private var ways = DeviceWays(differs = DeviceWay.Stays, onPurpose = DeviceWay.Mark)
    private val watch = DeviceWatch(timer, { ways }) { changes += 1 }.apply { seen(onShow = true, open = false) }

    /** A state as the helper sends it, with a device at 44.1 kHz and 16 bits. */
    private fun state(match: String?, text: String? = null, player: String = "playing", switching: Boolean = true): RemoteState {
        val said = listOfNotNull(match?.let { "\"match\":\"$it\"" }, text?.let { "\"matchText\":\"$it\"" }).joinToString("") { ",$it" }
        val event = """{"type":"state","at":"2026-12-27T00:00:00.000Z","music":{"running":true,"allowed":true,"player":"$player"},""" +
            """"device":{"rateHz":44100,"bitDepth":16,"switching":$switching$said},"notices":[]}"""
        return assertIs<Incoming.State>(Messages.read(event)).state
    }

    private val words = "Device is at 44.1 kHz / 16-bit; track is 96 kHz / 24-bit"
    private val others = "Device is at 44.1 kHz / 16-bit; track is 48 kHz / 24-bit"
    private val held = "Device is at 44.1 kHz / 16-bit for the stream Music set aside; track is 96 kHz / 24-bit"
    private val same = state("matches", "Device matches the track format")
    private val other = state("differs", words)
    private val meant = state("onPurpose", held)
    private val paused = state(null, player = "paused")

    /** What a helper sends that finds no RateCue. One up to 0.3.15 did so for one look now and then, while it ran. */
    private val without = assertIs<Incoming.State>(
        Messages.read(
            """{"type":"state","at":"2026-12-27T00:00:00.000Z","music":{"running":true,"allowed":true,"player":"playing"},""" +
                """"format":{"available":false},"notices":["ratecueNotRunning"]}""",
        ),
    ).state

    private fun stays(notice: String?, of: DeviceMatch = DeviceMatch.Differs) = DeviceWatch.Shown(of, notice, passes = false)

    private fun passes(notice: String?, of: DeviceMatch = DeviceMatch.Differs) = DeviceWatch.Shown(of, notice, passes = true)

    /** Shows it other, and lets the time go by after which that is said. */
    private fun differs(state: RemoteState = other) {
        watch.state(state)
        timer.pass(DeviceWatch.WAITS)
    }

    @Test
    fun rateCuesWordComesWithTheDevice() {
        assertEquals(RemoteState.Device(44_100, 16, true, DeviceMatch.Matches, "Device matches the track format"), same.device)
        assertEquals(DeviceMatch.Differs, other.device?.match)
        assertEquals(DeviceMatch.OnPurpose, state("onPurpose", "Held.").device?.match)

        // A helper up to 0.3.14 and a RateCue up to 0.11.0 say nothing of it. That is not a match, and no difference either.
        assertEquals(RemoteState.Device(44_100, 16, true), state(null).device)
        // A word that comes later is not known here. What RateCue says with it can be read all the same.
        assertEquals(RemoteState.Device(44_100, 16, true, null, "Almost."), state("almost", "Almost.").device)
        assertNull(state("differs", "").device?.matchText)
    }

    @Test
    fun aDifferenceIsSeenOnceItHasStoodForFiveSeconds() {
        watch.state(same)
        timer.pass(60_000)
        assertNull(watch.shown)
        assertEquals(0, timer.waiting)

        watch.state(other)
        timer.pass(DeviceWatch.WAITS - 1)
        assertNull(watch.shown)
        assertEquals(0, changes)
        // No state comes because the time is up. The screen is told.
        timer.pass(1)
        assertEquals(stays(words), watch.shown)
        assertEquals(1, changes)
        assertEquals(0, timer.waiting)

        // It stays for as long as it is so, and is gone with the state that has it otherwise.
        timer.pass(600_000)
        assertEquals(stays(words), watch.shown)
        watch.state(same)
        assertNull(watch.shown)
        assertEquals(1, changes)
    }

    @Test
    fun aDeviceThatIsBehindForAMomentAtAChangeOfTrackIsNotSpokenOf() {
        for (track in 1..5) {
            watch.state(other)
            timer.pass(DeviceWatch.WAITS - 1)
            assertNull(watch.shown, "track $track")
            watch.state(same)
            timer.pass(200)
        }
        timer.pass(600_000)
        assertNull(watch.shown)
        assertEquals(0, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aNoticeOnShowHasRateCuesNewWordsAtOnce() {
        watch.state(other)
        timer.pass(3_000)
        // The mark waits for the word alone, and a notice for the words as well.
        watch.state(state("differs", others))
        timer.pass(2_000)
        assertEquals(stays(null), watch.shown)
        timer.pass(3_000)
        assertEquals(stays(others), watch.shown)
        assertEquals(2, changes)
        // On show, it follows them at once.
        watch.state(other)
        assertEquals(stays(words), watch.shown)
        timer.pass(600_000)
        assertEquals(stays(words), watch.shown)
        assertEquals(2, changes)
    }

    @Test
    fun aPauseAndALostConnectionHaveItBeginAnew() {
        for (between in listOf(paused, state("differs", words, player = "paused"), without, null)) {
            watch.state(other)
            timer.pass(4_000)
            watch.state(between)
            timer.pass(4_000)
            assertNull(watch.shown)
            watch.state(other)
            timer.pass(4_000)
            assertNull(watch.shown)
            timer.pass(1_000)
            assertEquals(stays(words), watch.shown)
            // What is on show goes at once too, and has to stand anew.
            watch.state(between)
            assertNull(watch.shown)
        }
        assertEquals(4, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aNoticeThatPassesGoesByItselfAndTheMarkStays() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        differs()
        assertEquals(passes(words), watch.shown)
        timer.pass(DeviceWatch.LASTS - 1)
        assertEquals(passes(words), watch.shown)
        timer.pass(1)
        assertEquals(passes(null), watch.shown)
        assertEquals(2, changes)
        assertEquals(0, timer.waiting)

        // The same is not said a second time while it goes on, nor after a pause, a look without RateCue or a lost connection.
        for (between in listOf(other, paused, without, null)) {
            watch.state(between)
            timer.pass(20_000)
            differs()
            assertEquals(passes(null), watch.shown)
            timer.pass(20_000)
            assertEquals(passes(null), watch.shown)
        }
        // Once the device has had the track's format, it is.
        watch.state(same)
        differs()
        assertEquals(passes(words), watch.shown)
    }

    @Test
    fun aNoticeThatWasCutShortComesAgainForItsWholeTime() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        for (between in listOf(paused, without, null)) {
            differs()
            timer.pass(3_000)
            assertEquals(passes(words), watch.shown)
            // It did not go by itself, and has not had its time.
            watch.state(between)
            assertNull(watch.shown)
            timer.pass(1_000)
            watch.state(other)
            timer.pass(DeviceWatch.WAITS - 1)
            assertNull(watch.shown)
            timer.pass(1)
            assertEquals(passes(words), watch.shown)
            timer.pass(DeviceWatch.LASTS - 1)
            assertEquals(passes(words), watch.shown)
            timer.pass(1)
            assertEquals(passes(null), watch.shown)
            watch.state(same)
        }
    }

    @Test
    fun newWordsHaveTheirTimeAndAreSaidThoughTheOldOnesWent() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        differs()
        timer.pass(6_000)
        watch.state(state("differs", others))
        timer.pass(DeviceWatch.LASTS - 1)
        assertEquals(passes(others), watch.shown)
        timer.pass(1)
        assertEquals(passes(null), watch.shown)

        // They have to stand first, since the device may only be behind.
        watch.state(other)
        timer.pass(DeviceWatch.WAITS - 1)
        assertEquals(passes(null), watch.shown)
        timer.pass(1)
        assertEquals(passes(words), watch.shown)
        // And the ones before are news again by then.
        watch.state(state("differs", others))
        assertEquals(passes(others), watch.shown)
    }

    @Test
    fun whatTheListenerPutAwayStaysAway() {
        // With none on show there is none to put away.
        watch.state(other)
        watch.putAway()
        timer.pass(DeviceWatch.WAITS)
        assertEquals(stays(words), watch.shown)

        watch.putAway()
        assertEquals(stays(null), watch.shown)
        timer.pass(600_000)
        for (between in listOf(paused, without, null)) {
            watch.state(between)
            differs()
            timer.pass(600_000)
            assertEquals(stays(null), watch.shown)
        }

        // Other words are said, and so are these again once RateCue has given another answer or the app was left.
        differs(state("differs", others))
        assertEquals(stays(others), watch.shown)
        watch.putAway()
        differs(meant)
        differs(state("differs", others))
        assertEquals(stays(others), watch.shown)
        watch.putAway()
        watch.left()
        watch.state(null)
        differs(state("differs", others))
        assertEquals(stays(others), watch.shown)
    }

    @Test
    fun eachOfTheTwoAnswersHasToStandAndHasAWayOfItsOwn() {
        ways = DeviceWays(differs = DeviceWay.Stays, onPurpose = DeviceWay.Passes)
        differs()
        assertEquals(stays(words), watch.shown)

        // What was seen of the one goes at once, and the other is seen five seconds later.
        watch.state(meant)
        assertNull(watch.shown)
        timer.pass(DeviceWatch.WAITS - 1)
        assertNull(watch.shown)
        timer.pass(1)
        assertEquals(passes(held, DeviceMatch.OnPurpose), watch.shown)
        timer.pass(DeviceWatch.LASTS)
        assertEquals(passes(null, DeviceMatch.OnPurpose), watch.shown)

        // RateCue's option for it was switched off, and the device follows before it is spoken of.
        watch.state(other)
        assertNull(watch.shown)
        timer.pass(DeviceWatch.WAITS - 1)
        watch.state(same)
        timer.pass(600_000)
        assertNull(watch.shown)
    }

    @Test
    fun theListenerMayHaveTheMarkAloneOrNothing() {
        assertEquals(DeviceWays(DeviceWay.Passes, DeviceWay.Mark), DeviceWays())
        differs(meant)
        assertEquals(stays(null, DeviceMatch.OnPurpose), watch.shown)
        ways = DeviceWays(DeviceWay.Nothing, DeviceWay.Nothing)
        watch.chosen()
        assertNull(watch.shown)
        differs()
        assertNull(watch.shown)
        for (way in DeviceWay.entries) assertEquals(way, DeviceWay.read(way.wire))
        assertNull(DeviceWay.read("flashes"))
        assertNull(DeviceWay.read(null))
    }

    @Test
    fun aNewChoiceIsSeenAtOnce() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        differs()
        timer.pass(600_000)
        assertEquals(passes(null), watch.shown)
        // The words that went are said again, by the way that was chosen now.
        ways = DeviceWays(differs = DeviceWay.Stays)
        watch.chosen()
        assertEquals(stays(words), watch.shown)
        ways = DeviceWays(differs = DeviceWay.Mark)
        watch.chosen()
        assertEquals(stays(null), watch.shown)
        ways = DeviceWays(differs = DeviceWay.Passes)
        watch.chosen()
        assertEquals(passes(words), watch.shown)
        timer.pass(DeviceWatch.LASTS)
        assertEquals(passes(null), watch.shown)
    }

    @Test
    fun theTimeOfANoticeRunsOnlyWhileItCanBeSeen() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        // The library is in front on a phone.
        watch.seen(onShow = false, open = false)
        differs()
        timer.pass(600_000)
        assertEquals(passes(null), watch.shown)
        watch.seen(onShow = true, open = false)
        assertEquals(passes(words), watch.shown)
        timer.pass(3_000)
        // It was not on show for its time, and is there again with Now Playing.
        watch.seen(onShow = false, open = false)
        timer.pass(600_000)
        watch.seen(onShow = true, open = false)
        assertEquals(passes(words), watch.shown)
        timer.pass(DeviceWatch.LASTS)
        assertEquals(passes(null), watch.shown)
        // Seen to its end, it is not.
        watch.seen(onShow = false, open = false)
        watch.seen(onShow = true, open = false)
        assertEquals(passes(null), watch.shown)
    }

    @Test
    fun noneGoesByWhileTheWordsAreInFrontOfTheListener() {
        ways = DeviceWays(differs = DeviceWay.Passes)
        // Behind the tap they are there all the while, and have been read once that is closed.
        watch.seen(onShow = true, open = true)
        differs()
        assertEquals(passes(null), watch.shown)
        watch.seen(onShow = true, open = false)
        timer.pass(600_000)
        assertEquals(passes(null), watch.shown)

        // One that is on show goes as the rest is opened.
        watch.state(same)
        differs()
        assertEquals(passes(words), watch.shown)
        watch.seen(onShow = true, open = true)
        assertEquals(passes(null), watch.shown)
        watch.seen(onShow = true, open = false)
        assertEquals(passes(null), watch.shown)

        // One that is to stay stays.
        ways = DeviceWays(differs = DeviceWay.Stays)
        watch.chosen()
        watch.seen(onShow = true, open = true)
        assertEquals(stays(words), watch.shown)
    }

    @Test
    fun whoeverReadsSlowlyMayHaveItLonger() {
        val slow = DeviceWatch(timer, { DeviceWays() }, lasts = { 30_000 }) { changes += 1 }
        slow.seen(onShow = true, open = false)
        slow.state(other)
        timer.pass(DeviceWatch.WAITS + 29_999)
        assertEquals(passes(words), slow.shown)
        timer.pass(1)
        assertEquals(passes(null), slow.shown)
    }

    @Test
    fun whatTheListenerChoseAndWhatRateCueDoesNotSayIsNoFault() {
        ways = DeviceWays(DeviceWay.Stays, DeviceWay.Stays)
        // RateCue is not set to switch the device, or gives no word, or one that is not known here, or none with it.
        for (state in listOf(state("differs", words, switching = false), state("onPurpose", held, switching = false), state("almost", words), state("differs"), state(null))) {
            watch.state(state)
            timer.pass(600_000)
            assertNull(watch.shown)
        }
        assertEquals(0, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun behindTheTapTheDevicesFormatIsSaidOnce() {
        assertEquals(DeviceWatch.Said("44.1 kHz / 16-bit", "Device matches the track format"), DeviceWatch.behindTheTap(same, false))
        // RateCue's words for a difference have the format in them.
        assertEquals(DeviceWatch.Said(null, words), DeviceWatch.behindTheTap(other, false))
        // While they stand in plain view, the format stands here.
        assertEquals(DeviceWatch.Said("44.1 kHz / 16-bit", null), DeviceWatch.behindTheTap(other, true))
        assertEquals(DeviceWatch.Said("44.1 kHz / 16-bit", null), DeviceWatch.behindTheTap(state(null), false))
        assertNull(DeviceWatch.behindTheTap(other.copy(device = null), false))
    }

    /**
     * RateCue 0.11.5 says what a device has that is at the track's rate with another bit depth: one
     * that offers no other, or that the listener holds there. Its word is still "matches", since it
     * has nothing to change. Up to 0.11.4 its words said that such a device matches the track's format.
     */
    @Test
    fun aDeviceWithOtherBitsThanTheTrackIsSaidInRateCuesWordsAndMarksNothing() {
        val fewer = "Device has the track's sample rate, with 16 bits for the track's 24"
        val unknown = "Device has the track's sample rate; its bit depth is not known"
        val has = state("matches", fewer)
        // There is nothing to change, so no notice comes and nothing is marked, however long it stands.
        watch.state(has)
        timer.pass(600_000)
        assertNull(watch.shown)
        assertEquals(0, changes)
        // The words have no format in them, so the device's own stands on a line before them, behind the tap and where what plays is alone.
        assertEquals(DeviceWatch.Said("44.1 kHz / 16-bit", fewer), DeviceWatch.behindTheTap(has, false))
        assertEquals(DeviceWatch.Said("44.1 kHz / 16-bit", fewer), DeviceWatch.standingAlone(has, watch.shown))
        // A device that does not say its depth has its rate there, and no depth is made up for it.
        val silent = assertIs<Incoming.State>(
            Messages.read(
                """{"type":"state","at":"2026-12-27T00:00:00.000Z","music":{"running":true,"allowed":true,"player":"playing"},""" +
                    """"device":{"rateHz":44100,"switching":true,"match":"matches","matchText":"$unknown"},"notices":[]}""",
            ),
        ).state
        assertEquals(RemoteState.Device(44_100, null, true, DeviceMatch.Matches, unknown), silent.device)
        assertEquals(DeviceWatch.Said("44.1 kHz", unknown), DeviceWatch.behindTheTap(silent, false))
    }

    @Test
    fun shownAloneTheWordsForADifferenceComeOnceItIsSeen() {
        val format = DeviceWatch.Said("44.1 kHz / 16-bit", null)
        val matches = DeviceWatch.Said("44.1 kHz / 16-bit", "Device matches the track format")
        assertEquals(matches, DeviceWatch.standingAlone(same, watch.shown))
        // At a change of track the device follows a moment later, and no long words come and go for that.
        watch.state(other)
        timer.pass(DeviceWatch.WAITS - 1)
        assertEquals(format, DeviceWatch.standingAlone(other, watch.shown))
        watch.state(same)
        assertEquals(matches, DeviceWatch.standingAlone(same, watch.shown))
        // One that goes on differing is said to, and so is one that RateCue holds there on purpose.
        for ((state, said) in listOf(other to words, state("onPurpose", held) to held)) {
            watch.state(state)
            assertEquals(format, DeviceWatch.standingAlone(state, watch.shown))
            timer.pass(DeviceWatch.WAITS)
            assertEquals(said, DeviceWatch.standingAlone(state, watch.shown)?.match)
        }
        // Whoever wants to see nothing of it has the format alone, and so has everybody where RateCue does not say.
        ways = DeviceWays(DeviceWay.Nothing, DeviceWay.Nothing)
        watch.chosen()
        assertEquals(format, DeviceWatch.standingAlone(other, watch.shown))
        assertEquals(format, DeviceWatch.standingAlone(state(null), null))
        assertNull(DeviceWatch.standingAlone(other.copy(device = null), null))
    }
}
