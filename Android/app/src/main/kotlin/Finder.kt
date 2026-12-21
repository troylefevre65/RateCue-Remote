// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Build
import android.os.Handler
import android.os.Looper
import org.ratecue.remote.core.Sighting
import org.ratecue.remote.core.Wire
import java.net.Inet4Address
import java.net.InetAddress

/**
 * Finds helpers on the home network by the service they advertise with Bonjour, so that no
 * address is typed. What it finds is only where to try: whether a helper is the paired one is
 * decided by its certificate, when the connection is made.
 *
 * Everything here runs on the main thread, and `changed` is called there.
 */
class Finder(context: Context, private val changed: () -> Unit) {
    private val nsd = context.getSystemService(Context.NSD_SERVICE) as? NsdManager
    private val main = Handler(Looper.getMainLooper())
    private var discovery: NsdManager.DiscoveryListener? = null
    private val waiting = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    /** The helpers seen now, by the name each advertises. */
    val seen = LinkedHashMap<String, Sighting>()

    fun start() {
        val nsd = nsd ?: return
        if (discovery != null) return
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) = Unit

            override fun onDiscoveryStopped(serviceType: String) = Unit

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                main.post { if (discovery === this) discovery = null }
            }

            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit

            override fun onServiceFound(service: NsdServiceInfo) {
                main.post {
                    if (discovery !== this) return@post
                    waiting.addLast(service)
                    resolveNext()
                }
            }

            override fun onServiceLost(service: NsdServiceInfo) {
                main.post {
                    if (discovery === this && seen.remove(service.serviceName) != null) changed()
                }
            }
        }
        discovery = listener
        try {
            nsd.discoverServices(Wire.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
        } catch (_: Exception) {
            discovery = null
        }
    }

    fun stop() {
        val listener = discovery ?: return
        discovery = null
        waiting.clear()
        resolving = false
        try {
            nsd?.stopServiceDiscovery(listener)
        } catch (_: Exception) {
            // It had not started, or had stopped already.
        }
        if (seen.isNotEmpty()) {
            seen.clear()
            changed()
        }
    }

    /** Android resolves one service at a time, so they are taken in turn. */
    @Suppress("DEPRECATION")
    private fun resolveNext() {
        val nsd = nsd ?: return
        if (resolving) return
        val service = waiting.removeFirstOrNull() ?: return
        val during = discovery
        resolving = true
        val listener = object : NsdManager.ResolveListener {
            override fun onResolveFailed(service: NsdServiceInfo, errorCode: Int) {
                main.post {
                    resolving = false
                    resolveNext()
                }
            }

            override fun onServiceResolved(service: NsdServiceInfo) {
                main.post {
                    resolving = false
                    if (discovery === during) keep(service)
                    resolveNext()
                }
            }
        }
        try {
            nsd.resolveService(service, listener)
        } catch (_: Exception) {
            resolving = false
        }
    }

    @Suppress("DEPRECATION")
    private fun keep(service: NsdServiceInfo) {
        val addresses: List<InetAddress> =
            if (Build.VERSION.SDK_INT >= 34) service.hostAddresses else listOfNotNull(service.host)
        // An IPv4 address is taken when there is one. A link-local IPv6 address needs the name of
        // the network interface with it, which the connection has no way to pass on.
        val address = addresses.firstOrNull { it is Inet4Address } ?: addresses.firstOrNull { !it.isLinkLocalAddress } ?: return
        val host = address.hostAddress ?: return
        // Some old versions of Android do not pass the advertisement's text on. The id is then not known.
        val id = try {
            service.attributes["id"]?.let { String(it, Charsets.UTF_8) }?.takeIf { it.isNotEmpty() }
        } catch (_: Exception) {
            null
        }
        val sighting = Sighting(service.serviceName ?: return, host, service.port, id)
        if (seen.put(sighting.name, sighting) != sighting) changed()
    }
}
