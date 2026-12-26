// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class AskingTests {
    private val timer = FakeTimer()
    private val began = timer.now

    /** When each question went out, in milliseconds from the beginning. */
    private val questions = ArrayList<Long>()
    private var changes = 0

    /** Who answers each question, a tenth of a second after it. */
    private var answers: () -> List<Sighting> = { emptyList() }

    private lateinit var asking: Asking

    init {
        asking = Asking(
            timer,
            ask = {
                questions.add(timer.now - began)
                val there = answers()
                // Each answers for itself, in a packet of its own.
                if (there.isNotEmpty()) timer.after(100) { for (one in there) asking.heard(listOf(one)) }
            },
            changed = { changes += 1 },
        )
    }

    private val study = Sighting("Study", "192.168.7.20", 47_826, "0123456789abcdef")
    private val hiFi = Sighting("Hi-Fi", "192.168.7.21", 47_826, "fedcba9876543210")

    @Test
    fun itAsksAtOnceAndSoonAgainAndThenNowAndThen() {
        timer.pass(5_000)
        assertEquals(emptyList(), questions)
        asking.start()
        asking.start()
        timer.pass(14_000)
        assertEquals(listOf(5_000L, 6_000, 8_000, 13_000, 18_000), questions)
        assertEquals(0, changes)
    }

    @Test
    fun whoAnswersIsSeenAndToldOfOnce() {
        answers = { listOf(study, hiFi) }
        asking.start()
        assertEquals(emptyList(), asking.seen)
        timer.pass(60_000)
        assertEquals(listOf(study, hiFi), asking.seen)
        assertEquals(2, changes)
    }

    @Test
    fun oneThatDoesNotAnswerThreeTimesInARowIsGone() {
        var there = listOf(study)
        answers = { there }
        asking.start()
        timer.pass(3_500)
        there = emptyList()
        // The questions at 8, 13 and 18 seconds have no answer. It is counted out as the next one goes.
        timer.pass(19_000)
        assertEquals(listOf(study), asking.seen)
        assertEquals(1, changes)
        timer.pass(600)
        assertEquals(emptyList(), asking.seen)
        assertEquals(2, changes)
        there = listOf(study)
        timer.pass(5_000)
        assertEquals(listOf(study), asking.seen)
        assertEquals(3, changes)
    }

    @Test
    fun answersThatGetLostNowAndThenMakeNoDifference() {
        var turn = 0
        answers = { if (turn++ % 3 == 0) listOf(study) else emptyList() }
        asking.start()
        timer.pass(300_000)
        assertEquals(listOf(study), asking.seen)
        assertEquals(1, changes)
    }

    @Test
    fun aHelperThatHasMovedIsSeenWhereItIsNow() {
        var there = study
        answers = { listOf(there) }
        asking.start()
        timer.pass(4_000)
        there = study.copy(host = "192.168.7.99")
        // Heard there at 8.1 seconds, and moved at the question after it, when the old place has said nothing.
        timer.pass(8_900)
        assertEquals(listOf(study), asking.seen)
        timer.pass(200)
        assertEquals(listOf(there), asking.seen)
        assertEquals(2, changes)
        // Another port is another place too.
        there = there.copy(port = 47_830)
        timer.pass(10_000)
        assertEquals(listOf(there), asking.seen)
        assertEquals(3, changes)
    }

    @Test
    fun aHelperWithTwoWaysInStaysInOnePlace() {
        val other = study.copy(host = "10.0.0.20")
        var both = listOf(study, other)
        answers = { both.also { both = both.reversed() } }
        asking.start()
        timer.pass(120_000)
        assertEquals(listOf(study), asking.seen)
        assertEquals(1, changes)
        // The one way is gone, and the other is taken.
        answers = { listOf(other) }
        timer.pass(12_000)
        assertEquals(listOf(other), asking.seen)
        assertEquals(2, changes)
    }

    @Test
    fun whatItSaysOfItselfIsKeptAsItLastSaidIt() {
        var there = study.copy(id = null)
        answers = { listOf(there) }
        asking.start()
        timer.pass(500)
        there = study
        timer.pass(1_000)
        assertEquals(listOf(study), asking.seen)
        assertEquals(2, changes)
    }

    @Test
    fun nobodyIsAskedWhileItRests() {
        answers = { listOf(study) }
        asking.start()
        timer.pass(4_000)
        answers = { emptyList() }
        asking.rest()
        asking.rest()
        timer.pass(3_600_000)
        assertEquals(3, questions.size)
        assertEquals(0, timer.waiting)
        // It is there still, for nobody was asked about it.
        assertEquals(listOf(study), asking.seen)
        questions.clear()
        val woken = timer.now - began
        asking.wake()
        asking.wake()
        timer.pass(7_900)
        assertEquals(listOf(0L, 1_000, 3_000), questions.map { it - woken })
        assertEquals(listOf(study), asking.seen)
        assertEquals(1, changes)
        // And is gone when it has not answered this time either.
        timer.pass(200)
        assertEquals(emptyList(), asking.seen)
        assertEquals(2, changes)
    }

    @Test
    fun itAsksAnewWhenToldTo() {
        asking.start()
        timer.pass(20_000)
        questions.clear()
        val now = timer.now - began
        asking.again()
        // One has only just gone out.
        timer.pass(300)
        asking.again()
        timer.pass(700)
        assertEquals(listOf(0L, 1_000), questions.map { it - now })
        timer.pass(600)
        asking.again()
        timer.pass(3_000)
        assertEquals(listOf(0L, 1_000, 1_600, 2_600, 4_600), questions.map { it - now })
    }

    @Test
    fun itIsNotAskedAnewBeforeItBeginsNorWhileItRestsNorAfterItsEnd() {
        asking.again()
        asking.wake()
        asking.rest()
        asking.wake()
        asking.stop()
        assertEquals(0, questions.size)
        asking.start()
        asking.rest()
        timer.pass(10_000)
        asking.again()
        asking.stop()
        asking.again()
        timer.pass(10_000)
        assertEquals(1, questions.size)
        assertEquals(0, changes)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun atTheEndNobodyIsSeen() {
        answers = { listOf(study, hiFi) }
        asking.start()
        timer.pass(500)
        asking.stop()
        assertEquals(emptyList(), asking.seen)
        assertEquals(3, changes)
        // An answer that comes late says nothing.
        asking.heard(listOf(study))
        assertEquals(emptyList(), asking.seen)
        asking.stop()
        assertEquals(3, changes)
        assertEquals(0, timer.waiting)
        // It begins again as it began, also when it was resting at its end.
        asking.start()
        asking.rest()
        asking.stop()
        questions.clear()
        val now = timer.now - began
        asking.start()
        timer.pass(1_500)
        assertEquals(listOf(0L, 1_000), questions.map { it - now })
        assertEquals(listOf(study, hiFi), asking.seen)
    }

    @Test
    fun madeUpAnswersFillNoMemory() {
        asking.start()
        for (number in 1..10_000) asking.heard(listOf(Sighting("Helper $number", "10.0.${number / 256}.${number % 256}", 47_826, null)))
        assertEquals(Asking.MOST, asking.seen.size)
        assertTrue(changes <= Asking.MOST)
    }
}
