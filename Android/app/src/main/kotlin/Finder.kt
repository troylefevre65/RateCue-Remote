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

    /** From Android 14 on each helper is followed, and its new address comes by itself. Null on an older one. */
    private val follower = if (Build.VERSION.SDK_INT >= 34) nsd?.let { Follower(it, main, known = ::keep, gone = ::lost, refused = ::ask) } else null

    /** True from [start] to [stop]. */
    private var running = false

    /** The names seen by the look before this one, which this one has not found again yet. */
    private val before = HashSet<String>()
    private val settle = Runnable {
        // What the new look has not found again is gone.
        val gone = seen.keys.removeAll(before)
        before.clear()
        if (gone) changed()
    }

    /** The helpers seen now, by the name each advertises. */
    val seen = LinkedHashMap<String, Sighting>()

    fun start() {
        if (running) return
        running = true
        look()
    }

    /**
     * Looks from the beginning. Before Android 14 a helper is told of once, and its address is asked
     * for then, so one whose address has changed is seen at the old one until it is asked for again.
     * What was seen stays while the new look finds it again, so that nobody's list of helpers
     * empties.
     */
    fun again() {
        if (!running) return
        end()
        before.addAll(seen.keys)
        look()
        main.removeCallbacks(settle)
        main.postDelayed(settle, SETTLES)
    }

    private fun look() {
        val nsd = nsd ?: return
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
                    before.remove(service.serviceName)
                    if (follower != null) follower.follow(service) else ask(service)
                }
            }

            override fun onServiceLost(service: NsdServiceInfo) {
                main.post {
                    if (discovery !== this) return@post
                    val name = service.serviceName ?: return@post
                    before.remove(name)
                    follower?.leave(name)
                    lost(name)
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
        if (!running) return
        running = false
        main.removeCallbacks(settle)
        before.clear()
        end()
        if (seen.isNotEmpty()) {
            seen.clear()
            changed()
        }
    }

    /** Ends the present look, if there is one. */
    private fun end() {
        val listener = discovery ?: return
        discovery = null
        waiting.clear()
        resolving = false
        follower?.end()
        try {
            nsd?.stopServiceDiscovery(listener)
        } catch (_: Exception) {
            // It had not started, or had stopped already.
        }
    }

    /** Asks for the address of a helper that was found, once. */
    private fun ask(found: NsdServiceInfo) {
        waiting.addLast(found)
        resolveNext()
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
                    if (discovery !== during) return@post
                    resolving = false
                    if (errorCode == NsdManager.FAILURE_ALREADY_ACTIVE) {
                        // One that the look before asked about has no answer yet. This one waits for it.
                        waiting.addFirst(service)
                        main.postDelayed({ if (discovery === during) resolveNext() }, BUSY)
                    } else {
                        resolveNext()
                    }
                }
            }

            override fun onServiceResolved(service: NsdServiceInfo) {
                main.post {
                    // An answer to a look that has ended says nothing of the one after it.
                    if (discovery !== during) return@post
                    resolving = false
                    keep(service)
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

    private fun lost(name: String) {
        if (seen.remove(name) != null) changed()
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

    private companion object {
        /** How long a new look has to find again what the one before had seen, in milliseconds. */
        const val SETTLES = 10_000L

        /** How long until an address is asked for again when Android was busy with another, in milliseconds. */
        const val BUSY = 1_000L
    }
}
