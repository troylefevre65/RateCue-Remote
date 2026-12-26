// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.io.ByteArrayOutputStream

/**
 * The question who on the home network offers a service, and what an answer to it says.
 *
 * It is asked as somebody asks who does not speak all of Bonjour (RFC 6762, 5.1 and 6.7): one
 * packet to everybody, from a port of the asker's own. Each Mac that offers the service answers
 * that port alone, with its port, its address and its `id` in one packet.
 *
 * An answer comes from whoever on the network sends one. So nothing is made of a packet that is
 * not such an answer, and whether a helper is the paired one is decided by its certificate, when
 * the connection is made.
 */
object Bonjour {
    /** Where every device that speaks Bonjour listens. */
    const val GROUP = "224.0.0.251"
    const val PORT = 5_353

    /** The longest packet there is, in bytes (RFC 6762, 17). */
    const val LONGEST = 9_000

    /** Who offers `service`, which is written `_name._tcp`? The answers bring `number` back, 1 to 65535. */
    fun question(service: String, number: Int): ByteArray {
        val packet = ByteArrayOutputStream()
        fun two(value: Int) {
            packet.write(value shr 8 and 0xFF)
            packet.write(value and 0xFF)
        }
        // Its number, no marks, one question, and no records of any kind.
        for (field in intArrayOf(number, 0, 1, 0, 0, 0)) two(field)
        for (label in labels(service)) {
            val bytes = label.toByteArray(Charsets.UTF_8)
            packet.write(bytes.size)
            packet.write(bytes, 0, bytes.size)
        }
        packet.write(0)
        two(PTR)
        two(INTERNET)
        return packet.toByteArray()
    }

    /** The helpers named by the first `length` bytes of `packet`, where they answer the question of that `number`. */
    fun answer(packet: ByteArray, length: Int, service: String, number: Int): List<Sighting> {
        val said = Answer()
        try {
            said.read(Reader(packet, minOf(length, packet.size)), number)
        } catch (_: Garbled) {
            return emptyList()
        }
        return said.helpers(Name(labels(service)))
    }

    private fun labels(service: String) = service.split('.') + "local"

    /** A name, which is the same in capitals or not. */
    private class Name(val labels: List<String>) {
        private val key = labels.map { it.lowercase() }

        /** The name without its first part: of a helper's, the service it is one of. */
        val rest: Name get() = Name(labels.drop(1))

        override fun equals(other: Any?): Boolean = other is Name && other.key == key

        override fun hashCode(): Int = key.hashCode()
    }

    private class Place(val port: Int, val host: Name)

    /** Thrown where a packet is not what it says it is. */
    private class Garbled : Exception()

    /** What one packet says. */
    private class Answer {
        private val offered = LinkedHashSet<Name>()
        private val places = HashMap<Name, Place>()
        private val ids = HashMap<Name, String>()
        private val addresses = HashMap<Name, ArrayList<String>>()

        fun read(from: Reader, number: Int) {
            if (from.two() != number) throw Garbled()
            // It is an answer, to a question of the ordinary kind, and tells of no fault.
            if (from.two() and 0xF80F != 0x8000) throw Garbled()
            val questions = from.two()
            val records = from.two() + from.two() + from.two()
            repeat(questions) {
                from.name()
                from.skip(4)
            }
            repeat(records) { record(from) }
        }

        private fun record(from: Reader) {
            val name = from.name()
            val type = from.two()
            // The first bit of the kind says in Bonjour that older records of the name are to be forgotten.
            val internet = from.two() and 0x7FFF == INTERNET
            // A record that is to be kept for no time at all takes back what it says.
            val stands = from.two() or from.two() != 0
            val size = from.two()
            val end = from.at + size
            if (internet && stands) when (type) {
                PTR -> from.name().let { if (it.rest == name) offered.add(it) }
                SRV -> {
                    from.skip(4)
                    places[name] = Place(from.two(), from.name())
                }
                TXT -> id(from, end)?.let { ids[name] = it }
                A -> if (size == 4) addresses.getOrPut(name, ::ArrayList).add(List(4) { from.one() }.joinToString("."))
                AAAA -> if (size == 16) addresses.getOrPut(name, ::ArrayList).add(List(8) { from.two().toString(16) }.joinToString(":"))
            }
            from.goTo(end)
        }

        /** The value of `id` in what a helper says of itself. */
        private fun id(from: Reader, end: Int): String? {
            while (from.at < end) {
                val entry = from.text(from.one())
                if (entry.startsWith("id=", ignoreCase = true)) return entry.substring(3).ifEmpty { null }
            }
            return null
        }

        fun helpers(service: Name): List<Sighting> = offered.filter { it.rest == service }.mapNotNull { name ->
            val place = places[name]?.takeIf { it.port != 0 } ?: return@mapNotNull null
            val address = best(addresses[place.host].orEmpty()) ?: return@mapNotNull null
            Sighting(name.labels.first(), address, place.port, ids[name])
        }

        /**
         * The address to go to. One of IPv4 is taken when there is one, and one that the device gave
         * itself because nobody gave it any only when there is no other. A link-local address of IPv6
         * needs the name of the network interface with it, which the connection has no way to pass on.
         */
        private fun best(all: List<String>): String? {
            val home = all.filter { HomeNetwork.scope(it) == HomeNetwork.Scope.Home }
            return home.firstOrNull { '.' in it && !it.startsWith("169.254.") }
                ?: home.firstOrNull { '.' in it }
                ?: home.firstOrNull { it.substringBefore(':').toInt(16) and 0xFFC0 != 0xFE80 }
        }
    }

    /** Reads a packet from its first byte on, and never past its end. */
    private class Reader(private val bytes: ByteArray, private val length: Int) {
        var at = 0
            private set

        private fun byte(place: Int): Int = if (place in 0 until length) bytes[place].toInt() and 0xFF else throw Garbled()

        fun one(): Int = byte(at).also { at += 1 }

        fun two(): Int = (one() shl 8) or one()

        fun skip(count: Int) = goTo(at + count)

        fun goTo(place: Int) {
            if (place < at || place > length) throw Garbled()
            at = place
        }

        fun text(size: Int): String {
            val start = at
            skip(size)
            return String(bytes, start, size, Charsets.UTF_8)
        }

        /** A name may end in the place of another, where the rest of it stands. No name goes from place to place for ever. */
        fun name(): Name {
            val labels = ArrayList<String>()
            var place = at
            var after: Int? = null
            var steps = 0
            while (true) {
                steps += 1
                if (steps > MOST_STEPS) throw Garbled()
                val size = byte(place)
                when {
                    size == 0 -> {
                        at = after ?: (place + 1)
                        return Name(labels)
                    }
                    size and 0xC0 == 0xC0 -> {
                        if (after == null) after = place + 2
                        place = (size and 0x3F shl 8) or byte(place + 1)
                    }
                    size > 63 -> throw Garbled()
                    else -> {
                        if (place + 1 + size > length) throw Garbled()
                        labels.add(String(bytes, place + 1, size, Charsets.UTF_8))
                        place += 1 + size
                    }
                }
            }
        }
    }

    private const val A = 1
    private const val PTR = 12
    private const val TXT = 16
    private const val AAAA = 28
    private const val SRV = 33
    private const val INTERNET = 1

    /** More parts than any name has. */
    private const val MOST_STEPS = 64
}
