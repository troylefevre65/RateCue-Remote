// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * Where an address is, by the address alone. The handset connects only to this device and to the
 * home network, as the helper serves only those: an address that is not private is not tried,
 * whatever named it, a QR code included.
 *
 * It follows the helper's own rule, `PeerScope` in `RemoteCore`, so that the two agree on what
 * the home network is. A name is not an address, and no name is looked up here.
 */
object HomeNetwork {
    enum class Scope { ThisDevice, Home, Outside }

    /** Null when `address` is not an address written in numbers. */
    fun scope(address: String): Scope? {
        // An IPv6 address may carry a zone ("fe80::1%wlan0"), and an IPv4 one may be mapped into IPv6.
        // Anything else after the mark makes the whole a name, or half an escape of a link's, and the
        // system would look it up.
        var text = address.trim().lowercase().removeSurrounding("[", "]")
        val mark = text.indexOf('%')
        if (mark >= 0) {
            val zone = text.substring(mark + 1)
            if (':' !in text.substring(0, mark) || zone.isEmpty() || !zone.all { it in 'a'..'z' || it in '0'..'9' }) return null
            text = text.substring(0, mark)
        }
        if (text.startsWith("::ffff:") && '.' in text) text = text.substring(7)

        if (':' !in text) {
            val parts = text.split('.')
            if (parts.size != 4) return null
            val bytes = parts.map { part ->
                if (part.isEmpty() || part.length > 3 || !part.all { it in '0'..'9' }) return null
                // Some read a number with a zero before it by eights: 010 is 8 to them, and the address another.
                if (part.length > 1 && part[0] == '0') return null
                part.toInt().takeIf { it <= 255 } ?: return null
            }
            val (a, b) = bytes
            return when {
                a == 127 -> Scope.ThisDevice
                a == 10 || (a == 172 && b in 16..31) || (a == 192 && b == 168) || (a == 169 && b == 254) -> Scope.Home
                else -> Scope.Outside
            }
        }
        if (!text.all { it in '0'..'9' || it in 'a'..'f' || it == ':' }) return null
        val groups = text.split(':')
        if (groups.size < 3 || groups.size > 8 || groups.any { it.length > 4 }) return null
        if (text == "::1") return Scope.ThisDevice
        val first = groups.first().toIntOrNull(16) ?: return Scope.Outside
        // Link-local fe80::/10 and unique local fc00::/7.
        return if (first and 0xFFC0 == 0xFE80 || first and 0xFE00 == 0xFC00) Scope.Home else Scope.Outside
    }

    /** True for an address this handset may connect to. */
    fun allows(address: String): Boolean = scope(address).let { it == Scope.Home || it == Scope.ThisDevice }
}
