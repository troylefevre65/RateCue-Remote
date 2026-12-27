// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.io.ByteArrayOutputStream
import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class BonjourTests {
    /** Writes a packet as a Mac does: a name that was written before is not written again, but pointed to. */
    private class Packet(number: Int = NUMBER, flags: Int = 0x8400, questions: Int = 1, answers: Int = 1, more: Int) {
        private val out = ByteArrayOutputStream()
        private val places = HashMap<List<String>, Int>()

        val bytes: ByteArray get() = out.toByteArray()

        init {
            for (field in intArrayOf(number, flags, questions, answers, 0, more)) two(field)
        }

        fun two(value: Int) = apply {
            out.write(value shr 8)
            out.write(value)
        }

        private fun name(labels: List<String>) {
            var rest = labels
            while (rest.isNotEmpty()) {
                val written = places[rest]
                if (written != null) {
                    two(0xC000 or written)
                    return
                }
                places[rest] = out.size()
                val bytes = rest.first().toByteArray()
                out.write(bytes.size)
                out.write(bytes)
                rest = rest.drop(1)
            }
            out.write(0)
        }

        fun question(vararg labels: String) = apply {
            name(labels.toList())
            two(12)
            two(1)
        }

        private fun record(labels: List<String>, type: Int, ttl: Int, kind: Int = 0x8001, content: () -> Unit) = apply {
            name(labels)
            two(type)
            two(kind)
            two(ttl shr 16)
            two(ttl)
            // The length is known once what it is the length of has been written.
            val at = out.size()
            two(0)
            content()
            val all = out.toByteArray()
            val size = all.size - at - 2
            all[at] = (size shr 8).toByte()
            all[at + 1] = size.toByte()
            out.reset()
            out.write(all)
        }

        fun offers(name: String, service: List<String> = SERVICE, ttl: Int = 10) =
            record(service, 12, ttl, kind = 1) { name(listOf(name) + service) }

        fun place(name: String, port: Int, host: String, ttl: Int = 10) = record(listOf(name) + SERVICE, 33, ttl) {
            two(0)
            two(0)
            two(port)
            name(listOf(host, "local"))
        }

        fun text(name: String, vararg entries: String, service: List<String> = SERVICE) = record(listOf(name) + service, 16, 10) {
            for (entry in entries) {
                val bytes = entry.toByteArray()
                out.write(bytes.size)
                out.write(bytes)
            }
        }

        fun four(host: String, address: String, ttl: Int = 10) = record(listOf(host, "local"), 1, ttl) {
            for (part in address.split('.')) out.write(part.toInt())
        }

        /** The address in eight groups, with none left out. */
        fun six(host: String, address: String) = record(listOf(host, "local"), 28, 10) {
            for (group in address.split(':')) two(group.toInt(16))
        }
    }

    /** What a Mac was seen to answer: the helper, its place, its text, something of the Mac itself, and its addresses. */
    private fun aMacsAnswer(number: Int = NUMBER, flags: Int = 0x8400) = Packet(number, flags, more = 6)
        .question(*SERVICE.toTypedArray())
        .offers("Study")
        .place("Study", 47_826, "Mac-in-the-study")
        .text("Study", "v=1", "id=$ID")
        .text("Study", "model=Mac16,10", "osxvers=26", "icolor=2", service = listOf("_device-info", "_tcp", "local"))
        .six("Mac-in-the-study", "fe80:0:0:0:1c2b:3a4d:5e6f:7a8b")
        .six("Mac-in-the-study", "fd12:3456:789a:1:1c2b:3a4d:5e6f:7a8b")
        .four("Mac-in-the-study", "192.168.7.20")
        .bytes

    private val study = Sighting("Study", "192.168.7.20", 47_826, ID)

    private fun read(packet: ByteArray, number: Int = NUMBER, length: Int = packet.size) =
        Bonjour.answer(packet, length, Wire.SERVICE_TYPE, number)

    @Test
    fun theQuestionIsWrittenAsEveryResponderReadsIt() {
        val name = byteArrayOf(15) + "_ratecue-remote".toByteArray() + 4 + "_tcp".toByteArray() + 5 + "local".toByteArray() + 0
        val before = byteArrayOf(0x12, 0x34, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0)
        assertContentEquals(before + name + byteArrayOf(0, 12, 0, 1), Bonjour.question(Wire.SERVICE_TYPE, 0x1234))
        // The number is written whole, whatever it is.
        assertContentEquals(byteArrayOf(-1, -2), Bonjour.question(Wire.SERVICE_TYPE, 0xFFFE).copyOf(2))
    }

    @Test
    fun aMacsAnswerNamesItsHelper() {
        assertEquals(listOf(study), read(aMacsAnswer()))
        // What stands behind the packet in the room it was read into is not a part of it.
        val roomy = aMacsAnswer() + ByteArray(500) { 0x55 }
        assertEquals(listOf(study), read(roomy, length = aMacsAnswer().size))
        // Nor is a length believed that is longer than the room.
        assertEquals(listOf(study), read(aMacsAnswer(), length = 9_000))
    }

    @Test
    fun twoHelpersInOneAnswerAreTwo() {
        val packet = Packet(answers = 2, more = 6)
            .question(*SERVICE.toTypedArray())
            .offers("Study").offers("Hi-Fi")
            .place("Study", 47_826, "one").place("Hi-Fi", 47_827, "two")
            .text("Study", "id=$ID").text("Hi-Fi", "v=1", "id=fedcba9876543210")
            .four("one", "192.168.7.20").four("two", "10.0.0.9")
        assertEquals(listOf(study, Sighting("Hi-Fi", "10.0.0.9", 47_827, "fedcba9876543210")), read(packet.bytes))
    }

    @Test
    fun capitalsMakeNoOtherName() {
        val packet = Packet(more = 3)
            .question("_RATECUE-remote", "_TCP", "Local")
            .offers("Study", service = listOf("_RateCue-Remote", "_Tcp", "LOCAL"))
            .place("Study", 47_826, "Mac").text("Study", "ID=$ID")
            .four("MAC", "192.168.7.20")
        assertEquals(listOf(study), read(packet.bytes))
    }

    @Test
    fun aNameIsTakenAsItIsWritten() {
        // A name may have spaces, points and letters of every kind in it. All of them are one part.
        val name = "Küche, 2. Stock – 音楽"
        val packet = Packet(more = 2).question(*SERVICE.toTypedArray()).offers(name).place(name, 47_826, "Mac").four("Mac", "192.168.7.20")
        assertEquals(listOf(Sighting(name, "192.168.7.20", 47_826, null)), read(packet.bytes))
    }

    @Test
    fun onlyTheAnswerToThisQuestionIsRead() {
        assertEquals(emptyList(), read(aMacsAnswer(), number = NUMBER + 1))
        assertEquals(emptyList(), read(aMacsAnswer(number = 0)))
        // A question is not an answer, nor is one that tells of a fault, nor one of another kind.
        assertEquals(emptyList(), read(aMacsAnswer(flags = 0)))
        assertEquals(emptyList(), read(aMacsAnswer(flags = 0x8403)))
        assertEquals(emptyList(), read(aMacsAnswer(flags = 0xA400)))
        // The question itself, come back.
        assertEquals(emptyList(), read(Bonjour.question(Wire.SERVICE_TYPE, NUMBER)))
    }

    @Test
    fun anotherServiceIsNoHelper() {
        val other = listOf("_http", "_tcp", "local")
        val packet = Packet(more = 3).question(*other.toTypedArray()).offers("Study", service = other)
            .place("Study", 47_826, "Mac").text("Study", "id=$ID").four("Mac", "192.168.7.20")
        assertEquals(emptyList(), read(packet.bytes))
    }

    @Test
    fun whatIsTakenBackIsNotThere() {
        fun packet(offer: Int = 10, place: Int = 10, address: Int = 10) = Packet(more = 2).question(*SERVICE.toTypedArray())
            .offers("Study", ttl = offer).place("Study", 47_826, "Mac", ttl = place).four("Mac", "192.168.7.20", ttl = address).bytes
        assertEquals(listOf(study.copy(id = null)), read(packet()))
        assertEquals(emptyList(), read(packet(offer = 0)))
        assertEquals(emptyList(), read(packet(place = 0)))
        assertEquals(emptyList(), read(packet(address = 0)))
        // More than two bytes hold: it is there for eighteen hours and twelve minutes.
        assertEquals(listOf(study.copy(id = null)), read(packet(offer = 65_536)))
    }

    @Test
    fun aHelperWithNoPlaceToGoToIsLeftOut() {
        fun begun(more: Int) = Packet(more = more).question(*SERVICE.toTypedArray()).offers("Study")
        assertEquals(emptyList(), read(begun(1).four("Mac", "192.168.7.20").bytes))
        assertEquals(emptyList(), read(begun(1).place("Study", 47_826, "Mac").bytes))
        assertEquals(emptyList(), read(begun(2).place("Study", 0, "Mac").four("Mac", "192.168.7.20").bytes))
        assertEquals(emptyList(), read(begun(2).place("Study", 47_826, "Mac").four("Another-Mac", "192.168.7.20").bytes))
    }

    @Test
    fun theAddressIsOneOfTheHomeNetworkThatCanBeGoneTo() {
        fun found(vararg addresses: String): String? {
            val packet = Packet(more = 1 + addresses.size).question(*SERVICE.toTypedArray()).offers("Study").place("Study", 47_826, "Mac")
            for (address in addresses) if ('.' in address) packet.four("Mac", address) else packet.six("Mac", address)
            return read(packet.bytes).singleOrNull()?.host
        }
        val linkLocal = "fe80:0:0:0:1:2:3:4"
        val own = "fd12:3456:789a:1:0:0:0:20"
        assertEquals("192.168.7.20", found(linkLocal, own, "169.254.8.8", "192.168.7.20"))
        // The first of two that are as good.
        assertEquals("192.168.7.20", found("192.168.7.20", "10.0.0.9"))
        // One that the Mac gave itself for want of another is better than IPv6, and only then taken.
        assertEquals("169.254.8.8", found(own, "169.254.8.8"))
        assertEquals(own, found(linkLocal, own))
        assertEquals(null, found(linkLocal))
        // Nothing outside the home network is gone to, nor this device itself.
        for (address in listOf("17.253.144.10", "8.8.8.8", "127.0.0.1", "0.0.0.0", "224.0.0.251", "2001:db8:0:0:0:0:0:1", "0:0:0:0:0:0:0:1")) {
            assertEquals(null, found(address), address)
        }
    }

    @Test
    fun theIdIsReadFromAmongTheRest() {
        fun id(vararg entries: String): String? {
            val packet = Packet(more = 3).question(*SERVICE.toTypedArray()).offers("Study")
                .place("Study", 47_826, "Mac").text("Study", *entries).four("Mac", "192.168.7.20")
            return read(packet.bytes).single().id
        }
        assertEquals(ID, id("v=1", "id=$ID"))
        assertEquals(ID, id("id=$ID", "id=another", "v=1"))
        assertEquals(null, id("v=1", "idea=good", "id"))
        assertEquals(null, id("id="))
        // A text with nothing in it is one empty entry.
        assertEquals(null, id(""))
        assertEquals(null, id())
    }

    @Test
    fun aPacketCutShortSaysNothing() {
        val whole = aMacsAnswer()
        for (length in 0 until whole.size) {
            assertEquals(emptyList(), read(whole, length = length), "$length bytes")
            assertEquals(emptyList(), read(whole.copyOf(length)), "$length bytes")
        }
    }

    @Test
    fun aNameThatGoesInCirclesIsNotFollowed() {
        val begin = byteArrayOf(0x12, 0x34, 0x84.toByte(), 0, 0, 1, 0, 1, 0, 0, 0, 0)
        // It points to itself, to one that points back, and to its own beginning.
        assertEquals(emptyList(), read(begin + byteArrayOf(0xC0.toByte(), 12) + ByteArray(40), number = 0x1234))
        assertEquals(emptyList(), read(begin + byteArrayOf(0xC0.toByte(), 14, 0xC0.toByte(), 12) + ByteArray(40), number = 0x1234))
        assertEquals(emptyList(), read(begin + byteArrayOf(1, 'a'.code.toByte(), 0xC0.toByte(), 12) + ByteArray(40), number = 0x1234))
        // Beyond the end, and a length of a kind there is none of.
        assertEquals(emptyList(), read(begin + byteArrayOf(0xFF.toByte(), 0xFF.toByte()) + ByteArray(40), number = 0x1234))
        assertEquals(emptyList(), read(begin + byteArrayOf(0x80.toByte(), 1) + ByteArray(40), number = 0x1234))
    }

    @Test
    fun whateverIsSentIsReadWithoutTrouble() {
        val chance = Random(2026)
        val whole = aMacsAnswer()
        var read = 0
        repeat(20_000) { turn ->
            val packet = if (turn % 4 == 0) {
                chance.nextBytes(chance.nextInt(0, 400))
            } else {
                // A real answer with a few of its bytes changed.
                whole.copyOf().also { for (change in 0..chance.nextInt(1, 6)) it[chance.nextInt(it.size)] = chance.nextInt().toByte() }
            }
            for (helper in read(packet)) {
                read += 1
                assertTrue(HomeNetwork.scope(helper.host) == HomeNetwork.Scope.Home, helper.host)
                assertTrue(helper.port in 1..65_535)
            }
        }
        // Many of the changes are to what does not matter, and those answers still name a helper.
        assertTrue(read > 1_000, "$read")
    }

    private companion object {
        const val NUMBER = 0x4D2F
        const val ID = "0123456789abcdef"
        val SERVICE = listOf("_ratecue-remote", "_tcp", "local")
    }
}
