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
    /** Every view of every layout, with the layout's name. */
    private val views: List<Pair<String, Element>> = checkNotNull(File("src/main/res").listFiles { folder -> folder.name.startsWith("layout") })
        .flatMap { folder -> checkNotNull(folder.listFiles()).map { "${folder.name}/${it.name}" to it } }
        .flatMap { (name, file) ->
            val found = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(file).getElementsByTagName("*")
            (0 until found.length).map { name to found.item(it) as Element }
        }
    private val scrolling = views.filter { (_, view) -> view.tagName == "ScrollView" }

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

    /**
     * Words whose height is written as `0dp` have, by Android's reckoning, a height that never
     * changes. When longer ones are put in their place they are not measured again, and all but
     * the lines the shorter ones had are cut off. Lint asks for that height where words have a
     * share of the room. On Dec 26, 2026 it left "Nothing is" and "macOS" of two reasons for no track.
     */
    @Test
    fun noWordsHaveAHeightThatDoesNotFollowThem() {
        val written = listOf("TextView", "Button", "OneLine", "MarkedTitle")
        val words = views.filter { (_, view) -> written.any(view.tagName::endsWith) }
        val wrong = words.filter { (_, view) -> view.getAttribute("android:layout_height") == "0dp" }.map { (name, view) -> "$name ${view.getAttribute("android:id")}" }
        assertEquals(emptyList(), wrong)
        assertTrue(words.size >= 60, "Only ${words.size} were found, so they are looked for in the wrong place.")
    }

    /**
     * A sentence is shown whole. The helper's longest have over two hundred letters, and say last
     * what is to be done at the Mac. Up to App 0.4.0 the bar at the foot of the library had four
     * lines for them, and a phone cut that off. So what has a limit of lines is on one of these
     * lists: a name, a field to type in, or a word or two.
     */
    @Test
    fun onlyNamesFieldsAndShortWordsHaveALimitOfLines() {
        val names = listOf("album_artist", "album_title", "bar_title", "byline", "part_by", "part_title", "row_title", "row_under", "title", "up_next_top", "up_next_under")
        val fields = listOf("address", "code", "name", "port", "search")
        // The words under the star and under Add to playlist have the room of the transport, whose place they take.
        val short = listOf("add_words", "lyrics", "row_beside", "row_number", "star_words", "up_next_digits")
        val limits = listOf("maxLines", "singleLine", "lines", "maxHeight")
        val limited = views.filter { (_, view) -> limits.any { view.hasAttribute("android:$it") } }.map { (_, view) -> view.getAttribute("android:id").removePrefix("@+id/") }
        assertEquals((names + fields + short).sorted(), limited.distinct().sorted())
    }

    /**
     * A device that is set to swipes shows no Back of its own, so what opens over another screen
     * has a way out on it. Settings and pairing had none until Dec 26, 2026. They move as a whole
     * under the finger, and the way out may not go with them.
     */
    @Test
    fun whatOpensOverAnotherScreenHasAWayOutOnIt() {
        fun withOne(id: String) = views.filter { (_, view) -> view.getAttribute("android:id") == "@+id/$id" }
        // The transport has a "back" too, and that one is for the track before.
        val back = withOne("back").map { it.first } - "layout/transport.xml"
        assertEquals(listOf("layout-land/album.xml", "layout-land/browse.xml", "layout/album.xml", "layout/browse.xml"), back.sorted())
        val leave = withOne("leave")
        assertEquals(listOf("layout/lyrics_leave.xml", "layout/pair.xml", "layout/settings.xml"), leave.map { it.first }.sorted())
        // The page with a track's words has its way out from a file of its own.
        val given = views.filter { (_, view) -> view.getAttribute("layout") == "@layout/lyrics_leave" }
        assertEquals(listOf("layout-land/lyrics.xml", "layout/lyrics.xml"), given.map { it.first }.sorted())
        val moving = (leave + given).filter { (_, view) -> generateSequence(view.parentNode) { it.parentNode }.any { it.nodeName == "ScrollView" } }
        assertEquals(emptyList(), moving.map { it.first })
    }
}
