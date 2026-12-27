// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Wire
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.net.SocketException
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.test.AfterTest
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNotEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** The question goes to a socket of the test's own on this machine, and to nobody on the network. */
class AskerTests {
    private val everybody = DatagramSocket(InetSocketAddress(InetAddress.getLoopbackAddress(), 0))
    private val questions = LinkedBlockingQueue<Pair<ByteArray, InetSocketAddress>>()
    private val found = LinkedBlockingQueue<List<Sighting>>()

    /** What is sent back to each question. */
    @Volatile
    private var answers: (question: ByteArray) -> List<ByteArray> = { emptyList() }

    init {
        thread(isDaemon = true) {
            val packet = DatagramPacket(ByteArray(9_000), 9_000)
            try {
                while (true) {
                    packet.length = 9_000
                    everybody.receive(packet)
                    val question = packet.data.copyOf(packet.length)
                    val from = packet.socketAddress as InetSocketAddress
                    questions.add(question to from)
                    for (answer in answers(question)) everybody.send(DatagramPacket(answer, answer.size, from))
                }
            } catch (_: SocketException) {
                // The test is over.
            }
        }
    }

    @AfterTest
    fun close() = everybody.close()

    private fun asker(ways: List<(MulticastSocket) -> Unit> = listOf {}, listens: Long = 1_000) =
        Asker({ ways }, found::add, everybody.localSocketAddress as InetSocketAddress, listens)

    /** An answer to the question that names one helper, by its number and the question itself with three records after it. */
    private fun naming(question: ByteArray, name: String = "Study", last: Int = 20): ByteArray {
        // The question's name begins at 12, and the helper's own name stands after the first record's beginning.
        val service = byteArrayOf(0xC0.toByte(), 12)
        val label = byteArrayOf(name.length.toByte()) + name.toByteArray() + service
        fun record(of: ByteArray, type: Int, content: ByteArray) =
            of + byteArrayOf(0, type.toByte(), 0, 1, 0, 0, 0, 10, 0, content.size.toByte()) + content
        val host = byteArrayOf(3) + "mac".toByteArray() + 0
        val port = byteArrayOf((PORT shr 8).toByte(), PORT.toByte())
        return question.copyOf(2) + byteArrayOf(0x84.toByte(), 0, 0, 1, 0, 1, 0, 0, 0, 2) + question.copyOfRange(12, question.size) +
            record(service, 12, label) +
            record(label, 33, byteArrayOf(0, 0, 0, 0) + port + host) +
            record(host, 1, byteArrayOf(192.toByte(), 168.toByte(), 7, last.toByte()))
    }

    private fun next(): List<Sighting>? = found.poll(3, TimeUnit.SECONDS)

    @Test
    fun aQuestionIsAnsweredWithWhereTheHelperIs() {
        answers = { listOf(naming(it)) }
        asker().ask()
        assertEquals(listOf(Sighting("Study", "192.168.7.20", PORT, null)), next())
        val (question, _) = questions.take()
        // One question, for the service, of a number that is not nothing.
        assertContentEquals(byteArrayOf(0, 0, 0, 1, 0, 0, 0, 0, 0, 0), question.copyOfRange(2, 12))
        assertNotEquals(0, (question[0].toInt() and 0xFF shl 8) or (question[1].toInt() and 0xFF))
        assertTrue(String(question, Charsets.ISO_8859_1).contains(Wire.SERVICE_TYPE.substringBefore('.')))
    }

    @Test
    fun everyHelperThatAnswersIsHeard() {
        answers = { listOf(naming(it, "Study", 20), naming(it, "Hi-Fi", 21)) }
        asker().ask()
        assertEquals(setOf("192.168.7.20", "192.168.7.21"), setOf(next()?.single()?.host, next()?.single()?.host))
    }

    @Test
    fun whatIsNoAnswerIsPassedOver() {
        answers = { question ->
            val another = naming(question, "Another").also { it[1] = (it[1] + 1).toByte() }
            listOf(byteArrayOf(), byteArrayOf(1, 2, 3), question, another, naming(question).copyOf(60), naming(question))
        }
        asker().ask()
        assertEquals("Study", next()?.single()?.name)
        assertNull(found.poll(200, TimeUnit.MILLISECONDS))
    }

    @Test
    fun eachWayHasAQuestionOfItsOwn() {
        answers = { listOf(naming(it)) }
        val tied = LinkedBlockingQueue<MulticastSocket>()
        // Two ways have no network behind them any longer, or none for this app, and the others are not the worse for it.
        asker(listOf({ tied.add(it) }, { throw IOException("no such network") }, { throw SecurityException("not yours") }, { tied.add(it) })).ask()
        assertEquals("Study", next()?.single()?.name)
        assertEquals("Study", next()?.single()?.name)
        val (first, from) = questions.take()
        val (second, alsoFrom) = questions.take()
        assertNotEquals(from.port, alsoFrom.port)
        assertEquals(2, tied.size)
        assertContentEquals(first.copyOfRange(2, first.size), second.copyOfRange(2, second.size))
    }

    @Test
    fun theSocketIsClosedWhenTheMomentIsOver() {
        val tied = LinkedBlockingQueue<MulticastSocket>()
        asker(listOf { tied.add(it) }, listens = 150).ask()
        val socket = tied.take()
        questions.take()
        val until = System.nanoTime() + 3_000_000_000
        while (!socket.isClosed && System.nanoTime() < until) Thread.sleep(10)
        assertTrue(socket.isClosed)
        assertEquals(0, found.size)
    }

    @Test
    fun askingAgainAndAgainPilesNothingUp() {
        val tied = LinkedBlockingQueue<MulticastSocket>()
        val asker = asker(listOf { tied.add(it) }, listens = 300)
        repeat(200) { asker.ask() }
        Thread.sleep(100)
        assertEquals(6, tied.size)
        // And it asks again once those are over.
        Thread.sleep(500)
        asker.ask()
        Thread.sleep(100)
        assertEquals(7, tied.size)
    }

    private companion object {
        const val PORT = 47_826
    }
}
