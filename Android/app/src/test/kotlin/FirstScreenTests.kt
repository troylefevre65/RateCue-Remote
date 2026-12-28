// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import org.ratecue.remote.core.Says
import java.io.File
import java.net.URI
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** What the first screen says of the Mac's half: [Unpaired] has it on show. */
class FirstScreenTests {
    private val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File("src/main/res/values/strings.xml")).getElementsByTagName("string")

    private fun string(name: String): String =
        (0 until strings.length).map(strings::item).single { it.attributes.getNamedItem("name").nodeValue == name }.textContent

    /** The names of the two apps are in bold at the beginning of the sentences about them, which the apps for Apple's devices share. */
    @Test
    fun eachSentenceBeginsWithTheNameThatIsInBold() {
        assertTrue(Says.FIRST_HELPER.startsWith(string("helper_app") + " "))
        assertTrue(Says.FIRST_RATE_CUE.startsWith(string("ratecue_app") + " "))
        assertTrue(!Says.FIRST_RATE_CUE.startsWith(string("app_name")))
    }

    /** What is typed at the Mac and what is sent there are one page, and the link is to the part of it that has the two apps. */
    @Test
    fun theAddressThatIsTypedAndTheOneThatIsSentAreTheSamePage() {
        val sent = URI(Says.PROJECT_LINK)
        assertEquals("https", sent.scheme)
        assertEquals(Says.PROJECT_PAGE, sent.host + sent.path)
        val part = File("../../README.md").readLines().filter { it.startsWith("## ") }.map { it.drop(3).lowercase().replace(' ', '-') }
        assertTrue(sent.fragment in part, "The project's page has no part named ${sent.fragment}.")
    }
}
