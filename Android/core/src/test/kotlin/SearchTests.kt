// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import org.ratecue.remote.core.SearchWatch.Query
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class SearchTests {
    private val timer = FakeTimer()
    private val sent = ArrayList<SearchWatch.Asking>()
    private val watch = SearchWatch(timer) { sent.add(it) }

    private fun songs(text: String) = Query(text, SearchScope.Catalog, SearchKind.Songs)

    /** What was sent, in order, as its words. */
    private fun texts() = sent.map { it.query.text }

    @Test
    fun aLongSearchIsCutWithNoCharacterCutInHalf() {
        val note = "\uD83C\uDFB5"
        watch.submitted(songs("x".repeat(250)))
        watch.submitted(songs("x".repeat(198) + note + "y"))
        watch.submitted(songs("x".repeat(199) + note + "y"))
        assertEquals(listOf("x".repeat(200), "x".repeat(198) + note, "x".repeat(199)), texts())
    }

    @Test
    fun toldToWaitWhileAnotherSearchIsTypedOnlyThatOneIsSent() {
        watch.submitted(songs("take"))
        watch.typed(songs("take five"))
        watch.limited(sent.last(), 12)
        timer.pass(60_000)
        assertEquals(listOf("take", "take five"), texts())
    }

    @Test
    fun aSearchThatWaitsForItsPauseWaitsAsLongAsTheHelperSays() {
        watch.submitted(songs("take"))
        timer.pass(300)
        watch.typed(songs("take five"))
        timer.pass(100)
        watch.limited(sent.last(), 12)
        // The pause in the typing is over long before the wait is.
        timer.pass(11_999)
        assertEquals(listOf("take"), texts())
        assertTrue(watch.waiting)
        timer.pass(1)
        assertEquals(listOf("take", "take five"), texts())
    }

    @Test
    fun theLibraryIsSearchedWhileAppleMusicHasToWait() {
        val atHome = Query("take five", SearchScope.Library, SearchKind.Songs)
        watch.submitted(songs("take five"))
        watch.limited(sent.last(), 12)
        timer.pass(1_000)
        // The limit is Apple's. The helper asks nobody but Music for this one.
        watch.submitted(atHome)
        assertEquals(atHome, sent.last().query)
        assertFalse(watch.waiting, "The listener looks elsewhere now, and the search of Apple Music is not sent again.")
        timer.pass(1_000)
        watch.submitted(songs("take five"))
        timer.pass(9_999)
        assertEquals(2, sent.size, "Back in Apple Music, what is left of the wait still holds.")
        timer.pass(1)
        assertEquals(songs("take five"), sent.last().query)
        assertEquals(3, sent.size)
    }

    @Test
    fun aSearchOfTheLibraryThatIsBeingTypedIsNotHeldBackByTheWaitOfTheOneBefore() {
        val atHome = Query("take", SearchScope.Library, SearchKind.Songs)
        watch.submitted(songs("take"))
        watch.typed(atHome)
        watch.limited(sent.last(), 12)
        timer.pass(SearchWatch.PAUSE)
        assertEquals(atHome, sent.last().query)
        timer.pass(60_000)
        assertEquals(2, sent.size)
    }

    @Test
    fun aWaitToldOfAnEarlierSearchDoesNotBringItBack() {
        watch.submitted(songs("take"))
        watch.submitted(songs("take five"))
        watch.limited(sent[0], 1)
        timer.pass(60_000)
        assertEquals(listOf("take", "take five"), texts())
        assertTrue(watch.counts(sent[1]))
    }

    @Test
    fun aSearchIsSentWhenTypingHasPausedAndNotForEveryKey() {
        for (text in listOf("ta", "tak", "take", "take ", "take f")) {
            assertTrue(watch.typed(songs(text)))
            timer.pass(120)
        }
        assertEquals(emptyList(), texts())
        assertTrue(watch.waiting)
        timer.pass(SearchWatch.PAUSE - 120 - 1)
        assertEquals(emptyList(), texts())
        timer.pass(1)
        assertEquals(listOf("take f"), texts())
        assertFalse(watch.waiting)
    }

    @Test
    fun aSubmittedSearchIsSentAtOnce() {
        watch.typed(songs("take five"))
        assertTrue(watch.submitted(songs("take five")))
        assertEquals(listOf("take five"), texts())
        // The pause that was running sends nothing more.
        timer.pass(5_000)
        assertEquals(1, sent.size)
    }

    @Test
    fun theSameSearchIsNotSentTwice() {
        watch.submitted(songs("take five"))
        watch.submitted(songs("take five"))
        watch.typed(songs("  take five "))
        timer.pass(5_000)
        assertEquals(1, sent.size)
        // Another kind or another place is another search.
        watch.submitted(Query("take five", SearchScope.Catalog, SearchKind.Albums))
        watch.submitted(Query("take five", SearchScope.Library, SearchKind.Songs))
        assertEquals(3, sent.size)
    }

    @Test
    fun theWordsAreSentWithoutTheSpaceAroundThemAndNoLongerThanTheHelperTakes() {
        watch.submitted(songs("  time out  "))
        assertEquals("time out", sent.last().query.text)
        watch.submitted(songs("x".repeat(500)))
        assertEquals(SearchWatch.LONGEST, sent.last().query.text.length)
    }

    @Test
    fun oneLetterIsSearchedForWhenSubmittedAndNotWhileTyping() {
        assertFalse(watch.typed(songs("t")))
        timer.pass(5_000)
        assertEquals(0, sent.size)
        assertTrue(watch.submitted(songs("t")))
        assertEquals(listOf("t"), texts())
    }

    @Test
    fun withTheFieldEmptiedNothingIsSentAndWhatIsOnItsWayIsDropped() {
        watch.submitted(songs("take five"))
        val asking = sent.last()
        assertTrue(watch.counts(asking))
        assertFalse(watch.typed(songs("")))
        assertFalse(watch.counts(asking))
        assertFalse(watch.submitted(songs("   ")))
        timer.pass(5_000)
        assertEquals(1, sent.size)
        // The same words typed again are a new search.
        watch.submitted(songs("take five"))
        assertEquals(2, sent.size)
    }

    @Test
    fun anAnswerToAnEarlierSearchDoesNotCount() {
        watch.submitted(songs("take"))
        val first = sent.last()
        // More is typed, and the first answer comes before the pause is over: it is still the last sent.
        watch.typed(songs("take five"))
        assertTrue(watch.counts(first))
        timer.pass(SearchWatch.PAUSE)
        assertFalse(watch.counts(first))
        assertTrue(watch.counts(sent.last()))
    }

    @Test
    fun toldToWaitTheSearchIsSentAgainWhenTheWaitIsOver() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last(), 12)
        assertTrue(watch.waiting)
        timer.pass(11_999)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(listOf("take five", "take five"), texts())
        assertTrue(watch.counts(sent.last()))
    }

    @Test
    fun anotherSearchAskedForDuringTheWaitIsSentWhenItIsOverAndInItsPlace() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last(), 12)
        timer.pass(2_000)
        watch.submitted(songs("time out"))
        timer.pass(9_999)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(listOf("take five", "time out"), texts())
        timer.pass(60_000)
        assertEquals(2, sent.size)
    }

    @Test
    fun aWaitWithNoLengthIsShortAndAnAbsurdOneIsCut() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last(), null)
        timer.pass(SearchWatch.USUAL_WAIT * 1_000L)
        assertEquals(2, sent.size)
        watch.limited(sent.last(), 86_400)
        timer.pass(SearchWatch.LONGEST_WAIT * 1_000L)
        assertEquals(3, sent.size)
    }

    @Test
    fun aSearchThatFailedIsSentAgainWhenAskedForAgain() {
        watch.submitted(songs("take five"))
        watch.failed(sent.last())
        watch.submitted(songs("take five"))
        assertEquals(2, sent.size)
    }

    @Test
    fun whatAnAnswerLacksIsAskedForOnceMoreByItself() {
        watch.submitted(songs("take five"))
        assertFalse(sent.last().byItself)
        watch.lacks(sent.last(), 12)
        assertFalse(watch.waiting, "Nobody is told to wait for it.")
        timer.pass(11_999)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(listOf("take five", "take five"), texts())
        assertTrue(sent.last().byItself)
        assertTrue(watch.counts(sent.last()))
        // This answer has it all.
        timer.pass(60_000)
        assertEquals(2, sent.size)
    }

    @Test
    fun theSameSearchIsSentThreeTimesMoreAndThenLeftAsItIs() {
        watch.submitted(songs("take five"))
        repeat(10) {
            watch.lacks(sent.last(), 3)
            timer.pass(3_000)
        }
        assertEquals(4, sent.size)
        watch.submitted(songs("take five"))
        timer.pass(60_000)
        assertEquals(4, sent.size)
        // Asked for again after another search it is a new one.
        watch.submitted(songs("time out"))
        watch.submitted(songs("take five"))
        assertFalse(sent.last().byItself)
        watch.lacks(sent.last(), 3)
        timer.pass(3_000)
        assertEquals(7, sent.size)
    }

    @Test
    fun whatAnAnswerLacksIsAskedForOnlyWhileItsWordsAreInTheField() {
        watch.submitted(songs("take five"))
        watch.lacks(sent.last(), 3)
        // A letter more, and less again before the pause is over: they are the words that were searched for.
        timer.pass(1_000)
        watch.typed(songs("take five x"))
        timer.pass(300)
        watch.typed(songs("take five"))
        assertFalse(watch.waiting)
        timer.pass(1_699)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(listOf("take five", "take five"), texts())
        // With other words searched for, the first are left alone.
        watch.lacks(sent.last(), 3)
        watch.typed(songs("take six"))
        timer.pass(60_000)
        assertEquals(listOf("take five", "take five", "take six"), texts())
        // An answer to the words before that comes while others are typed.
        watch.typed(songs("take seven"))
        watch.lacks(sent.last(), 1)
        timer.pass(60_000)
        assertEquals(listOf("take five", "take five", "take six", "take seven"), texts())
        // And with the field emptied nothing is sent.
        watch.lacks(sent.last(), 1)
        watch.typed(songs(""))
        timer.pass(60_000)
        assertEquals(4, sent.size)
    }

    @Test
    fun whatAnAnswerLacksWaitsForTheListenerWhoHasGoneToAnotherList() {
        watch.submitted(songs("take five"))
        watch.lacks(sent.last(), 3)
        timer.pass(1_000)
        watch.rest()
        timer.pass(60_000)
        assertEquals(1, sent.size)
        // They are back: it is sent at once, for its time has passed.
        watch.submitted(songs("take five"))
        timer.pass(0)
        assertEquals(2, sent.size)
        assertTrue(sent.last().byItself)
        // The next answer comes while they are away, and what is left of its wait still holds.
        watch.rest()
        watch.lacks(sent.last(), 10)
        timer.pass(4_000)
        watch.submitted(songs("take five"))
        timer.pass(5_999)
        assertEquals(2, sent.size)
        timer.pass(1)
        assertEquals(3, sent.size)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun whatAnAnswerLacksWaitsForAConnectionAndUsesUpNoTryWithout() {
        watch.submitted(songs("take five"))
        watch.lacks(sent.last(), 3)
        timer.pass(1_000)
        watch.connected(false)
        timer.pass(600_000)
        assertEquals(1, sent.size)
        // The connection is back, and the time of the answer has long passed.
        watch.connected(true)
        timer.pass(0)
        assertEquals(2, sent.size)
        assertTrue(sent.last().byItself)
        // One that was under way as the connection went may have reached the helper, and is one of the three.
        watch.lacks(sent.last(), 5)
        watch.connected(false)
        timer.pass(2_000)
        watch.connected(true)
        timer.pass(2_999)
        assertEquals(2, sent.size)
        timer.pass(1)
        assertEquals(3, sent.size)
        watch.lacks(sent.last(), 3)
        timer.pass(3_000)
        assertEquals(4, sent.size)
        watch.lacks(sent.last(), 3)
        watch.connected(false)
        watch.connected(true)
        timer.pass(60_000)
        assertEquals(4, sent.size, "Three more were sent, however often the connection went.")
    }

    @Test
    fun aConnectionThatComesBackHasNothingSentForAListThatIsNotInFrontNorWhileOtherWordsAreTyped() {
        watch.submitted(songs("take five"))
        watch.lacks(sent.last(), 3)
        watch.rest()
        watch.connected(false)
        // The listener is back before the connection is, as when the app comes to the front.
        watch.submitted(songs("take five"))
        timer.pass(60_000)
        assertEquals(1, sent.size)
        watch.rest()
        watch.connected(true)
        timer.pass(60_000)
        assertEquals(1, sent.size)
        watch.submitted(songs("take five"))
        watch.connected(false)
        watch.typed(songs("take six"))
        watch.connected(true)
        timer.pass(0)
        assertEquals(1, sent.size)
        timer.pass(SearchWatch.PAUSE)
        assertEquals(listOf("take five", "take six"), texts())
        assertFalse(sent.last().byItself)
        assertEquals(0, timer.waiting)
    }

    @Test
    fun aSearchThatIsAskedForWithoutAConnectionIsSentAllTheSame() {
        watch.connected(false)
        assertTrue(watch.submitted(songs("take five")))
        assertEquals(1, sent.size)
        watch.typed(songs("take six"))
        timer.pass(SearchWatch.PAUSE)
        assertEquals(listOf("take five", "take six"), texts())
    }

    @Test
    fun whatAnAnswerToAnEarlierSearchLacksIsNobodysConcern() {
        watch.submitted(songs("take"))
        watch.submitted(songs("take five"))
        watch.lacks(sent[0], 1)
        timer.pass(60_000)
        assertEquals(2, sent.size)
        // A wait of nothing is a second, and an absurd one a minute.
        watch.lacks(sent[1], 0)
        timer.pass(999)
        assertEquals(2, sent.size)
        timer.pass(1)
        assertEquals(3, sent.size)
        watch.lacks(sent[2], 86_400)
        timer.pass(SearchWatch.LONGEST_WAIT * 1_000L)
        assertEquals(4, sent.size)
    }

    @Test
    fun toldToWaitWhileTheListenerIsElsewhereItIsSentWhenTheyAreBack() {
        watch.submitted(songs("take five"))
        watch.rest()
        watch.limited(sent.last(), 12)
        assertFalse(watch.waiting)
        timer.pass(5_000)
        watch.submitted(songs("take five"))
        timer.pass(6_999)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(2, sent.size)
        assertFalse(sent.last().byItself, "Its answer is waited for as that of any search.")
    }

    @Test
    fun whatIsSaidOfASearch() {
        assertEquals("No songs were found in Apple Music for \"zzz\".", Says.nothingFound("zzz", SearchScope.Catalog, SearchKind.Songs, originals = true))
        assertEquals("No albums were found in Apple Music for \"zzz\".", Says.nothingFound("zzz", SearchScope.Catalog, SearchKind.Albums, originals = true))
        assertEquals("No artists were found in Apple Music for \"zzz\".", Says.nothingFound("zzz", SearchScope.Catalog, SearchKind.Artists))
        // Where the explicit ones were not looked for, Apple Music may well have what was typed. An artist is found with them or without.
        assertEquals(
            "No songs were found in Apple Music for \"zzz\". Explicit songs are left out of this search. Look for the artist to find them.",
            Says.nothingFound("zzz", SearchScope.Catalog, SearchKind.Songs),
        )
        assertEquals(
            "No albums were found in Apple Music for \"zzz\". Explicit albums are left out of this search. Look for the artist to find them.",
            Says.nothingFound("zzz", SearchScope.Catalog, SearchKind.Albums),
        )
        assertEquals("No songs were found in the library for \"zzz\".", Says.nothingFound("zzz", SearchScope.Library, SearchKind.Songs))
        // A helper that searched the library for artists and albums too found none of the three.
        assertEquals("Nothing was found in the library for \"zzz\".", Says.nothingFound("zzz", SearchScope.Library, SearchKind.Songs, everyKind = true))
        assertEquals("Search for songs, albums or artists.", Says.toSearch(SearchScope.Catalog))
        assertEquals("Search the library on the Mac for artists, albums or songs.", Says.toSearch(SearchScope.Library))
        val limited = RemoteError(Errors.SEARCH_LIMITED, "Too many searches in a short time.", retryAfter = 12)
        assertEquals("Too many searches in a short time. Searching again in 12 seconds.", Says.refused(limited))
        assertEquals("Too many searches in a short time. Searching again in a second.", Says.refused(limited.copy(retryAfter = 1)))
        assertEquals("Too many searches in a short time.", Says.refused(limited.copy(retryAfter = null)))
        assertEquals("Too many searches in a short time. Asking again in 12 seconds.", Says.refused(limited, Says.ASKING_AGAIN))
        // Any other refusal is said in the helper's words as they came.
        assertEquals("Apple's search cannot be reached.", Says.refused(RemoteError(Errors.SEARCH_UNAVAILABLE, "Apple's search cannot be reached.")))
        assertEquals("The helper did not answer.", Says.unanswered(connected = true))
        assertEquals("Not connected to the helper.", Says.unanswered(connected = false))
    }

    @Test
    fun aHelperBuiltBeforeItFoundArtistsIsToldByItsAnswers() {
        // The three answers the protocol gives for such a helper.
        val noArtists = RemoteError(Errors.BAD_REQUEST, "search needs a scope of catalog or library and a kind of songs or albums.")
        val songsOnly = RemoteError(Errors.BAD_REQUEST, "The library is searched for songs.")
        val noRequest = RemoteError(Errors.BAD_REQUEST, "The helper does not know the request \"artist\".")
        assertTrue(noArtists.badRequest)
        assertTrue(songsOnly.badRequest)
        assertFalse(noArtists.unknownRequest)
        assertTrue(noRequest.unknownRequest)
        // An artist's albums that such a helper does not list are said in the app's words, and any other refusal in the helper's.
        assertEquals(Says.ARTIST_OLDER_HELPER, Says.unlistedArtist(noRequest))
        assertEquals("Apple Music has no such artist.", Says.unlistedArtist(RemoteError(Errors.BAD_REQUEST, "Apple Music has no such artist.")))
        val limited = RemoteError(Errors.SEARCH_LIMITED, "Too many searches in a short time.", retryAfter = 12)
        assertEquals("Too many searches in a short time. Asking again in 12 seconds.", Says.unlistedArtist(limited))
        // A search that the service does not answer is not a helper that is older.
        assertFalse(RemoteError(Errors.SEARCH_UNAVAILABLE, "Apple's search cannot be reached.").badRequest)
        assertEquals(listOf("songs", "albums", "artists"), SearchKind.entries.map { it.wire })
    }
}
