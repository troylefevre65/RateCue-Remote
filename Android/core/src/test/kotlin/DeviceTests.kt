// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertIs
import kotlin.test.assertNull

/** A device that does not have the playing track's format, and when that is said without a tap. */
class DeviceTests {
    private val timer = FakeTimer()
    private var changes = 0
    private val watch = DeviceWatch(timer) { changes += 1 }

    /** A state as the helper sends it, with a device at 44.1 kHz and 16 bits. */
    private fun state(match: String?, text: String? = null, player: String = "playing", switching: Boolean = true): RemoteState {
        val said = listOfNotNull(match?.let { "\"match\":\"$it\"" }, text?.let { "\"matchText\":\"$it\"" }).joinToString("") { ",$it" }
        val event = """{"type":"state","at":"2026-12-27T00:00:00.000Z","music":{"running":true,"allowed":true,"player":"$player"},""" +
            """"device":{"rateHz":44100,"bitDepth":16,"switching":$switching$said},"notices":[]}"""
        return assertIs<Incoming.State>(Messages.read(event)).state
    }

    private val words = "Device is at 44.1 kHz / 16-bit; track is 96 kHz / 24-bit"
    private val same = state("matches", "Device matches the track format")
    private val other = state("differs", words)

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
    fun aDifferenceIsSaidOnceItHasStoodForFiveSeconds() {
        watch.state(same)
        timer.pass(60_000)
        assertNull(watch.notice)
        assertEquals(0, timer.waiting)

        watch.state(other)
        timer.pass(DeviceWatch.WAITS - 1)
        assertNull(watch.notice)
        assertEquals(0, changes)
        // No state comes because the time is up. The screen is told.
        timer.pass(1)
        assertEquals(words, watch.notice)
        assertEquals(1, changes)
        assertEquals(0, timer.waiting)

        // It stays for as long as it is so, and is gone with the state that has it otherwise.
        timer.pass(600_000)
        assertEquals(words, watch.notice)
        watch.state(same)
        assertNull(watch.notice)
        assertEquals(1, changes)
    }

    @Test
    fun aDeviceThatIsBehindForAMomentAtAChangeOfTrackIsNotSpokenOf() {
        for (track in 1..5) {
            watch.state(other)
            timer.pass(DeviceWatch.WAITS - 1)
            assertNull(watch.notice, "track $track")
            watch.state(same)
            timer.pass(200)
        }
        timer.pass(600_000)
        assertNull(watch.notice)
        assertEquals(0, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun theTimeCountsFromTheFirstStateAndTheWordsAreTheNewest() {
        watch.state(other)
        timer.pass(3_000)
        // A state comes for other reasons too. It has nobody wait longer.
        val next = state("differs", "Device is at 44.1 kHz / 16-bit; track is 48 kHz / 24-bit")
        watch.state(next)
        timer.pass(1_999)
        assertNull(watch.notice)
        timer.pass(1)
        assertEquals(next.device?.matchText, watch.notice)
        // On show, it follows RateCue's words at once.
        watch.state(other)
        assertEquals(words, watch.notice)
        assertEquals(1, changes)
    }

    @Test
    fun aPauseAndALostConnectionHaveItBeginAnew() {
        for (between in listOf(state(null, player = "paused"), state("differs", words, player = "paused"), null)) {
            watch.state(other)
            timer.pass(4_000)
            watch.state(between)
            timer.pass(4_000)
            assertNull(watch.notice)
            watch.state(other)
            timer.pass(4_000)
            assertNull(watch.notice)
            timer.pass(1_000)
            assertEquals(words, watch.notice)
            // What is on show goes at once too, and has to stand anew.
            watch.state(between)
            assertNull(watch.notice)
        }
        assertEquals(3, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun whatRateCueMeansAndWhatTheListenerChoseIsNoFault() {
        // The device is ahead of the track on purpose, or at more bits. Or RateCue is not set to switch it.
        for (meant in listOf(state("onPurpose", words), state("differs", words, switching = false), state("almost", words), state("differs"), state(null))) {
            watch.state(meant)
            timer.pass(600_000)
            assertNull(watch.notice)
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
}
