// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

/**
 * What to say where the helper cannot be reached and the reason is this device's own network.
 *
 * Android can say that the device has Wi-Fi when nothing gets out of it. On an older one the
 * program that keeps the routes can come down, and is started again without them. They come back
 * when Wi-Fi is turned off and on, and not by waiting, so the listener is told to do that. A Wi-Fi
 * that has only just come has no routes for a moment either, and nothing is said of that.
 *
 * A VPN on the device can take everything that its apps send, what is meant for the home network
 * too. None of it comes to the Mac then, and the listener is told that a VPN is on. The helper may
 * be out of reach for another reason all the same, so the words do not say that it is the VPN's doing.
 */
class WayOut(private val timer: Timer) {
    /** When the tries in a row began that did not get out of this device. */
    private var since: Long? = null

    /**
     * What to say of a try in which nobody was reached, or null where there is nothing to say but
     * that. `stayed` is true where the system had no way to send anything, `onNetwork` where
     * Android says that the device has Wi-Fi or a cable, and `vpn` where a VPN takes what is sent there.
     */
    fun words(stayed: Boolean, onNetwork: Boolean, vpn: Boolean = false): String? {
        if (!stayed || !onNetwork || vpn) since = null
        if (!onNetwork) return NOT_ON_WIFI
        if (vpn) return A_VPN_IS_ON
        if (!stayed) return null
        val now = timer.tick()
        val first = since ?: now.also { since = it }
        return if (now - first >= LASTS) NOTHING_GETS_OUT else null
    }

    /** A try got somewhere, or the device has another network than before. */
    fun anew() {
        since = null
    }

    /** One of a VPN's routes that has an address: how many of the address's first bits it fixes, and whether what goes there is left out of the VPN. */
    data class Route(val bits: Int, val leftOut: Boolean = false)

    companion object {
        /**
         * Whether a VPN takes what is sent to an address, by those of its routes that have the
         * address. The narrowest of them counts, as for any route. A VPN with none for it leaves it alone.
         */
        fun takes(routes: List<Route>): Boolean = routes.maxByOrNull { it.bits }?.leftOut == false

        /** Longer than a Wi-Fi takes that has only just come, in milliseconds. */
        const val LASTS = 5_000L

        const val NOT_ON_WIFI = "The helper cannot be reached: this device is not on Wi-Fi."
        const val NOTHING_GETS_OUT = "The helper cannot be reached: this device's Wi-Fi lets nothing out. Turn Wi-Fi off and on again."
        const val A_VPN_IS_ON = "The helper cannot be reached: this device has a VPN on. Allow the local network in the VPN's settings, or turn it off."
    }
}
