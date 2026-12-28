// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import org.ratecue.remote.core.PictureWatch.Then
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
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
        // The picture does not go between two tracks of an album. The helper is asked all the same.
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        assertEquals(blueRondo to 0, askings().last())
        // The same picture, given for the new track, is not shown again.
        assertFalse(answer(timeOut))
    }

    @Test
    fun aTrackOfTheAlbumWithAPictureOfItsOwnIsShownThatOneWhenItComes() {
        watch.track(takeFive)
        answer(timeOut)
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        val itsOwn = 33
        assertTrue(answer(itsOwn))
        // Take Five again has the album's last picture until its own is given, and then its own.
        assertEquals(Then.RETURNS, watch.track(takeFive))
        assertTrue(answer(timeOut))
    }

    @Test
    fun wokenOnALaterTrackOfTheAlbumThePictureIsThereThoughTheHelperHasNone() {
        watch.track(takeFive)
        answer(timeOut)
        // The phone sleeps: the connection goes, and comes back three tracks on.
        assertEquals(Then.GOES, watch.track(null))
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        // The helper has no picture for a track that was playing before it was asked.
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[1])
        assertFalse(answer(null))
        // The album's picture is on show, so the track is not asked about any more.
        timer.pass(600_000)
        assertEquals(listOf(takeFive to 0, blueRondo to 0, blueRondo to 1, blueRondo to 2), askings())
        assertEquals(Then.STAYS, watch.track(blueRondo))
    }

    @Test
    fun anAlbumOfTheSameNameByAnotherArtistDoesNotKeepThePicture() {
        watch.track(takeFive)
        answer(timeOut)
        val another = PictureWatch.Of("track-5", "Time Out", "Somebody Else", "Time Out")
        assertEquals(Then.GOES, watch.track(another))
    }

    @Test
    fun tracksWithNoAlbumNamedDoNotShareAPicture() {
        val one = PictureWatch.Of("track-6", "One", "Somebody", "")
        val two = PictureWatch.Of("track-7", "Two", "Somebody", "")
        watch.track(one)
        answer(timeOut)
        assertEquals(Then.GOES, watch.track(two))
    }

    @Test
    fun aTrackTheHelperHasNoPictureForIsAskedAboutNowAndThenWhileItStays() {
        watch.track(silver)
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[1])
        assertFalse(answer(null))
        assertEquals(3, asked.size)
        // Nothing sooner than the longer wait.
        timer.pass(PictureWatch.LATER - 1)
        assertEquals(3, asked.size)
        timer.pass(1)
        assertEquals(silver to 3, askings().last())
        assertFalse(answer(null))
        timer.pass(PictureWatch.LATER)
        assertEquals(silver to 4, askings().last())
        // Music has come to have one. It is shown, and the asking ends.
        assertTrue(answer(runWithThePack))
        timer.pass(600_000)
        assertEquals(5, asked.size)
    }

    @Test
    fun aTrackThatNeverHasAPictureIsNotAskedAboutForEver() {
        watch.track(silver)
        repeat(60) {
            assertFalse(answer(null))
            timer.pass(PictureWatch.LATER)
        }
        assertEquals(PictureWatch.MOST, asked.size)
        // A new connection begins the count again.
        watch.track(null)
        watch.anew()
        assertEquals(Then.GOES, watch.track(silver))
        assertEquals(silver to 0, askings().last())
    }

    @Test
    fun aTrackWithNoPictureThatIsGoneForAMomentIsNotAskedAboutSooner() {
        watch.track(silver)
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(null))
        timer.pass(PictureWatch.AGAIN[1])
        assertFalse(answer(null))
        // The state comes without its track and with it again, as it does when Music is slow.
        watch.track(null)
        assertEquals(Then.GOES, watch.track(silver))
        assertEquals(3, asked.size)
        timer.pass(PictureWatch.LATER)
        assertEquals(silver to 3, askings().last())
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
        // Back on its own album it is there at once, before the helper has been heard.
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        assertFalse(answer(timeOut))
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
    fun aTrackWhosePictureCameTwiceTheSameIsSettledAndANewConnectionAsksNothingAboutIt() {
        watch.track(takeFive)
        answer(timeOut)
        // Once is not settled: Music has been seen to give another picture a moment later.
        assertNull(watch.settled(takeFive))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(timeOut))
        assertEquals(timeOut, watch.settled(takeFive))
        assertNull(watch.settled(blueRondo))
        // The connection goes and comes back, with the same track, as when the phone has slept.
        assertEquals(Then.GOES, watch.track(null))
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(600_000)
        assertEquals(listOf(takeFive to 0, takeFive to 1), askings())
        // And again, however often.
        watch.track(null)
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(600_000)
        assertEquals(2, asked.size)
        assertEquals(timeOut, watch.settled(takeFive))
    }

    @Test
    fun onItsFirstConnectionASettledTrackIsStillAskedAboutAThirdTime() {
        watch.track(takeFive)
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[0])
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[1])
        assertEquals(takeFive to 2, askings().last())
        // Music has caught up by then: the picture that comes replaces the first, and is not settled until it has come again.
        assertTrue(answer(runWithThePack))
        assertNull(watch.settled(takeFive))
        watch.track(null)
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(takeFive))
        assertEquals(takeFive to 0, askings().last())
        assertFalse(answer(runWithThePack))
        assertEquals(runWithThePack, watch.settled(takeFive))
    }

    @Test
    fun theNextTrackOfAnAlbumIsSettledByItsOwnAnswersAndThenAskedAboutNoMore() {
        watch.track(takeFive)
        answer(timeOut)
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        // The album's picture is on show for it. That is not yet the helper's word for the track.
        assertNull(watch.settled(blueRondo))
        assertFalse(answer(timeOut))
        assertNull(watch.settled(blueRondo))
        timer.pass(PictureWatch.AGAIN[0])
        assertFalse(answer(timeOut))
        assertEquals(timeOut, watch.settled(blueRondo))
        watch.track(null)
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        timer.pass(600_000)
        assertEquals(listOf(takeFive to 0, blueRondo to 0, blueRondo to 1), askings())
    }

    @Test
    fun aTrackWithNoPictureIsNeverSettled() {
        watch.track(silver)
        repeat(4) {
            assertFalse(answer(null))
            timer.pass(PictureWatch.LATER)
        }
        assertNull(watch.settled(silver))
    }

    @Test
    fun aPictureKeptFromBeforeTheAppWasStartedIsItsTracksWithNothingAsked() {
        watch.keep(takeFive.ref, PictureWatch.words(takeFive), timeOut)
        watch.anew()
        // The state comes without a track at first, and then with the track that was playing.
        assertEquals(Then.STAYS, watch.track(null))
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(600_000)
        assertTrue(asked.isEmpty())
        assertEquals(timeOut, watch.settled(takeFive))
        // Nor on a later connection.
        watch.track(null)
        watch.anew()
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(600_000)
        assertTrue(asked.isEmpty())
        // The next track of the album has the picture at once, and is asked about as any new track is.
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        assertEquals(listOf(blueRondo to 0), askings())
    }

    @Test
    fun aPictureKeptFromBeforeIsNotShownForAnotherTrack() {
        watch.keep(takeFive.ref, PictureWatch.words(takeFive), timeOut)
        // Another track of the same album was not the one it was kept for. It is asked about from the start.
        assertEquals(Then.GOES, watch.track(blueRondo))
        assertEquals(blueRondo to 0, askings().last())
        // Nor is a track with the same name for its picture and other words.
        assertEquals(Then.GOES, watch.track(silver.copy(ref = takeFive.ref)))
        // Nor one with the same words under another name.
        assertEquals(Then.GOES, watch.track(takeFive.copy(ref = "track-9")))
        assertEquals(3, asked.size)
    }

    @Test
    fun theKeptPicturesTrackComingAfterATrackWithNoPictureStillHasIt() {
        watch.keep(takeFive.ref, PictureWatch.words(takeFive), timeOut)
        watch.track(silver)
        assertFalse(answer(null))
        // Nothing was shown meanwhile, so the picture the app has is still the kept one.
        assertEquals(Then.RETURNS, watch.track(takeFive))
        timer.pass(600_000)
        assertEquals(listOf(silver to 0), askings())
    }

    @Test
    fun onceAnotherPictureIsShownTheKeptOneIsNobodys() {
        watch.keep(takeFive.ref, PictureWatch.words(takeFive), timeOut)
        watch.track(silver)
        assertTrue(answer(runWithThePack))
        // The app has one picture in hand, and it is now Run With the Pack's.
        assertEquals(Then.GOES, watch.track(takeFive))
        assertEquals(takeFive to 0, askings().last())
        assertTrue(answer(timeOut))
    }

    @Test
    fun aPictureIsKeptOnlyBeforeAnyTrackWasSeenAndIsForgottenWithItsHelper() {
        watch.keep(takeFive.ref, PictureWatch.words(takeFive), timeOut)
        watch.forgetKept()
        assertEquals(Then.GOES, watch.track(takeFive))
        assertEquals(takeFive to 0, askings().last())
        // With a track seen, the app is no longer starting: what it has in hand is that track's.
        watch.keep(silver.ref, PictureWatch.words(silver), runWithThePack)
        assertEquals(Then.GOES, watch.track(silver))
        assertEquals(silver to 0, askings().last())
    }

    @Test
    fun onANewConnectionATrackWhosePictureCameOnceShowsItAndIsAskedAboutFromTheStart() {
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
    fun aPictureThatIsDrawnLargerIsAskedForOnceMore() {
        watch.track(takeFive)
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[0])
        answer(timeOut)
        timer.pass(PictureWatch.AGAIN[1])
        answer(timeOut)
        assertEquals(3, asked.size)
        watch.larger()
        assertEquals(4, asked.size)
        // The same cover in another size is another picture, by its mark.
        val timeOutLarge = 12
        assertTrue(answer(timeOutLarge))
        timer.pass(600_000)
        assertEquals(4, asked.size)
        // The next track of the album has the larger one.
        assertEquals(Then.RETURNS, watch.track(blueRondo))
        assertFalse(answer(timeOutLarge))
    }

    @Test
    fun aPictureThatIsNoLargerAtTheHelperIsAskedForOnceMoreAndStays() {
        watch.track(takeFive)
        answer(timeOut)
        // Before its second asking came due. That one is made now, and the third follows as ever.
        watch.larger()
        assertEquals(takeFive to 1, askings().last())
        assertFalse(answer(timeOut))
        assertEquals(timeOut, watch.settled(takeFive))
        timer.pass(600_000)
        assertEquals(3, asked.size)
    }

    @Test
    fun withNoPictureOnShowNothingIsAskedForItsSize() {
        watch.larger()
        assertEquals(0, asked.size)
        watch.track(takeFive)
        answer(null)
        watch.larger()
        assertEquals(1, asked.size, "It is asked about again in a moment as it is.")
        timer.pass(PictureWatch.AGAIN[0])
        assertTrue(answer(timeOut))
        watch.track(null)
        watch.larger()
        assertEquals(2, asked.size)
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
