// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.net.URI
import java.security.MessageDigest

/**
 * The SHA-256 of the helper's certificate. It is what identifies the helper: a paired handset
 * talks to the helper whose certificate has this fingerprint and to no other.
 */
class Fingerprint private constructor(private val bytes: ByteArray) {
    /** All 64 hexadecimal digits, in lower case. */
    val hex: String get() = bytes.joinToString("") { (it.toInt() and 0xFF).toString(16).padStart(2, '0') }

    /** The first 16 hexadecimal digits, which the helper advertises as its `id`. */
    val id: String get() = hex.substring(0, 16)

    /** True when `certificate`, in its DER encoding, is the one this fingerprint was taken from. */
    fun matches(certificate: ByteArray): Boolean = MessageDigest.isEqual(bytes, sha256(certificate))

    override fun equals(other: Any?): Boolean = other is Fingerprint && MessageDigest.isEqual(bytes, other.bytes)

    override fun hashCode(): Int = bytes.contentHashCode()

    override fun toString(): String = hex

    companion object {
        private fun sha256(data: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(data)

        /** The fingerprint of a certificate in its DER encoding. */
        fun of(certificate: ByteArray): Fingerprint = Fingerprint(sha256(certificate))

        /**
         * Reads a fingerprint as the protocol writes it: 64 hexadecimal digits. Capital letters are
         * read too, since they name the same bytes. Null for anything else.
         */
        fun parse(text: String): Fingerprint? {
            if (text.length != 64 || !text.all { it in '0'..'9' || it in 'a'..'f' || it in 'A'..'F' }) return null
            return Fingerprint(ByteArray(32) { text.substring(it * 2, it * 2 + 2).toInt(16).toByte() })
        }
    }

    /**
     * The six digits that two screens show for a person to compare, when the handset paired by a
     * typed code and so had no way of its own to know the helper's certificate: the first eight
     * hexadecimal digits of the fingerprint, read as a number, modulo 1,000,000.
     */
    val checkNumber: String
        get() {
            val value = hex.substring(0, 8).toLong(16) % 1_000_000
            return value.toString().padStart(6, '0')
        }
}

/**
 * What a pairing QR code holds: where the helper is, which certificate is its own, and a secret
 * that is good once and for two minutes.
 *
 * `ratecue-remote://pair?host=192.168.1.20&port=47826&cert=<64 digits>&secret=<32 digits>`
 */
data class PairingLink(val host: String, val port: Int, val certificate: Fingerprint, val secret: String) {
    companion object {
        /** Null when `text` is not a pairing link, or lacks any of its four parts. */
        fun parse(text: String): PairingLink? {
            val link = try {
                URI(text.trim())
            } catch (_: Exception) {
                return null
            }
            if (!link.scheme.equals(Wire.PAIRING_SCHEME, ignoreCase = true)) return null
            if (!link.host.equals("pair", ignoreCase = true)) return null
            val fields = HashMap<String, String>()
            for (pair in link.rawQuery.orEmpty().split('&')) {
                val cut = pair.indexOf('=')
                if (cut <= 0) continue
                val value = unescape(pair.substring(cut + 1)) ?: return null
                if (fields.put(pair.substring(0, cut), value) != null) return null
            }
            val host = fields["host"]?.trim()?.removeSurrounding("[", "]")?.takeIf { it.isNotEmpty() && it.length <= 255 }
            val port = fields["port"]?.toIntOrNull()?.takeIf { it in 1..65_535 }
            val certificate = fields["cert"]?.let(Fingerprint::parse)
            val secret = fields["secret"]?.takeIf(Proof::isSecret)
            if (host == null || port == null || certificate == null || secret == null) return null
            if (host.any { it.isWhitespace() || it == '/' || it == '@' || it == '?' || it == '#' }) return null
            return PairingLink(host, port, certificate, secret)
        }

        /**
         * Undoes percent-escapes and nothing else. A `+` stays a `+`: the helper writes the link
         * as a URL and not as a web form.
         */
        private fun unescape(text: String): String? {
            if ('%' !in text) return text
            val bytes = ArrayList<Byte>(text.length)
            var at = 0
            while (at < text.length) {
                val character = text[at]
                if (character == '%') {
                    val code = text.substring(at + 1, minOf(at + 3, text.length)).takeIf { it.length == 2 }?.toIntOrNull(16)
                        ?: return null
                    bytes.add(code.toByte())
                    at += 3
                } else {
                    for (byte in character.toString().toByteArray(Charsets.UTF_8)) bytes.add(byte)
                    at += 1
                }
            }
            return String(bytes.toByteArray(), Charsets.UTF_8)
        }
    }
}
