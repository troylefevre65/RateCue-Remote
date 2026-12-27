// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Apple Music and the library, each searched by itself, and the listener going from the one to the other. */
class FindingTests {
    private val timer = FakeTimer()

    /** What was sent to the helper and was not answered yet. */
    private val asked = ArrayList<SearchWatch.Asking>()
    private val catalog: Finding = Finding(timer) { send(it) }
    private val library: Finding = Finding(timer) { send(it) }

    /** The list in front, as the library screen has it, and the words in its field. */
    private var front = catalog
    private var sought = ""
    private var kind = SearchKind.Songs

    private fun send(asking: SearchWatch.Asking) {
        asked.add(asking)
        of(asking).sent(asking)
    }

    private fun of(asking: SearchWatch.Asking) = if (asking.query.scope == SearchScope.Library) library else catalog

    private fun query() = if (front === library) SearchWatch.Query(sought, SearchScope.Library, SearchKind.Songs) else SearchWatch.Query(sought, SearchScope.Catalog, kind)

    private fun submitted(text: String) {
        sought = text
        front.look(query(), submitted = true)
    }

    private fun typed(text: String) {
        sought = text
        front.look(query(), submitted = false)
    }

    /** What the library screen does as another list is chosen. The playlists are not searched. */
    private fun go(to: Finding, playlists: Boolean = false) {
        front.left()
        front = to
        front.back(sought)
        if (!playlists) front.look(query(), submitted = true)
    }

    private fun song(title: String): Entry = Entry.read(
        buildJsonObject {
            put("kind", "song")
            put("title", title)
            putJsonObject("item") { put("source", "catalog") }
        },
    )!!

    /** The helper answers the search last sent for that place, if it still counts. */
    private fun answer(finding: Finding, vararg titles: String): Boolean {
        val asking = asked.last { of(it) === finding }
        asked.remove(asking)
        if (!finding.counts(asking)) return false
        finding.found(asking, titles.map(::song))
        return true
    }

    private fun titles(finding: Finding = front) = finding.lines?.map { it.title }

    private fun sentFor(finding: Finding) = asked.filter { of(it) === finding }.map { it.query.text }

    @Test
    fun whatWasFoundInTheOneIsStillThereAfterALookAtTheOther() {
        submitted("made")
        answer(catalog, "From Apple Music")
        go(library)
        assertNull(titles(), "What Apple Music has is not shown as what the library has.")
        assertTrue(front.searching)
        answer(library, "From the Library")
        go(catalog)
        assertEquals(listOf("From Apple Music"), titles())
        go(catalog, playlists = true)
        go(library)
        assertEquals(listOf("From the Library"), titles())
        assertFalse(front.searching)
        assertEquals(emptyList(), asked, "Neither was searched again.")
    }

    @Test
    fun whatWasFoundForOtherWordsIsNotShownInTheOther() {
        submitted("made")
        answer(catalog, "From Apple Music")
        go(library)
        submitted("other")
        go(catalog)
        assertNull(titles())
        assertEquals(listOf("other"), sentFor(catalog))
        go(library)
        typed("")
        go(catalog)
        assertFalse(front.searching)
        assertFalse(answer(catalog, "Found for Other"), "Nothing is searched for any more.")
        assertNull(titles())
    }

    @Test
    fun theSameWordsWithSpaceAroundThemAreTheSameSearch() {
        submitted("made")
        answer(catalog, "From Apple Music")
        go(library)
        typed("  made ")
        go(catalog)
        assertEquals(listOf("From Apple Music"), titles())
        assertEquals(emptyList(), sentFor(catalog))
    }

    @Test
    fun aSearchOnItsWayIsAnsweredThoughTheOtherIsInFront() {
        submitted("made")
        go(library)
        assertTrue(answer(catalog, "From Apple Music"))
        assertNull(titles(), "The library has not answered.")
        assertTrue(front.searching)
        go(catalog)
        assertEquals(listOf("From Apple Music"), titles())
        assertFalse(front.searching)
        assertEquals(emptyList(), sentFor(catalog))
    }

    @Test
    fun wordsTypedJustBeforeAnotherListIsChosenAreSearchedForThereAlone() {
        typed("made")
        go(library)
        timer.pass(1_000)
        assertEquals(emptyList(), sentFor(catalog))
        assertEquals(listOf("made"), sentFor(library))
        go(catalog)
        assertEquals(listOf("made"), sentFor(catalog))
    }

    @Test
    fun aSearchToldToWaitIsNotSentWhileItsListIsNotInFront() {
        submitted("made")
        catalog.limited(asked.removeAt(asked.lastIndex), 12, "Too many searches.")
        assertEquals("Too many searches.", catalog.said)
        go(library)
        assertEquals(listOf("made"), sentFor(library), "The limit is Apple's, and not the library's.")
        timer.pass(5_000)
        go(catalog)
        assertEquals(emptyList(), sentFor(catalog))
        assertTrue(front.searching)
        go(catalog, playlists = true)
        timer.pass(20_000)
        assertEquals(emptyList(), sentFor(catalog), "Nobody looks at it.")
        go(catalog)
        assertEquals(listOf("made"), sentFor(catalog))
        // It is told so while the library is in front.
        go(library)
        catalog.limited(asked.last { of(it) === catalog }, 12, "Too many searches.")
        asked.clear()
        timer.pass(12_000)
        assertEquals(emptyList(), sentFor(catalog))
        go(catalog)
        assertEquals(listOf("made"), sentFor(catalog))
        assertNull(catalog.said, "It is on its way again.")
    }

    @Test
    fun aSearchThatWentWrongInTheOneIsMadeAgainOnTheWayBack() {
        go(library)
        submitted("made")
        go(catalog)
        library.failed(asked.first { of(it) === library }, "The helper did not answer.")
        asked.clear()
        assertTrue(library.failed)
        go(library)
        assertEquals(listOf("made"), sentFor(library))
        assertNull(library.said)
        assertFalse(library.failed)
    }

    /** The helper answers the search last sent for Apple Music without the explicit songs, which it may have in three seconds. */
    private fun answerWithout(vararg titles: String, words: String? = null) {
        val asking = asked.removeAt(asked.lastIndex)
        catalog.found(asking, titles.map(::song), words = words)
        catalog.lacks(asking, 3)
    }

    @Test
    fun whatASearchLacksComesByItselfAndNothingIsSaidOfIt() {
        submitted("made")
        answerWithout("Made Clean")
        timer.pass(3_000)
        assertEquals(listOf("made"), sentFor(catalog))
        assertFalse(catalog.searching, "It is no search that the listener waits for.")
        assertNull(catalog.said)
        assertEquals(listOf("Made Clean"), titles())
        assertTrue(answer(catalog, "Made Up", "Made Clean"))
        assertEquals(listOf("Made Up", "Made Clean"), titles())
        assertEquals("made", catalog.query?.text)
        timer.pass(60_000)
        assertEquals(emptyList(), sentFor(catalog))
    }

    @Test
    fun whereNothingWasFoundThatIsSaidUntilMoreHasCome() {
        submitted("made")
        answerWithout(words = "No songs were found.")
        timer.pass(3_000)
        assertEquals("No songs were found.", catalog.said)
        assertFalse(catalog.searching)
        answer(catalog, "Made Up")
        assertNull(catalog.said)
        assertEquals(listOf("Made Up"), titles())
        // The helper looked for all there is, and there is nothing: that is said in other words.
        submitted("nothing")
        answerWithout(words = "No songs were found. Explicit songs are left out.")
        timer.pass(3_000)
        catalog.found(asked.removeAt(asked.lastIndex), emptyList(), words = "No songs were found.")
        assertEquals("No songs were found.", catalog.said)
    }

    @Test
    fun whereASearchSentByItselfComesToNothingWhatWasFoundStaysAsItIs() {
        submitted("made")
        answerWithout("Made Clean")
        timer.pass(3_000)
        // The connection is gone. Some seconds later it is sent again.
        catalog.failed(asked.removeAt(asked.lastIndex), "The helper did not answer.")
        assertEquals(listOf("Made Clean"), titles())
        assertNull(catalog.said)
        assertFalse(catalog.failed)
        assertFalse(catalog.searching)
        timer.pass(SearchWatch.USUAL_WAIT * 1_000L)
        // Then the helper says to wait.
        catalog.limited(asked.removeAt(asked.lastIndex), 12, "Too many searches.")
        assertEquals(listOf("Made Clean"), titles())
        assertNull(catalog.said)
        assertFalse(catalog.searching)
        timer.pass(11_999)
        assertEquals(emptyList(), sentFor(catalog))
        timer.pass(1)
        // And then it finds nothing at all, which cannot be so.
        catalog.found(asked.removeAt(asked.lastIndex), emptyList(), words = "No songs were found.")
        assertEquals(listOf("Made Clean"), titles())
        assertNull(catalog.said)
    }

    @Test
    fun withTheConnectionGoneWhatASearchLacksIsAskedForWhenThereIsOneAgain() {
        submitted("made")
        answerWithout("Made Clean")
        timer.pass(3_000)
        // It was under way as the connection went: the session answers for it first, and then tells of the connection.
        catalog.failed(asked.removeAt(asked.lastIndex), "Not connected.")
        catalog.connected(false)
        timer.pass(600_000)
        assertEquals(emptyList(), sentFor(catalog))
        assertEquals(listOf("Made Clean"), titles())
        assertNull(catalog.said)
        assertFalse(catalog.searching)
        catalog.connected(true)
        timer.pass(0)
        assertEquals(listOf("made"), sentFor(catalog))
        answer(catalog, "Made Up", "Made Clean")
        assertEquals(listOf("Made Up", "Made Clean"), titles())
    }

    @Test
    fun whatASearchLacksIsAskedForWhenItsListIsInFrontAgain() {
        submitted("made")
        answerWithout("Made Clean")
        go(library)
        answer(library)
        timer.pass(60_000)
        assertEquals(emptyList(), sentFor(catalog))
        go(catalog)
        assertEquals(listOf("Made Clean"), titles())
        timer.pass(0)
        assertEquals(listOf("made"), sentFor(catalog))
        // The connection is lost while the playlists are in front. It waits for the listener once more.
        go(catalog, playlists = true)
        catalog.failed(asked.removeAt(asked.lastIndex), "The helper did not answer.")
        timer.pass(60_000)
        assertEquals(emptyList(), sentFor(catalog))
        go(catalog)
        timer.pass(0)
        assertEquals(listOf("made"), sentFor(catalog))
        answer(catalog, "Made Up", "Made Clean")
        assertEquals(listOf("Made Up", "Made Clean"), titles())
        // Songs were wanted, and now albums are.
        kind = SearchKind.Albums
        submitted("made")
        answerWithout("Made of Songs")
        kind = SearchKind.Songs
        submitted("made")
        assertNull(titles())
        answer(catalog, "Made Up", "Made Clean")
        timer.pass(60_000)
        assertEquals(emptyList(), sentFor(catalog))
    }

    @Test
    fun songsAreNotShownAsAlbums() {
        submitted("made")
        answer(catalog, "A Song")
        kind = SearchKind.Albums
        submitted("made")
        assertNull(titles())
        assertTrue(front.searching)
        answer(catalog, "An Album")
        assertEquals(listOf("An Album"), titles())
    }

    @Test
    fun whatWasFoundStaysWhileMoreIsTyped() {
        submitted("take")
        answer(catalog, "Take Five")
        typed("take f")
        timer.pass(SearchWatch.PAUSE)
        assertEquals(listOf("Take Five"), titles())
        assertEquals("take", front.query?.text)
        answer(catalog, "Take Five", "Take Flight")
        assertEquals("take f", front.query?.text)
        assertEquals(2, titles()?.size)
    }

    @Test
    fun theLibrarysAlbumsAreShownThoughItsSongsDidNotCome() {
        go(library)
        submitted("made")
        library.failed(asked.removeAt(asked.lastIndex), "Music did not answer in time.", albums = listOf(song("Made Up")), artists = emptyList())
        assertNull(library.lines)
        assertEquals(1, library.albums?.size)
        assertTrue(library.failed)
        // The songs are asked for again, and what was found stays till then.
        submitted("made")
        assertEquals(1, library.albums?.size)
        library.forget()
        assertNull(library.albums)
        assertNull(library.said)
        assertFalse(library.searching)
    }
}
