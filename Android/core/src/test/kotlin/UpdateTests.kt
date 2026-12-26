// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.Json
import java.util.TimeZone
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The check for updates: what the helper's answer is read as, how this app's version is held
 * against the newest released app, and what Settings says. The answers here are written out. The
 * helper's own examples are read from the files in `FixtureTests`.
 */
class UpdateTests {
    private fun reply(text: String) = assertIs<Incoming.Reply>(Messages.read(text))

    private val utc: TimeZone = TimeZone.getTimeZone("UTC")

    private val newerHelperAndAnApp = """{"id":43,"ok":true,"updates":{
        "app":{"newest":{"build":12,"commit":"1234abc","published":"2026-12-21T15:42:05.120Z","version":"0.2.0"}},
        "helper":{"build":210,"commit":"34e1f07","newer":true,
                  "newest":{"build":220,"commit":"bbbbbbb","published":"2026-12-20T16:42:05.120Z","version":"0.3.4"},"version":"0.3.3"},
        "lookedAt":"2026-12-21T16:42:05.120Z"}}"""

    private val nothingNewer = """{"id":43,"ok":true,"updates":{
        "app":{},
        "helper":{"build":220,"commit":"bbbbbbb","newer":false,
                  "newest":{"build":220,"commit":"bbbbbbb","published":"2026-12-20T16:42:05.120Z","version":"0.3.4"},"version":"0.3.4"},
        "lookedAt":"2026-12-21T16:42:05.120Z"}}"""

    @Test
    fun aBuildIsCountedFromOneAndADayIsFollowedByItsTimeOrByNothing() {
        fun release(text: String) = Releases.Release.read(Json.parseToJsonElement(text) as kotlinx.serialization.json.JsonObject)
        assertEquals(Releases.Release("0.3.4"), release("""{"version":" 0.3.4 ","build":0}"""))
        assertEquals(1, release("""{"version":"0.3.4","build":1}""")?.build)
        for (text in listOf("2026-12-25 17:00", "2026-12-250", "2026-12-00", "2026-12-32", "2026-00-25", "202\u03016-12-25")) {
            assertNull(Releases.day(text), text)
        }
    }

    /** How long to wait is said of a search alone. */
    @Test
    fun theWaitOfAnotherRefusalIsNotSaid() {
        assertEquals("Not now.", Says.refused(RemoteError(Errors.UPDATES_UNAVAILABLE, "Not now.", retryAfter = 1_200)))
    }

    @Test
    fun theRequestIsOneWordAndSaysWhenTheHelperIsToLookNow() {
        assertEquals(Json.parseToJsonElement("""{"type":"updates","id":43}"""), Json.parseToJsonElement(Request.Updates().text(43)))
        assertEquals(Json.parseToJsonElement("""{"type":"updates","id":44,"fresh":true}"""), Json.parseToJsonElement(Request.Updates(fresh = true).text(44)))
    }

    @Test
    fun theHelpersAnswerIsReadAsItSaysIt() {
        val newer = assertNotNull(reply(newerHelperAndAnApp).releases)
        assertEquals(Releases.Release("0.3.3", 210, "34e1f07"), newer.helper)
        assertEquals(Releases.Release("0.3.4", 220, "bbbbbbb", "2026-12-20T16:42:05.120Z"), newer.newestHelper)
        assertTrue(newer.helperNewer)
        assertEquals(Releases.Release("0.2.0", 12, "1234abc", "2026-12-21T15:42:05.120Z"), newer.newestApp)
        assertEquals("2026-12-21T16:42:05.120Z", newer.lookedAt)

        val none = assertNotNull(reply(nothingNewer).releases)
        assertFalse(none.helperNewer)
        assertNull(none.newestApp, "While no app is released the answer names none.")

        // A reply to another request has nothing of releases, and an answer that says little is read as far as it goes.
        assertNull(reply("""{"id":43,"ok":true}""").releases)
        val bare = assertNotNull(reply("""{"id":43,"ok":true,"updates":{"helper":{"version":"0.3.3","newer":"yes","newest":{"build":220}},"app":{"newest":{"version":""}}}}""").releases)
        assertEquals(Releases.Release("0.3.3"), bare.helper)
        assertFalse(bare.helperNewer, "A word is not a flag.")
        assertNull(bare.newestHelper, "A release with no version is none.")
        assertNull(bare.newestApp)
        assertNull(bare.lookedAt)
    }

    @Test
    fun versionsAreComparedAsNumbersAndNotAsLetters() {
        assertTrue(assertNotNull(Releases.order("0.10.0", "0.9.0")) > 0)
        assertTrue(assertNotNull(Releases.order("0.3.10", "0.3.9")) > 0)
        assertTrue(assertNotNull(Releases.order("0.1.0", "0.2.0")) < 0)
        assertEquals(0, Releases.order("0.2", "0.2.0"))
        assertTrue(assertNotNull(Releases.order("1", "0.9.9")) > 0)
        // What is not numbers with dots between is not compared.
        assertNull(Releases.order("0.2.0-beta", "0.2.0"))
        assertNull(Releases.order("0.2.0", "0.2.0 stand-in"))
        assertNull(Releases.order("", "0.2.0"))
    }

    @Test
    fun thisAppIsHeldAgainstTheNewestReleasedOne() {
        val releases = assertNotNull(reply(newerHelperAndAnApp).releases)
        assertEquals(Releases.Standing.Newer, releases.app("0.1.0", "a18c304"))
        assertEquals(Releases.Standing.Same, releases.app("0.2.0", "1234abc"))
        // The same version from another commit: neither is called the newer.
        assertEquals(Releases.Standing.OtherCommit, releases.app("0.2.0", "a18c304"))
        // A build that does not know its commit has only its version to go by.
        assertEquals(Releases.Standing.Same, releases.app("0.2.0", ""))
        assertEquals(Releases.Standing.Earlier, releases.app("0.3.0", "a18c304"))
        assertEquals(Releases.Standing.NotCompared, releases.app("0.2.0-dev", "a18c304"))
        assertEquals(Releases.Standing.NoneReleased, assertNotNull(reply(nothingNewer).releases).app("0.1.0", "a18c304"))
    }

    /** The page is offered for a newer app alone. The tag is the one `make-release.sh` makes: 0.2.3 was released under this very one. */
    @Test
    fun aNewerAppHasItsOwnPage() {
        val released = Releases(newestApp = Releases.Release("0.2.3", 7, "6e12ee0"))
        assertEquals("https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-0.2.3-6e12ee0", released.newerAppPage("0.2.2", "d660743"))
        assertEquals("https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-0.2.3-6e12ee0", released.newerAppPage("0.2.2", ""))
        assertNull(released.newerAppPage("0.2.3", "6e12ee0"), "This one is the newest.")
        assertNull(released.newerAppPage("0.2.3", "a18c304"), "The same version from another commit is not a newer one.")
        assertNull(released.newerAppPage("0.2.4", "a18c304"))
        assertNull(Releases().newerAppPage("0.2.2", "d660743"), "No app is released.")
    }

    /** What is not written as a version and a commit goes into no address. */
    @Test
    fun nothingElseTheHelperSaysLeadsTheBrowserAnywhere() {
        val list = "https://github.com/troylefevre65/RateCue-Remote/releases?q=apk"
        val commits = listOf(null, "", "6e12ee", "6E12EE0", "6e12ee0/../..", "6e12ee0?x=1", "6e12ee0#a", "../../../x", "6e12ee0\n", "a".repeat(41), "\u06f6e12ee0")
        for (commit in commits) assertEquals(list, Releases.page(Releases.Release("0.2.3", 7, commit)), "$commit")
        for (version in listOf("0.2.3-beta", "0.2.3/x", "..", "0..3", "0.2.3@x", " 0.2.3", "0.2.3 ", "0.2.3.4.5", "\u0660.2.3", "")) {
            assertEquals(list, Releases.page(Releases.Release(version, 7, "6e12ee0")), version)
        }
        assertEquals("https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-1-" + "a".repeat(40), Releases.page(Releases.Release("1", 7, "a".repeat(40))))
    }

    @Test
    fun settingsSaysWhatIsReleasedInPlainWords() {
        val newer = assertNotNull(reply(newerHelperAndAnApp).releases)
        assertEquals(
            "A newer helper is released: 0.3.4 (build 220), built from bbbbbbb, of Dec 20, 2026. The one on the Mac is 0.3.3 (build 210), built from 34e1f07.",
            Says.helperRelease(newer, utc),
        )
        assertEquals("A newer app is released: 0.2.0 (build 12), built from 1234abc, of Dec 21, 2026. This one is 0.1.0.", Says.appRelease(newer, "0.1.0", "a18c304", utc))
        assertEquals("This app is the newest released: 0.2.0 (build 12), built from 1234abc, of Dec 21, 2026.", Says.appRelease(newer, "0.2.0", "1234abc", utc))
        assertEquals(
            "The newest released app is 0.2.0 (build 12), built from 1234abc, of Dec 21, 2026. This one has the same version and was built from a18c304.",
            Says.appRelease(newer, "0.2.0", "a18c304", utc),
        )
        assertEquals(
            "The newest released app is 0.2.0 (build 12), built from 1234abc, of Dec 21, 2026. This one is 0.3.0, which is later.",
            Says.appRelease(newer, "0.3.0", "a18c304", utc),
        )

        val none = assertNotNull(reply(nothingNewer).releases)
        assertEquals("The helper on the Mac is 0.3.4 (build 220), built from bbbbbbb. No newer one is released.", Says.helperRelease(none))
        assertEquals("No app is released.", Says.appRelease(none, "0.1.0", "a18c304"))
        assertEquals("No helper is released. The one on the Mac is 0.3.3.", Says.helperRelease(Releases(helper = Releases.Release("0.3.3"))))
    }

    @Test
    fun theDayOfATimeIsTheOneWhereTheReaderIs() {
        assertEquals("Dec 25, 2026", Releases.day("2026-12-25T17:00:05.000Z", utc))
        // What came out in New York on one evening came out in Tokyo on the next morning.
        assertEquals("Dec 25, 2026", Releases.day("2026-12-26T01:46:08.000Z", TimeZone.getTimeZone("America/New_York")))
        assertEquals("Dec 26, 2026", Releases.day("2026-12-26T01:46:08.000Z", TimeZone.getTimeZone("Asia/Tokyo")))
        assertEquals("Dec 31, 2026", Releases.day("2027-01-01T04:59:59Z", TimeZone.getTimeZone("America/New_York")))
        // A day written alone is said as it is, wherever that is.
        for (zone in listOf("Pacific/Honolulu", "UTC", "Pacific/Auckland")) assertEquals("Jan 1, 2027", Releases.day("2027-01-01", TimeZone.getTimeZone(zone)), zone)
        assertNull(Releases.day("2026-13-25T17:00:05.000Z"))
        assertNull(Releases.day("yesterday"))
        assertNull(Releases.day(null))
    }

    @Test
    fun whyThereIsNothingToSayIsInTheHelpersWordsAndAnOlderHelperSaysNothing() {
        val off = assertNotNull(reply("""{"error":"updatesOff","id":43,"message":"The check for updates is turned off at the Mac.","ok":false}""").error)
        assertEquals(Errors.UPDATES_OFF, off.code)
        assertEquals("The check for updates is turned off at the Mac.", Says.noReleases(off))

        val limited = assertNotNull(
            reply(
                """{"error":"updatesUnavailable","id":43,"message":"The releases were asked for too often from this network. They can be looked for again within the hour.","ok":false,"retryAfter":1200}""",
            ).error,
        )
        assertEquals(Errors.UPDATES_UNAVAILABLE, limited.code)
        assertEquals("The releases were asked for too often from this network. They can be looked for again within the hour.", Says.noReleases(limited))

        // A helper built before the check does not know the request. Settings then has no lines of releases at all.
        val older = assertNotNull(reply("""{"error":"badRequest","id":43,"message":"The helper does not know the request \"updates\".","ok":false}""").error)
        assertNull(Says.noReleases(older))
    }
}
