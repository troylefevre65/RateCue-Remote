// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.link

import org.ratecue.remote.core.Bonjour
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Wire
import java.net.DatagramPacket
import java.net.InetSocketAddress
import java.net.MulticastSocket
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.SynchronousQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import kotlin.random.Random

/**
 * Sends the question who offers the helper's service, and listens for a moment for what answers it.
 *
 * Each question has a socket of its own, which is closed when the moment is over. So nothing of it
 * lives on in the system: on an older Android a search that lives in the system's own Bonjour
 * program can bring that program down as it is ended, and the device's whole network with it.
 */
class Asker(
    /** What ties a socket to each network it is to ask on. A single one that does nothing leaves that to the system. */
    private val ways: () -> List<(MulticastSocket) -> Unit>,
    /** Called with the helpers of one answer, on a thread of the asker's own. */
    private val heard: (List<Sighting>) -> Unit,
    private val everybody: InetSocketAddress = InetSocketAddress(Bonjour.GROUP, Bonjour.PORT),
    /** How long each question is listened for, in milliseconds. */
    private val listens: Long = LISTENS,
) {
    private val threads = ThreadPoolExecutor(0, MOST_AT_ONCE, 5, TimeUnit.SECONDS, SynchronousQueue()) { work ->
        Thread(work, "ratecue-remote-asker").apply { isDaemon = true }
    }

    /** Asks once, on every way. It returns at once. */
    fun ask() {
        for (way in ways()) {
            try {
                threads.execute { ask(way) }
            } catch (_: RejectedExecutionException) {
                // As many as may be are out already, and the next question comes soon.
            }
        }
    }

    private fun ask(way: (MulticastSocket) -> Unit) {
        try {
            MulticastSocket().use { socket ->
                way(socket)
                // As every packet of Bonjour has it: one that has come through a router has less left.
                socket.timeToLive = 255
                val number = Random.nextInt(1, 65_536)
                val question = Bonjour.question(Wire.SERVICE_TYPE, number)
                socket.send(DatagramPacket(question, question.size, everybody))
                val until = System.nanoTime() + listens * 1_000_000
                val room = ByteArray(Bonjour.LONGEST)
                while (true) {
                    val left = (until - System.nanoTime()) / 1_000_000
                    if (left <= 0) return
                    socket.soTimeout = left.toInt()
                    val packet = DatagramPacket(room, room.size)
                    socket.receive(packet)
                    val helpers = Bonjour.answer(room, packet.length, Wire.SERVICE_TYPE, number)
                    if (helpers.isNotEmpty()) heard(helpers)
                }
            }
        } catch (_: Exception) {
            // The moment is over, or there is no network to ask on, or the device does not let this app ask there.
            // The next question comes soon, and none of it is a reason for the app to end.
        }
    }

    companion object {
        /** The slowest of forty answers over Wi-Fi took 394. */
        const val LISTENS = 1_500L

        /** The questions that are out at once: each waits for its answers longer than it is until the next. */
        private const val MOST_AT_ONCE = 6
    }
}
