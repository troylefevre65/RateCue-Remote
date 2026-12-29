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
    fun whatIsKeptFromAPageIsAsWideAsAFinger() {
        assertEquals(48, SecondTap.NEAR)
        assertTrue(SecondTap.SEEN < SecondTap.SETTLES)
    }
}
