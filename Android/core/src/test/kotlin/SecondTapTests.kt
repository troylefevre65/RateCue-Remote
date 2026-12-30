// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Which tap is the second half of the one before, and which is one of its own. The place and the times are made up: a tap at 300 by 1100, lifted at 10,000 ms. */
class SecondTapTests {
    private val taps = SecondTap(near = 64f)

    private fun tap(at: Long = 10_000) = taps.tapped(300f, 1_100f, at)

    /** Whether another one at the same place, that long after the first was lifted, is its second half. */
    private fun second(after: Long, x: Float = 300f, y: Float = 1_100f) = taps.isSecond(x, y, 10_000 + after)

    @Test
    fun aSecondTapDoesNothingToWhatTheFirstHasPutThere() {
        tap()
        taps.did(10_010)
        assertTrue(second(after = 100))
        assertTrue(second(after = 400))
        assertTrue(second(after = 699))
        assertFalse(second(after = 700), "By now somebody can have seen what is there.")
    }

    @Test
    fun twoTapsOnTheMarkForTheNextTrackAreTwo() {
        assertFalse(taps.isSecond(300f, 1_100f, 5_000), "Nothing was tapped yet.")
        tap()
        assertFalse(second(after = 100), "The first has changed nothing under the finger.")
        // It has, and the one after that has not.
        taps.did(10_010)
        taps.tapped(300f, 1_100f, 10_800)
        assertFalse(second(after = 900))
    }

    @Test
    fun aTapSomewhereElseIsMeantForWhatHasCome() {
        tap()
        taps.did(10_010)
        assertTrue(second(after = 300, x = 340f, y = 1_140f), "57 pixels from the first.")
        assertFalse(second(after = 300, x = 350f, y = 1_150f), "71 pixels from the first.")
        assertFalse(second(after = 50, y = 1_192f), "The next line of the list.")
    }

    @Test
    fun aPageThatTakesItsTimeIsWaitedFor() {
        tap()
        taps.opens()
        assertTrue(second(after = 900), "It is not there yet, and the tap would open it again.")
        taps.came(11_100)
        assertTrue(second(after = 1_300))
        assertTrue(second(after = 1_599))
        assertFalse(second(after = 1_600), "It was there for half a second.")
    }

    @Test
    fun aPageThatIsThereAtOnceHasTheSameTimeAsAnythingElse() {
        tap()
        taps.opens()
        taps.came(10_120)
        assertTrue(second(after = 699))
        assertFalse(second(after = 700))
    }

    @Test
    fun aPageThatNeverComesHoldsNothingUp() {
        tap()
        taps.opens()
        assertTrue(second(after = 1_999))
        assertFalse(second(after = 2_000))
    }

    @Test
    fun aPageThatIsBackByItselfKeepsNoTapFromIt() {
        // Something of Android's lay over the app for a moment.
        tap()
        taps.came(10_100)
        assertFalse(second(after = 200))
        // The listener went on by a key, long after the last tap.
        taps.did(14_000)
        assertFalse(second(after = 4_100))
    }

    @Test
    fun aBurstOfTapsIsOne() {
        tap()
        taps.did(10_010)
        for (after in listOf(250L, 500L, 750L, 1_000L)) {
            assertTrue(second(after), "The one after $after ms")
            taps.kept(10_000 + after + 20)
        }
        assertFalse(second(after = 1_400))
    }

    @Test
    fun aQuestionThatClosesAfterThePageBeneathWasOpenedChangesNothing() {
        // "Play next" was tapped. That closes the window with the choices and asks something in another, and Android tells of the closing last.
        tap()
        taps.did(10_005)
        taps.did(10_030)
        assertTrue(second(after = 699))
        assertFalse(second(after = 700))
    }

    @Test
    fun aSecondTapOnTheAppsIconDoesNothingInTheApp() {
        taps.arrives(10_000)
        assertTrue(second(after = 50), "Its window takes touches before it is the one in front.")
        taps.came(10_200)
        assertTrue(second(after = 300))
        assertTrue(second(after = 699, x = 20f, y = 40f), "Where the icon was is not known.")
        assertFalse(second(after = 700), "The app was there for half a second.")
    }

    @Test
    fun anAppThatIsThereAtOnceHasTheSameTimeAsAPage() {
        taps.arrives(10_000)
        taps.came(10_050)
        assertTrue(second(after = 699))
        assertFalse(second(after = 700))
        // One that is slow to come is there for half a second first.
        taps.arrives(20_000)
        taps.came(20_900)
        assertTrue(taps.isSecond(300f, 1_100f, 21_399))
        assertFalse(taps.isSecond(300f, 1_100f, 21_400))
    }

    @Test
    fun oneMoreAfterATapThatCameWithTheAppBelongsToIt() {
        taps.arrives(10_000)
        taps.came(10_200)
        assertTrue(second(after = 650))
        taps.kept(10_690)
        assertTrue(second(after = 950))
        assertFalse(second(after = 990))
        // From here on it goes by what was tapped in the app.
        tap(at = 11_000)
        assertFalse(second(after = 1_100))
        taps.did(11_010)
        assertTrue(second(after = 1_400))
    }

    @Test
    fun anAppThatIsBesideAnotherWaitsForNothingLonger() {
        taps.arrives(10_000)
        assertTrue(second(after = 1_999))
        assertFalse(second(after = 2_000), "The other app is the one in front.")
        // A tap in this one a minute later brings it in front, and the next is meant.
        tap(at = 70_000)
        taps.came(70_005)
        assertFalse(taps.isSecond(300f, 1_100f, 70_200))
    }

    @Test
    fun whatWasTappedBeforeTheAppWentIsForgotten() {
        tap()
        taps.opens()
        taps.arrives(10_400)
        taps.came(10_500)
        assertTrue(second(after = 1_099))
        assertFalse(second(after = 1_100), "The page that the tap had opened is no reason any more.")
    }

    @Test
    fun playTappedTwiceDoesNotPauseWhatItHasStarted() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        assertFalse(second(after = 100), "It is still Play, and asks for the same once more.")
        taps.turned(SecondTap.Mark.Player, 10_200, toPause = true)
        assertTrue(second(after = 450))
        assertTrue(second(after = 699))
        assertFalse(second(after = 700))
        assertFalse(second(after = 450, x = 420f), "The mark for the next track.")
    }

    @Test
    fun aMarkThatTakesItsTimeIsThereForHalfASecondFirst() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        // Music can need seconds for a song that comes from the web, and somebody taps again since nothing seemed to happen.
        taps.turned(SecondTap.Mark.Player, 13_000, toPause = true)
        assertTrue(second(after = 3_100))
        assertTrue(second(after = 3_499))
        assertFalse(second(after = 3_500))
    }

    @Test
    fun whoeverTapsPauseAgainAndAgainIsNotHeldBack() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        taps.turned(SecondTap.Mark.Player, 10_300, toPause = true)
        // The music is louder than was thought. The first of them is held back, and none after that.
        assertTrue(second(after = 650))
        taps.kept(10_700)
        assertFalse(second(after = 850))
        // It is paused by that one. The rest of them have it stay so for as long as they come.
        tap(at = 10_900)
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_903))
        taps.turned(SecondTap.Mark.Player, 11_050)
        for (after in listOf(1_100L, 1_350L, 1_600L, 1_850L)) {
            assertTrue(second(after), "The one after $after ms")
            taps.kept(10_000 + after + 40)
        }
        assertFalse(second(after = 2_200))
    }

    @Test
    fun aSecondTapThatBeganBeforeTheMarkTurnedIsOneToo() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        // Another finger comes down, the mark turns, and the finger is lifted.
        tap(at = 10_180)
        taps.turned(SecondTap.Mark.Player, 10_200, toPause = true)
        assertTrue(second(after = 260))
    }

    @Test
    fun aMarkThatTurnsKeepsNothingFromWhatWasTappedAfterIt() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        // The next track was asked for as well, and is asked for once more.
        taps.tapped(500f, 1_100f, 10_150)
        taps.turned(SecondTap.Mark.Player, 10_200, toPause = true)
        assertFalse(second(after = 300, x = 500f))
        // It has turned by somebody else's doing long after, and nothing was tapped for it.
        taps.turned(SecondTap.Mark.Player, 60_000)
        assertFalse(second(after = 50_100, x = 500f))
    }

    @Test
    fun oneMarkIsNotTakenForAnother() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Star, 10_003))
        // The track ends meanwhile, and Music stops.
        taps.turned(SecondTap.Mark.Player, 10_100)
        assertFalse(second(after = 200))
        taps.turned(SecondTap.Mark.Star, 10_400)
        assertTrue(second(after = 899))
        assertFalse(second(after = 900))
    }

    @Test
    fun aSecondTapOnTheKeyboardsSearchIsNotForWhatLiesBeneath() {
        tap(at = 9_000)
        taps.uncovered(from = 1_000f, at = 10_000)
        assertTrue(second(after = 50))
        assertTrue(second(after = 699, x = 700f, y = 1_800f), "Any key can be the one that says so.")
        assertFalse(second(after = 300, y = 999f), "The first songs that were found were in sight over the keyboard.")
        assertFalse(second(after = 700))
        // A song over it is tapped. That is what counts from here on.
        taps.tapped(300f, 600f, 10_300)
        assertFalse(second(after = 400))
    }

    @Test
    fun aSecondTapBesideAndroidsPanelIsNotForWhatLiesBeneath() {
        tap(at = 4_000)
        taps.covered(5_000)
        // Tapped beside, it has closed after a quarter of a second.
        taps.came(10_250)
        assertTrue(second(after = 450))
        assertFalse(second(after = 550), "Whoever has swiped it away knows what was beneath.")
        taps.covered(20_000)
        taps.came(30_000)
        assertTrue(taps.isSecond(300f, 1_100f, 30_299))
        taps.kept(30_290)
        assertTrue(taps.isSecond(300f, 1_100f, 30_589), "The third of three.")
        assertFalse(taps.isSecond(300f, 1_100f, 30_590))
    }

    @Test
    fun whatIsTappedAwayInTheAppIsNoPanelOfAndroids() {
        // A question lay over the page, and Cancel was tapped in it.
        taps.covered(9_000)
        tap()
        taps.did(10_010)
        taps.came(10_050)
        assertTrue(second(after = 699))
        assertFalse(second(after = 300, y = 600f), "A tap somewhere else is meant.")
        // In half of the screen the app is beside another, and a tap in it is what gives it the keys.
        taps.covered(15_000)
        tap(at = 20_000)
        taps.came(20_010)
        assertFalse(second(after = 10_100))
    }

    @Test
    fun aMarkThatTurnsAsTheFingerIsLiftedTakesNothingBack() {
        // Two taps on Play. The second is lifted while it is Play still, and Music plays before the button hears of it.
        tap()
        assertFalse(taps.isOvertaken(10_004), "The first is one of its own.")
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        assertFalse(second(after = 160))
        tap(at = 10_160)
        assertFalse(taps.isOvertaken(10_161), "It would ask Music to play once more, and that does nothing.")
        taps.turned(SecondTap.Mark.Player, 10_162, toPause = true)
        assertTrue(taps.isOvertaken(10_164))
        // The mark for the next track was tapped after Play, and is another place.
        tap(at = 20_000)
        assertTrue(taps.turns(SecondTap.Mark.Player, 20_003))
        taps.tapped(500f, 1_100f, 20_160)
        taps.turned(SecondTap.Mark.Player, 20_162, toPause = true)
        assertFalse(taps.isOvertaken(20_164))
    }

    @Test
    fun aPageOfTheAppsIsNoPanelOfAndroids() {
        val list = 1
        val album = 2
        taps.came(5_000, list)
        // As Android 6 told it: the list gives up the keys, the album asks for its songs, and has the keys a moment later.
        tap()
        taps.opens()
        taps.covered(10_080, list)
        taps.did(10_085)
        taps.came(10_115, album)
        assertTrue(second(after = 450))
        assertTrue(second(after = 699))
        assertFalse(second(after = 700))
        assertFalse(second(after = 200, y = 600f), "A tap somewhere else is meant.")
        // Back leads to the list, and nothing was tapped for it in the app.
        taps.covered(20_000, album)
        taps.came(20_050, list)
        assertFalse(second(after = 10_100))
        // Android 6 can tell the two the other way round.
        taps.covered(22_000, list)
        taps.came(22_050, album)
        taps.came(24_000, list)
        taps.covered(24_030, album)
        assertFalse(second(after = 14_100))
        // And its panel over the list is one still.
        taps.covered(25_000, list)
        taps.came(30_000, list)
        assertTrue(taps.isSecond(300f, 1_100f, 30_299))
        assertFalse(taps.isSecond(300f, 1_100f, 30_300))
    }

    @Test
    fun whatIsDoneAtOnceDoesNotSayThatThePageIsThere() {
        tap()
        taps.opens()
        // The page that comes has asked for its list, and is still to be drawn.
        taps.did(10_010)
        assertTrue(second(after = 1_000), "It is on its way.")
        taps.came(11_100)
        assertTrue(second(after = 1_599))
        assertFalse(second(after = 1_600))
    }

    @Test
    fun aTapThatIsOnItsWayAsSomethingGoesByItselfIsNotForWhatComes() {
        // The bar at the foot of a phone's library has said for four seconds that a song plays next. Play is in its place again.
        taps.changed(left = 36f, top = 1_394f, right = 1_044f, bottom = 1_586f, at = 10_000)
        assertTrue(second(after = 0, x = 816f, y = 1_490f))
        assertTrue(second(after = 499, x = 816f, y = 1_490f))
        assertFalse(second(after = 500, x = 816f, y = 1_490f), "By then somebody can have waited for Play.")
        assertFalse(second(after = 100, x = 816f, y = 1_393f), "A song over the bar was there all along.")
        assertFalse(second(after = 100, x = 30f, y = 1_490f))
        // The finger was down already. The button hears of it after the words have gone.
        taps.tapped(816f, 1_490f, 19_990)
        assertFalse(taps.isOvertaken(19_995))
        taps.changed(left = 36f, top = 1_394f, right = 1_044f, bottom = 1_586f, at = 20_000)
        assertTrue(taps.isOvertaken(20_002))
        // Two things can change at once, and the one does not end the other.
        taps.changed(left = 0f, top = 0f, right = 100f, bottom = 100f, at = 20_100)
        assertTrue(taps.isSecond(816f, 1_490f, 20_200))
        assertTrue(taps.isSecond(50f, 50f, 20_599))
        assertFalse(taps.isSecond(816f, 1_490f, 20_500))
    }

    @Test
    fun twoTapsOnWhatHasJustChangedAreBothForWhatWasThere() {
        fun change(at: Long) = taps.changed(left = 36f, top = 1_394f, right = 1_044f, bottom = 1_586f, at = at)
        fun held(at: Long) = taps.isSecond(816f, 1_490f, at)
        change(at = 10_000)
        assertTrue(held(10_400))
        taps.kept(10_400)
        assertTrue(held(10_650), "A quarter of a second after the first, which was held back.")
        assertFalse(held(10_700))
        assertFalse(taps.isSecond(816f, 1_393f, 10_650), "Nothing else is held for that.")
        // The first came down in time, and was lifted when the half second was over.
        change(at = 20_000)
        assertTrue(held(20_490))
        taps.kept(20_560)
        assertTrue(held(20_700))
        // What changed long ago is not held anew by a second half somewhere else, nor is a mark that turned long ago.
        tap(at = 30_000)
        assertTrue(taps.turns(SecondTap.Mark.Player, 30_003))
        taps.turned(SecondTap.Mark.Player, 30_200)
        taps.changed(left = 0f, top = 0f, right = 100f, bottom = 100f, at = 50_000)
        assertTrue(taps.isSecond(50f, 50f, 50_100))
        taps.kept(50_140)
        assertFalse(held(50_200))
        assertFalse(taps.isSecond(300f, 1_100f, 50_200))
    }

    @Test
    fun whoeverHitsPauseAgainAndAgainGetsThrough() {
        // The music is too loud, and somebody hits Pause five times a second. Each finger is down for 40 ms.
        fun through(from: Long, x: Float = 300f, y: Float = 1_100f): Long {
            var at = from
            while (taps.isSecond(x, y, at)) {
                taps.kept(at + 40)
                at += 200
                assertTrue(at < from + 5_000, "None gets through.")
            }
            return at
        }
        // They opened the app for it, by its icon.
        taps.arrives(10_000)
        taps.came(10_100)
        assertEquals(11_250, through(from = 10_250))
        // The bar at the library's foot was tapped, and Now Playing has Pause where that was.
        tap(at = 20_000)
        taps.opens()
        taps.came(20_100)
        assertEquals(21_200, through(from = 20_200))
        // The words of a choice went from the bar by themselves, and Pause is there again.
        taps.tapped(300f, 100f, 25_000)
        taps.changed(left = 36f, top = 1_000f, right = 1_044f, bottom = 1_200f, at = 30_000)
        assertEquals(31_100, through(from = 30_100))
        // And Android's panel lay over it, and has closed.
        taps.covered(40_000)
        taps.came(45_000)
        assertEquals(45_900, through(from = 45_100))
    }

    @Test
    fun aMarkThatSomebodyElseHasTurnedTakesNoTapForAMoment() {
        // The phone rings, and two people reach for Pause. The other one's was first, so it is Play by now.
        taps.turned(SecondTap.Mark.Player, 10_000)
        tap(at = 10_200)
        assertFalse(taps.turns(SecondTap.Mark.Player, 10_203))
        assertTrue(second(after = 899), "Two taps on Pause, and the second would start the music.")
        assertFalse(second(after = 900))
        assertFalse(second(after = 300, y = 600f), "Only the mark takes none.")
        tap(at = 10_900)
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_903))
        // The others have nothing to do with it.
        taps.turned(SecondTap.Mark.Player, 20_000)
        tap(at = 20_100)
        assertTrue(taps.turns(SecondTap.Mark.Star, 20_103))
    }

    @Test
    fun theStarAndShuffleThatSomebodyElseHasTurnedTakeNoneEither() {
        for (mark in listOf(SecondTap.Mark.Star, SecondTap.Mark.Shuffle)) {
            taps.turned(mark, 30_000)
            tap(at = 30_496)
            assertFalse(taps.turns(mark, 30_499), "$mark")
            taps.turned(mark, 40_000)
            tap(at = 40_496)
            assertTrue(taps.turns(mark, 40_500), "$mark: by then somebody can have seen it.")
        }
    }

    @Test
    fun aMarkThatMovesByItselfIsTappedWhereItWasBefore() {
        // The next track's name takes a line more, and what stands under the picture goes up by it.
        taps.moved(72f, 216f, from = 1_041f..1_185f, to = 964f..1_108f, at = 10_000)
        assertTrue(taps.isSecond(100f, 968f, 10_100), "The finger was on its way to what stood over the mark.")
        assertFalse(taps.isSecond(100f, 1_060f, 10_100), "The mark was there before, and is there now.")
        assertFalse(taps.isSecond(300f, 968f, 10_100), "Beside it there is nothing of it.")
        assertFalse(taps.isSecond(100f, 968f, 10_500), "By then somebody can have seen it.")
        // The name after that has a line less, and it goes down again.
        taps.moved(72f, 216f, from = 964f..1_108f, to = 1_041f..1_185f, at = 20_000)
        assertTrue(taps.isSecond(100f, 1_150f, 20_100))
        assertFalse(taps.isSecond(100f, 1_060f, 20_100))
        // Or it goes further than it is high, as at the end of what was to be played.
        taps.moved(72f, 216f, from = 1_100f..1_244f, to = 1_320f..1_464f, at = 30_000)
        assertTrue(taps.isSecond(100f, 1_325f, 30_100))
        assertTrue(taps.isSecond(100f, 1_460f, 30_100))
        assertFalse(taps.isSecond(100f, 1_280f, 30_100), "Between the two places there is nothing of it.")
    }

    @Test
    fun whoeverWantsSilenceIsNotKeptWaiting() {
        // Somebody else has started the music, and it is loud.
        taps.turned(SecondTap.Mark.Player, 10_000, toPause = true)
        tap(at = 10_300)
        assertFalse(taps.turns(SecondTap.Mark.Player, 10_303), "The finger may have been on its way to Play.")
        assertFalse(second(after = 150))
        tap(at = 10_450)
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_453), "Whoever taps again means it.")
    }

    @Test
    fun aMarkThatTurnsBackAtOnceWasNeverSeenAsAnythingElse() {
        // Music stands still between two tracks. Whoever waited for the end of the first taps Pause as the next begins.
        taps.turned(SecondTap.Mark.Player, 10_000)
        taps.turned(SecondTap.Mark.Player, 10_200, toPause = true)
        tap(at = 10_300)
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_303))
        // For a second, as while the device is set to the next track's format, it can be seen.
        taps.turned(SecondTap.Mark.Player, 20_000)
        taps.turned(SecondTap.Mark.Player, 21_000, toPause = true)
        tap(at = 21_300)
        assertFalse(taps.turns(SecondTap.Mark.Player, 21_303))
    }

    @Test
    fun whatMusicDoesLateIsNotForAFingerThatComesBack() {
        tap()
        assertTrue(taps.turns(SecondTap.Mark.Player, 10_003))
        // Nothing seems to happen, and the way to the library is tapped, or the next track.
        taps.tapped(500f, 1_100f, 11_000)
        // The music begins, just before the finger is back at Play.
        taps.turned(SecondTap.Mark.Player, 13_000, toPause = true)
        tap(at = 13_100)
        assertFalse(taps.turns(SecondTap.Mark.Player, 13_103))
        // A tap here that turns it says by its place when another counts, and not by the mark.
        tap(at = 20_000)
        assertTrue(taps.turns(SecondTap.Mark.Player, 20_003))
        taps.turned(SecondTap.Mark.Player, 20_150)
        tap(at = 20_700)
        assertTrue(taps.turns(SecondTap.Mark.Player, 20_703))
    }

    @Test
    fun whereTheFingerWasIsToldForAsLongAsItIsAskedFor() {
        assertEquals(null, taps.height(since = 0), "Nothing was tapped yet.")
        tap()
        assertEquals(1_100f, taps.height(since = 10_000))
        assertEquals(null, taps.height(since = 10_001), "A key has chosen something since, or a screen reader.")
    }

    @Test
    fun whatIsKeptFromAPageIsAsWideAsAFinger() {
        assertEquals(48, SecondTap.NEAR)
        assertTrue(SecondTap.SEEN < SecondTap.SETTLES)
    }
}
