// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals

/** Which states are shown as they come, and which one waits. */
class StateTests {
    private val timer = FakeTimer()

    /** The states as they were shown: a track by its title, a state without one by its notices, and no state as a dash. */
    private val shown = ArrayList<String>()
    private val watch = StateWatch(timer) { state ->
        shown.add(if (state == null) "-" else state.track?.title ?: ("none " + state.notices.joinToString(",")).trim())
    }

    private val noFormat = RemoteState.Format(false, null, null, null, false, false, null, false, null)

    private fun state(title: String?, vararg notices: String, running: Boolean = true) = RemoteState(
        atMillis = null,
        music = RemoteState.Music(running, allowed = true, if (title == null) Player.Stopped else Player.Playing, volume = null),
        track = title?.let { RemoteState.Track(it, "", "", null, null, null, fromCatalog = false, artwork = null) },
        format = noFormat,
        next = null,
        device = null,
        notices = notices.toList(),
    )

    private val unanswered = state(null, Notices.MUSIC_NOT_ANSWERING)

    @Test
    fun whatHasATrackIsShownAsItComes() {
        watch.came(state("One"))
        watch.came(state("Two"))
        assertEquals(listOf("One", "Two"), shown)
    }

    @Test
    fun oneLookThatCameToNothingIsNotShown() {
        watch.came(state("One"))
        watch.came(unanswered)
        timer.pass(250)
        watch.came(state("One"))
        timer.pass(60_000)
        assertEquals(listOf("One", "One"), shown)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun norIsOneThatTheHelperFollowsAtTheFifthSecond() {
        watch.came(state("One"))
        watch.came(unanswered)
        // A second more than the helper's longest time between two looks.
        timer.pass(5_900)
        watch.came(state("Two"))
        assertEquals(listOf("One", "Two"), shown)
    }

    @Test
    fun aMusicThatGoesOnNotAnsweringIsShownAfterAWhile() {
        watch.came(state("One"))
        watch.came(unanswered)
        timer.pass(StateWatch.WAITS - 1)
        assertEquals(listOf("One"), shown)
        // Another such look has it wait no longer, and the newest is the one that is shown.
        watch.came(state(null, Notices.MUSIC_NOT_ANSWERING, Notices.RATECUE_NOT_RUNNING))
        timer.pass(1)
        assertEquals(listOf("One", "none musicNotAnswering,ratecueNotRunning"), shown)
        watch.came(unanswered)
        assertEquals("none musicNotAnswering", shown.last(), "With no track on show there is nothing to keep.")
        timer.pass(60_000)
        assertEquals(3, shown.size)
    }

    @Test
    fun aMusicThatDoesNotAnswerFromTheStartIsSaidAtOnce() {
        watch.came(unanswered)
        assertEquals(listOf("none musicNotAnswering"), shown)
    }

    @Test
    fun thatMusicWasClosedOrStoppedIsShownAtOnce() {
        watch.came(state("One"))
        watch.came(state(null, running = false))
        watch.came(state("Two"))
        watch.came(state(null))
        assertEquals(listOf("One", "none", "Two", "none"), shown)
    }

    @Test
    fun aConnectionThatGoesTakesWhatWaitsAlong() {
        watch.came(state("One"))
        watch.came(unanswered)
        watch.came(null)
        timer.pass(60_000)
        assertEquals(listOf("One", "-"), shown)
    }
}
