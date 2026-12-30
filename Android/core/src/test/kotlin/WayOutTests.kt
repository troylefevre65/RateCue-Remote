// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class WayOutTests {
    private val timer = FakeTimer()
    private val wayOut = WayOut(timer)

    /** The times between the session's tries, as long as nobody is reached. */
    private val waits = Session.RETRY_AFTER.toList() + List(4) { Session.RETRY_AFTER.last() }

    @Test
    fun aHelperThatIsNotThereIsNoFaultOfThisDevices() {
        for (wait in waits) {
            assertNull(wayOut.words(stayed = false, onNetwork = true))
            timer.pass(wait)
        }
    }

    @Test
    fun aDeviceWithoutWifiIsToldSoAtOnce() {
        assertEquals(WayOut.NOT_ON_WIFI, wayOut.words(stayed = true, onNetwork = false))
        // With mobile data the try goes out, and nobody answers there.
        assertEquals(WayOut.NOT_ON_WIFI, wayOut.words(stayed = false, onNetwork = false))
    }

    @Test
    fun aWifiThatLetsNothingOutIsSaidOnceItLasts() {
        val said = waits.map { wait -> wayOut.words(stayed = true, onNetwork = true).also { timer.pass(wait) } }
        // The tries are at 0, 0.5, 1.5, 3.5 and 7.5 seconds, and then every five.
        assertEquals(listOf(null, null, null, null) + List(waits.size - 4) { WayOut.NOTHING_GETS_OUT }, said)
    }

    @Test
    fun aTryThatGotOutBeginsTheCountAnew() {
        wayOut.words(stayed = true, onNetwork = true)
        timer.pass(4_000)
        wayOut.words(stayed = false, onNetwork = true)
        timer.pass(4_000)
        assertNull(wayOut.words(stayed = true, onNetwork = true))
        timer.pass(4_000)
        // So does a Wi-Fi that was gone in between.
        wayOut.words(stayed = true, onNetwork = false)
        timer.pass(4_000)
        assertNull(wayOut.words(stayed = true, onNetwork = true))
        timer.pass(WayOut.LASTS)
        assertEquals(WayOut.NOTHING_GETS_OUT, wayOut.words(stayed = true, onNetwork = true))
    }

    @Test
    fun anotherNetworkBeginsItAnewToo() {
        wayOut.words(stayed = true, onNetwork = true)
        timer.pass(3_600_000)
        // Connected all the while, and the Wi-Fi has just come back.
        wayOut.anew()
        assertNull(wayOut.words(stayed = true, onNetwork = true))
        timer.pass(WayOut.LASTS)
        assertEquals(WayOut.NOTHING_GETS_OUT, wayOut.words(stayed = true, onNetwork = true))
    }

    @Test
    fun aVpnThatTakesTheHomeNetworkIsNamedAtOnce() {
        // What is sent goes into the VPN, and nobody answers there.
        assertEquals(WayOut.A_VPN_IS_ON, wayOut.words(stayed = false, onNetwork = true, vpn = true))
        // One that lets nothing out is not mended by turning Wi-Fi off and on, however long it lasts.
        for (wait in waits) {
            assertEquals(WayOut.A_VPN_IS_ON, wayOut.words(stayed = true, onNetwork = true, vpn = true))
            timer.pass(wait)
        }
        // Without Wi-Fi the VPN is not what is in the way.
        assertEquals(WayOut.NOT_ON_WIFI, wayOut.words(stayed = true, onNetwork = false, vpn = true))
        // Turned off, it leaves nothing behind.
        assertNull(wayOut.words(stayed = true, onNetwork = true))
    }

    @Test
    fun aVpnTakesWhatItsNarrowestRouteHas() {
        assertEquals(false, WayOut.takes(emptyList()), "one with no route for the home network leaves it alone")
        assertEquals(true, WayOut.takes(listOf(WayOut.Route(0))), "one that takes everything takes it too")
        assertEquals(false, WayOut.takes(listOf(WayOut.Route(0), WayOut.Route(16, leftOut = true))), "it can have the home network left out")
        assertEquals(true, WayOut.takes(listOf(WayOut.Route(24), WayOut.Route(16, leftOut = true), WayOut.Route(0))), "and a part of that not")
    }

    @Test
    fun theWordsStandBeforeTheOnesForTheSearch() {
        assertEquals(
            "The helper cannot be reached: this device's Wi-Fi lets nothing out. Turn Wi-Fi off and on again. Looking for it…",
            Says.link(Link.Looking(3, WayOut.NOTHING_GETS_OUT), "Study"),
        )
    }
}
