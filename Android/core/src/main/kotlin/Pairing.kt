// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import java.net.URI
import java.security.MessageDigest

private fun sha256(data: ByteArray): ByteArray = MessageDigest.getInstance("SHA-256").digest(data)

/** Six decimal digits from the first eight hexadecimal ones of a SHA-256: read as a number, modulo 1,000,000. */
private fun sixDigits(hash: ByteArray): String {
    val value = hash.take(4).fold(0L) { number, byte -> (number shl 8) or (byte.toLong() and 0xFF) } % 1_000_000
    return value.toString().padStart(6, '0')
}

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
     * The six digits that two screens show for a person to compare, when the app paired by the
     * code alone and so had no way of its own to know the helper's certificate. They are the same
     * for every pairing. Digits that name the helper leave nothing to compare: [TypedCode].
     */
    val checkNumber: String get() = sixDigits(bytes)
}

/**
 * What a person types where no camera reads the QR code: the twelve digits that the Mac shows.
 *
 * The first six are the pairing's [code], and are what the helper is sent. The last six say which
 * certificate the helper has, so that the app sends nothing to another that answers in its place.
 * They are worked out from the certificate and the code together. The code is new for each pairing
 * and is on the Mac's screen alone, so nobody can have a certificate ready that fits: whoever tries
 * has one chance in a million each time.
 *
 * A helper up to 0.3.16 shows the code alone, which names no helper. What is typed decides which of
 * the two ways a pairing goes, and nothing that comes over the network.
 */
class TypedCode private constructor(val code: String, private val proof: String?) {
    /** What the helper with this certificate shows for the pairing with this code. */
    constructor(code: String, certificate: Fingerprint) : this(code, proof(code, certificate))

    /** All of them, without a space. */
    val digits: String get() = code + proof.orEmpty()

    /** In groups of three, as the Mac shows them. */
    val spaced: String get() = digits.chunked(3).joinToString(" ")

    /** True where the digits say which certificate the helper has. Without that a person has to compare the check number once the pairing is made. */
    val namesTheHelper: Boolean get() = proof != null

    /** Whether the helper with this certificate is the one that shows these digits. Never so of six digits, which name none. */
    fun fits(certificate: Fingerprint): Boolean =
        proof != null && MessageDigest.isEqual(proof.toByteArray(), proof(code, certificate).toByteArray())

    companion object {
        /** What was typed, with the spaces it is shown with or without them. Null for anything but twelve digits or six. */
        fun read(text: String): TypedCode? {
            val digits = text.filterNot { it.isWhitespace() }
            val code = digits.take(6)
            val proof = digits.drop(6)
            if (!Proof.isCode(code) || proof.isNotEmpty() && !Proof.isCode(proof)) return null
            return TypedCode(code, proof.ifEmpty { null })
        }

        private fun proof(code: String, certificate: Fingerprint): String = sixDigits(sha256((certificate.hex + code).toByteArray(Charsets.US_ASCII)))
    }
}

/**
 * What a pairing QR code holds: where the helper is, which certificate is its own, and a secret
 * that is good once and for two minutes.
 *
 * `ratecue-remote://pair?host=192.168.1.20&port=47826&cert=<64 digits>&secret=<32 digits>`
 */
data class PairingLink(val host: String, val port: Int, val certificate: Fingerprint, val secret: String) {
    /** Whether a pairing by this link takes the place of the one with the helper of the certificate `paired`. The same helper, paired anew, takes nobody's place. */
    fun replaces(paired: Fingerprint?): Boolean = paired != null && paired != certificate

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
