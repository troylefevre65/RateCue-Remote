// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonObject
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

/**
 * What RateCue tells a remote while it runs against made-up devices and a made-up Music, held
 * against what is so there. RateCue's own test makes the cases and the helper's code the events.
 * `Protocol/replay` has them, one on a line, and a page that says how they are made.
 *
 * What stands on the screen has to be true in every one of them.
 */
class ReplayTests {
    /** `heard` is the stream's rate and bits, which one that is not lossless has none of. `has` is what the device is at. */
    private class Case(val name: String, val state: RemoteState, val heard: Pair<Int, Int?>, val has: Pair<Int, Int>) {
        val format = state.format
        val device = state.device

        /** The stream as RateCue writes it. */
        val inWords = heard.let { (rate, bits) -> if (bits == null) "${FormatWords.rate(rate)} / lossy" else FormatWords.format(rate, bits) }
        val deviceHasIt = has.first == heard.first && (heard.second == null || has.second == heard.second)
    }

    private val cases = File(System.getProperty("ratecue.fixtures")).resolveSibling("replay/ratecue-states.jsonl").readLines().filter { it.isNotBlank() }.map { line ->
        val fields = Json.parseToJsonElement(line).jsonObject
        val so = fields.getValue("isSo").jsonObject
        Case(
            name = assertNotNull(fields.text("name")),
            state = assertNotNull(RemoteState.read(fields.getValue("event").jsonObject)),
            heard = assertNotNull(so.whole("rateHz")) to so.whole("bitDepth"),
            has = assertNotNull(so.whole("deviceRateHz")) to assertNotNull(so.whole("deviceBitDepth")),
        )
    }

    /** Fails with the cases in which it does not hold. */
    private fun holds(of: List<Case> = cases, what: (Case) -> Boolean) {
        assertTrue(of.isNotEmpty())
        assertEquals(emptyList(), of.filterNot(what).map { "${it.name}: ${it.format.text}, ${it.device}, and heard is ${it.inWords} with the device at ${it.has}" })
    }

    @Test
    fun aFormatInGreenIsTheOneThatIsHeard() {
        holds(cases.filter { it.format.confirmed }) { it.format.text == it.inWords && it.format.rateHz == it.heard.first && it.format.bitDepth == it.heard.second }
        // One that RateCue is not sure of says so itself, and is never in green.
        holds(cases.filterNot { it.format.confirmed }) { it.format.text?.startsWith("≈") == true }
    }

    @Test
    fun theDeviceHasTheFormatThatIsGivenForIt() {
        val given = cases.filter { it.device != null }
        // A device may give its rate and not its bits. Nothing is said of them then.
        fun words(case: Case) = FormatWords.format(case.has.first, case.has.second.takeIf { case.device?.bitDepth != null })
        holds(given) { it.device?.let(FormatWords::device) == words(it) }
        // It stands behind the tap on a line of its own, or in RateCue's words on the two.
        holds(given) { case -> DeviceWatch.behindTheTap(case.state, noticed = false)?.let { words(case) in (it.match ?: "") || it.format == words(case) } == true }
        holds(cases.filter { it.device == null }) { DeviceWatch.behindTheTap(it.state, noticed = false) == null }
    }

    @Test
    fun whatIsSaidOfTheTwoIsSo() {
        fun saying(match: DeviceMatch) = cases.filter { it.device?.match == match }
        holds(saying(DeviceMatch.Differs)) { !it.deviceHasIt }
        holds(saying(DeviceMatch.Matches)) { it.has.first == it.heard.first }
        // These words are for a device that is known to have the bits as well, where the stream has any. The others say what is with those.
        holds(saying(DeviceMatch.Matches).filter { it.device?.matchText == "Device matches the track format" }) {
            it.deviceHasIt && (it.heard.second == null || it.device?.bitDepth != null)
        }
        // Where the words name the track's format, it is the one that is heard.
        val named = Regex("track (?:is|to) (.+)$")
        holds(cases.filter { named.containsMatchIn(it.device?.matchText.orEmpty()) }) { named.find(it.device?.matchText.orEmpty())?.groupValues?.get(1) == it.inWords }
    }

    @Test
    fun theFormatIsMarkedWhereTheDeviceDiffersAndNowhereElse() {
        fun seen(case: Case): DeviceWatch.Shown? {
            val timer = FakeTimer()
            val watch = DeviceWatch(timer, { DeviceWays() }) {}
            watch.seen(onShow = true, open = false)
            watch.state(case.state)
            timer.pass(DeviceWatch.WAITS)
            return watch.shown
        }
        val (switched, left) = cases.partition { it.device?.switching == true && it.device.match != null && it.device.match != DeviceMatch.Matches }
        holds(switched) { seen(it)?.mark == it.device?.match }
        // Only the one that RateCue does not mean to differ has a notice, in RateCue's words.
        holds(switched) { seen(it)?.notice == it.device?.matchText.takeIf { _ -> it.device?.match == DeviceMatch.Differs } }
        holds(left) { seen(it) == null }
    }
}
