// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import android.annotation.SuppressLint
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler

/**
 * Follows what a helper advertises, on Android 14 and later: Android then tells of its address, and
 * by itself of another one when it has another. An older Android gives the address once, when it is
 * asked for.
 *
 * It is a class of its own so that an older Android, where [Finder] makes none, never comes to what
 * it does not have. Everything here runs on the main thread, and what it tells is told there.
 */
@SuppressLint("NewApi")
class Follower(
    private val nsd: NsdManager,
    private val main: Handler,
    private val known: (NsdServiceInfo) -> Unit,
    private val gone: (name: String) -> Unit,
    /** Android would not follow this one. Its address is asked for in the older way. */
    private val refused: (NsdServiceInfo) -> Unit,
) {
    private val following = HashMap<String, NsdManager.ServiceInfoCallback>()

    /** Follows a helper that was found, in place of one of the same name that was found before. */
    fun follow(found: NsdServiceInfo) {
        val name = found.serviceName ?: return
        leave(name)
        val callback = object : NsdManager.ServiceInfoCallback {
            override fun onServiceUpdated(service: NsdServiceInfo) {
                if (following[name] === this) known(service)
            }

            override fun onServiceLost() {
                if (following[name] === this) gone(name)
            }

            override fun onServiceInfoCallbackRegistrationFailed(errorCode: Int) {
                if (following.remove(name, this)) refused(found)
            }

            override fun onServiceInfoCallbackUnregistered() = Unit
        }
        following[name] = callback
        try {
            nsd.registerServiceInfoCallback(found, { main.post(it) }, callback)
        } catch (_: Exception) {
            following.remove(name)
            refused(found)
        }
    }

    /** The helper of this name is gone, and is followed again when it is found again. */
    fun leave(name: String) {
        val callback = following.remove(name) ?: return
        try {
            nsd.unregisterServiceInfoCallback(callback)
        } catch (_: Exception) {
            // Android had not taken it, or had let it go already.
        }
    }

    fun end() {
        for (name in following.keys.toList()) leave(name)
    }
}
