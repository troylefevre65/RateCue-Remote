// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.RouteInfo
import android.os.Build
import org.ratecue.remote.core.Asking
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.WayOut
import org.ratecue.remote.link.Asker
import java.io.IOException
import java.net.Inet4Address
import java.net.MulticastSocket
import java.net.NetworkInterface

/**
 * Finds helpers on the home network by the service they advertise with Bonjour, so that no
 * address is typed. What it finds is only where to try: whether a helper is the paired one is
 * decided by its certificate, when the connection is made.
 *
 * Everything here runs on the main thread, and `changed` is called there.
 */
interface Finder {
    /** The helpers seen now. */
    val seen: Collection<Sighting>

    fun start()

    fun stop()

    /**
     * Looks from the beginning, when the tries have reached nobody. What was seen stays while it is
     * found again, so that nobody's list of helpers empties.
     */
    fun again()

    /** The device has a network that it had not. */
    fun networkCame() = Unit

    /** Whether anybody wants to know who is there. Nobody does while the app is connected and no screen lists the helpers. */
    fun wanted(wanted: Boolean) = Unit

    companion object {
        /**
         * From Android 14 on the search is Android's. Before that it runs in the program that keeps
         * the device's network, and can bring it down as it ends: on Dec 26, 2026 a phone with
         * Android 7.0 lost its whole network that way, a second after this app had connected. So on
         * an older Android the app asks the network itself, and leaves that program alone.
         */
        fun of(context: Context, timer: MainTimer, changed: () -> Unit): Finder =
            if (Build.VERSION.SDK_INT >= 34) NsdFinder(context, changed) else AskingFinder(context, timer, changed)
    }
}

/** Asks who is there, again and again: [Asking] has when, and [Asker] how. */
private class AskingFinder(context: Context, timer: MainTimer, changed: () -> Unit) : Finder {
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    private val asker = Asker(::ways, heard = { helpers -> timer.post { asking.heard(helpers) } })
    private val asking: Asking = Asking(timer, asker::ask, changed)

    override val seen: Collection<Sighting> get() = asking.seen

    override fun start() = asking.start()

    override fun stop() = asking.stop()

    override fun again() = asking.again()

    override fun networkCame() = asking.again()

    override fun wanted(wanted: Boolean) = if (wanted) asking.wake() else asking.rest()

    /** One way for each network that may be the home's. Where Android names none, as an old emulated phone's does, the system finds it. */
    private fun ways(): List<(MulticastSocket) -> Unit> {
        val connectivity = connectivity ?: return listOf {}
        val ways = connectivity.homeNetworks().orEmpty().map { network -> { socket: MulticastSocket -> connectivity.tie(socket, network) } }
        return ways.ifEmpty { listOf {} }
    }

    private fun ConnectivityManager.tie(socket: MulticastSocket, network: Network) {
        val bound = try {
            network.bindSocket(socket)
            true
        } catch (_: IOException) {
            // An app that a VPN is for may choose no network, unless the VPN lets it. That VPN may leave the home network
            // alone, and the question goes out all the same once its interface is chosen.
            false
        }
        try {
            // A home network that leads nowhere else has no route for a question to everybody, and needs none on its own interface.
            socket.networkInterface = getLinkProperties(network)?.interfaceName?.let(NetworkInterface::getByName) ?: throw IOException("No interface")
        } catch (none: IOException) {
            // The network's own route is then the way. Without the network it would be the VPN's, and nobody is asked there.
            if (!bound) throw none
        }
    }
}

/**
 * The networks that may be the home's: Wi-Fi and a cable. Mobile data is not one, nor is a tunnel
 * through any of them. Null where Android does not say, as some devices with Android 11 refuse to
 * now and then.
 */
@Suppress("DEPRECATION")
fun ConnectivityManager.homeNetworks(): List<Network>? = try {
    allNetworks.filter { network ->
        val has = getNetworkCapabilities(network) ?: return@filter false
        (has.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) || has.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)) &&
            has.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)
    }
} catch (_: SecurityException) {
    null
}

/**
 * True where a VPN on this device takes what the app sends to the home network, by the VPN's own
 * routes. One that leaves the home network out does not, nor one that leaves this app out. False
 * where Android does not say.
 */
fun ConnectivityManager.vpnTakesTheHome(): Boolean = try {
    // The network that this app's connections go by, which for an app that a VPN is for is the VPN.
    val vpn = activeNetwork?.takeIf { getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true }
    val routes = vpn?.let(::getLinkProperties)?.routes.orEmpty()
    // This device's own address there is as good as the helper's: a home network is on one side or the other as a whole.
    val home = homeNetworks().orEmpty().flatMap { getLinkProperties(it)?.linkAddresses.orEmpty() }.map { it.address }.filterIsInstance<Inet4Address>()
    home.any { address ->
        WayOut.takes(
            routes.filter { it.matches(address) }.map { route ->
                WayOut.Route(route.destination.prefixLength, leftOut = Build.VERSION.SDK_INT >= 33 && route.type != RouteInfo.RTN_UNICAST)
            },
        )
    }
} catch (_: SecurityException) {
    false
}
