// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import org.ratecue.remote.core.PictureWatch.Then
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class PictureTests {
    private val timer = FakeTimer()
    private val asked = ArrayList<PictureWatch.Asking>()
    private val watch = PictureWatch(timer) { asked.add(it) }

    private val takeFive = PictureWatch.Of("track-1", "Take Five", "The Dave Brubeck Quartet", "Time Out")
    private val blueRondo = PictureWatch.Of("track-2", "Blue Rondo À la Turk", "The Dave Brubeck Quartet", "Time Out")
    private val silver = PictureWatch.Of("track-3", "Silver, Blue & Gold", "Bad Company", "Run With the Pack")

    private val timeOut = 11
    private val runWithThePack = 22

    /** What was asked, in order: each track and which asking of it. */
    private fun askings() = asked.map { it.of to it.attempt }

    /** The helper answers the asking last made. With no mark, it gave no picture or did not answer. */
    private fun answer(mark: Int?) = watch.answered(asked.last(), mark)

    @Test
    fun aNewTrackIsAskedAboutAtOnceAndItsPictureShown() {
        assertEquals(Then.GOES, watch.track(takeFive))
        assertEquals(listOf(takeFive to 0), askings())
        assertTrue(answer(timeOut))
        // The same state again asks nothing more.
        assertEquals(Then.STAYS, watch.track(takeFive))
        assertEquals(1, asked.size)
    }

    @Test
    fun itIsAskedAboutTwiceMoreAndThenLeftAlone() {
        watch.track(takeFive)
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[0])
        assertEquals(takeFive to 1, askings().last())
        // The same picture again is not shown again.
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[1])
        assertEquals(takeFive to 2, askings().last())
        assertFalse(answer(timeOut))
        timer.pass(60_000)
        assertEquals(3, asked.size)
    }

    @Test
    fun aPictureThatComesLateIsShownWhenItComes() {
        watch.track(takeFive)
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[0])
        assertTrue(answer(timeOut))
    }

    @Test
    fun theNextTrackOfAnAlbumKeepsTheAlbumsPicture() {
        watch.track(takeFive)
        answer(timeOut)
        // The picture is taken away for the new track, and shown again as soon as it is given.
        assertEquals(Then.GOES, watch.track(blueRondo))
        assertTrue(answer(timeOut))
    }

    @Test
    fun thePictureOfTheAlbumBeforeIsNotShownForANewAlbum() {
        watch.track(takeFive)
        answer(timeOut)
        assertEquals(Then.GOES, watch.track(silver))
        // Music has not caught up: the helper gives the picture it gave before.
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[0])
        assertTrue(answer(runWithThePack))
    }

    @Test
    fun thePictureOfTheAlbumBeforeIsNeverShownForAnotherAlbumHoweverOftenItIsGiven() {
        watch.track(takeFive)
        answer(timeOut)
        watch.track(silver)
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[1])
        assertFalse(answer(timeOut))
        // Nor for the album after that one.
        val candyman = PictureWatch.Of("track-4", "You're Goin' Miss Your Candyman", "Terry Callier", "What Color Is Love")
        watch.track(candyman)
        assertFalse(answer(timeOut))
        // Back on its own album it is shown at once.
        watch.track(blueRondo)
        assertTrue(answer(timeOut))
    }

    @Test
    fun aPictureThatChangesUnderTheSameNameReplacesTheFirst() {
        watch.track(silver)
        // Nothing was shown before it, so the first picture given is taken.
        assertTrue(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[0])
        assertTrue(answer(runWithThePack))
    }

    @Test
    fun aTrackWhoseWordsChangeUnderTheSameNameIsAskedAboutAnew() {
        watch.track(takeFive)
        answer(timeOut)
        val sameName = silver.copy(ref = takeFive.ref)
        assertEquals(Then.GOES, watch.track(sameName))
        assertEquals(sameName to 0, askings().last())
    }

    @Test
    fun anAnswerForATrackThatHasGoneIsDropped() {
        watch.track(takeFive)
        val forTakeFive = asked.last()
        watch.track(silver)
        assertFalse(watch.answered(forTakeFive, timeOut))
        // And the track that has gone is not asked about again.
        timer.pass(60_000)
        assertEquals(listOf(takeFive to 0, silver to 0), askings())
    }

    @Test
    fun withNoAnswerItIsAskedAboutAgainAsIfNoPictureHadCome() {
        watch.track(takeFive)
        assertFalse(answer(null))
        assertEquals(1, asked.size)
        timer.pass(PictureWatch.AGAIN[0])
        assertEquals(listOf(takeFive to 0, takeFive to 1), askings())
        assertTrue(answer(timeOut))
    }

    @Test
    fun withNoTrackNothingIsShownOrAsked() {
        watch.track(takeFive)
        answer(timeOut)
        assertEquals(Then.GOES, watch.track(null))
        timer.pass(60_000)
        assertEquals(1, asked.size)
    }

    @Test
    fun aTrackThatIsGoneForAMomentHasItsPictureBackAndIsNotAskedAboutFromTheStart() {
        watch.track(takeFive)
        answer(timeOut)
        // The helper's state comes without its track, and then with it.
        assertEquals(Then.GOES, watch.track(null))
        assertEquals(Then.RETURNS, watch.track(takeFive))
        assertEquals(1, asked.size)
        // The askings go on from where they were.
        timer.pass(PictureWatch.AGAIN[0])
        assertEquals(takeFive to 1, askings().last())
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[1])
        assertEquals(takeFive to 2, askings().last())
        assertFalse(answer(timeOut))
        // With all three made, the track coming and going asks nothing.
        watch.track(null)
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(60_000)
        assertEquals(3, asked.size)
    }

    @Test
    fun howeverOftenATrackComesAndGoesItIsAskedAboutThreeTimes() {
        watch.track(takeFive)
        answer(timeOut)
        // Each asking after the first is still unanswered when the track goes, as was seen with
        // a Music that took ten seconds over a picture.
        repeat(5) {
            timer.pass(PictureWatch.AGAIN.last())
            val unanswered = asked.last()
            watch.track(null)
            assertFalse(watch.answered(unanswered, timeOut))
            assertEquals(Then.RETURNS, watch.track(takeFive))
        }
        timer.pass(60_000)
        assertEquals(listOf(takeFive to 0, takeFive to 1, takeFive to 2), askings())
    }

    @Test
    fun aTrackThatComesBackWithNoPictureShownStaysWithoutOne() {
        watch.track(takeFive)
        assertFalse(answer(null))
        watch.track(null)
        assertEquals(Then.GOES, watch.track(takeFive))
        assertEquals(1, asked.size)
        timer.pass(PictureWatch.AGAIN[0])
        assertEquals(takeFive to 1, askings().last())
        assertTrue(answer(timeOut))
    }

    @Test
    fun onANewConnectionTheSameTrackShowsItsPictureAndIsAskedAboutFromTheStart() {
        watch.track(takeFive)
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[0])
        val old = asked.last()
        // The connection goes and comes back, with the same track.
        watch.track(null)
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(takeFive))
        assertEquals(takeFive to 0, askings().last())
        // An answer to an asking made on the old connection is dropped, and starts nothing.
        assertFalse(watch.answered(old, runWithThePack))
        // The picture already on show is not shown again.
        assertFalse(answer(timeOut))
        timer.pass(PictureWatch.AGAIN[0])
        // Music has caught up since, and the picture that comes now replaces the first.
        assertTrue(answer(runWithThePack))
        timer.pass(60_000)
        assertEquals(listOf(takeFive to 0, takeFive to 1, takeFive to 0, takeFive to 1, takeFive to 2), askings())
    }

    @Test
    fun anotherTrackBetweenMeansThePictureDoesNotReturn() {
        watch.track(takeFive)
        answer(timeOut)
        watch.track(silver)
        answer(runWithThePack)
        // Take Five again: the picture on show is Run With the Pack's, and it goes.
        assertEquals(Then.GOES, watch.track(takeFive))
        assertEquals(takeFive to 0, askings().last())
        assertTrue(answer(timeOut))
    }
}
