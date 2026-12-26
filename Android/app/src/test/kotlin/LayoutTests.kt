// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote

import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** What the layouts have to keep to for Android to do its part. */
class LayoutTests {
    private val scrolling: List<Pair<String, Element>> = checkNotNull(File("src/main/res").listFiles { folder -> folder.name.startsWith("layout") })
        .flatMap { folder -> checkNotNull(folder.listFiles()).map { "${folder.name}/${it.name}" to it } }
        .flatMap { (name, file) ->
            val found = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).getElementsByTagName("ScrollView")
            (0 until found.length).map { name to found.item(it) as Element }
        }

    /**
     * A ScrollView takes its own padding, above and below, for room it has. Padded for the
     * keyboard, as Android 15 and later do it, it said that it had nothing to scroll: a drag that
     * began on a button was the button's, and a field behind the keyboard was not brought in
     * sight when it got the focus. So the padding is a parent's, and the ScrollView is as high as what is left.
     */
    @Test
    fun whatScrollsIsNotPaddedForTheSystemsBarsNorForTheKeyboard() {
        val padded = listOf("fitsSystemWindows", "padding", "paddingTop", "paddingBottom", "paddingVertical")
        val wrong = scrolling.filter { (_, view) -> padded.any { view.hasAttribute("android:$it") } }.map { it.first }
        assertEquals(emptyList(), wrong)
        assertTrue(scrolling.size >= 9, "Only ${scrolling.size} were found, so they are looked for in the wrong place.")
    }
}
