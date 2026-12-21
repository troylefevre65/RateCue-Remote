// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.net.URI
import java.security.MessageDigest
import kotlin.io.encoding.Base64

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
         * Reads a fingerprint written as 64 hexadecimal digits, with or without colons between the
         * bytes, or as base64. Null when `text` is neither.
         */
        fun parse(text: String): Fingerprint? {
            val plain = text.trim().replace(":", "")
            if (plain.length == 64 && plain.all { it.isDigit() || it.lowercaseChar() in 'a'..'f' }) {
                return Fingerprint(ByteArray(32) { plain.substring(it * 2, it * 2 + 2).toInt(16).toByte() })
            }
            val decoded = try {
                Base64.UrlSafe.withPadding(Base64.PaddingOption.PRESENT_OPTIONAL)
                    .decode(plain.replace('+', '-').replace('/', '_'))
            } catch (_: IllegalArgumentException) {
                return null
            }
            return if (decoded.size == 32) Fingerprint(decoded) else null
        }
    }
}

/**
 * What a pairing QR code holds: where the helper is, which certificate is its own, and a secret
 * that is good once and for two minutes.
 *
 * `ratecue-remote://pair?host=…&port=…&cert=…&secret=…`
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
            val secret = fields["secret"]?.takeIf { it.isNotEmpty() && it.length <= 256 }
            if (host == null || port == null || certificate == null || secret == null) return null
            if (host.any { it.isWhitespace() || it == '/' || it == '@' || it == '?' || it == '#' }) return null
            return PairingLink(host, port, certificate, secret)
        }

        /**
         * Undoes percent-escapes and nothing else. A `+` stays a `+`: the helper writes the link
         * as a URL and not as a web form, and a `+` may be part of a base64 value.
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
