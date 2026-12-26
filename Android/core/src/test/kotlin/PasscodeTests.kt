// SPDX-License-Identifier: GPL-3.0-only
package org.ratecue.remote.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * The passcode by which Music at the Mac takes the helper for one of its remotes: the request, how
 * its answer is read, when the helper is asked how it stands, and what there is to show.
 */
class PasscodeTests {
    private val timer = FakeTimer()
    private val sent = ArrayList<PasscodeWatch.Asking>()
    private var changes = 0
    private var taken = 0
    private val watch = PasscodeWatch(timer, { sent.add(it) }, { changes += 1 }, { taken += 1 })
    private val screen = Any()

    private fun reply(fields: String) =
        assertIs<Incoming.Reply>(Messages.read("""{"id":47,"ok":true,"musicPairing":{$fields}}"""))

    private fun waits(digits: String = "4821", seconds: Int = 300) =
        Outcome.Done(reply(""""open":true,"added":false,"passcode":"$digits","name":"RateCue Remote","seconds":$seconds"""))

    private val added = Outcome.Done(reply(""""open":false,"added":true"""))
    private val nothing = Outcome.Done(reply(""""open":false,"added":false"""))

    /** Connected and in sight, with the digits on the screen. */
    private fun begun() {
        watch.seen(screen)
        watch.connected()
        watch.begin()
        watch.answered(sent.last(), waits())
    }

    private fun asked() = sent.map { it.open }

    @Test
    fun anAnswerToAnOlderAskingIsDropped() {
        begun()
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        // Out of sight and back before the answer has come: the helper is asked anew.
        watch.unseen(screen)
        watch.seen(screen)
        assertEquals(listOf(true, null, null), asked())
        watch.answered(sent[1], added)
        assertEquals(0, taken)
        watch.answered(sent[2], added)
        assertEquals(1, taken)
    }

    // MARK: The messages

    @Test
    fun theRequestSaysWhetherToOpenOrToCloseAndOtherwiseChangesNothing() {
        assertEquals("""{"id":46,"type":"musicPairing"}""", Request.MusicPairing().text(46))
        assertEquals("""{"id":47,"type":"musicPairing","open":true}""", Request.MusicPairing(open = true).text(47))
        assertEquals("""{"id":48,"type":"musicPairing","open":false}""", Request.MusicPairing(open = false).text(48))
    }

    @Test
    fun theAnswerIsReadAndOneThatWaitsForDigitsItDoesNotSayIsNone() {
        assertEquals(Passcode(open = true, digits = "0042", name = "RateCue Remote", seconds = 12), waits("0042", 12).reply.passcode)
        assertEquals(Passcode(open = false, added = true), added.reply.passcode)
        assertEquals(Passcode(open = false), reply(""""open":false""").passcode)
        assertEquals(Passcode(open = true, digits = "4821"), reply(""""open":true,"passcode":" 4821 ","name":" ","seconds":"soon"""").passcode)
        assertNull(reply(""""open":true,"added":false""").passcode)
        assertNull(reply(""""open":true,"passcode":4821""").passcode, "Digits are text, since the first may be a zero.")
        assertNull(reply(""""added":true""").passcode)
        assertNull(assertIs<Incoming.Reply>(Messages.read("""{"id":47,"ok":true}""")).passcode)
    }

    // MARK: The digits on the screen

    @Test
    fun theDigitsAreShownAndTheHelperIsAskedUntilMusicHasTakenIt() {
        watch.seen(screen)
        watch.connected()
        assertEquals(PasscodeWatch.Shown.None, watch.shown)
        timer.pass(60_000)
        assertEquals(0, sent.size)

        watch.begin()
        assertEquals(PasscodeWatch.Shown.Asked, watch.shown)
        // A second tap asks for nothing more.
        watch.begin()
        assertEquals(listOf<Boolean?>(true), asked())
        watch.answered(sent[0], waits())
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 5), watch.shown)
        assertTrue(watch.underWay)
        timer.pass(PasscodeWatch.ASKS_AGAIN - 1)
        assertEquals(1, sent.size)
        timer.pass(1)
        assertEquals(listOf(true, null), asked())

        // The minutes are rounded up, and the screen is told when they change and not at each answer.
        val before = changes
        watch.answered(sent[1], waits(seconds = 298))
        assertEquals(before, changes)
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        watch.answered(sent[2], waits(seconds = 240))
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 4), watch.shown)
        assertEquals(before + 1, changes)
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        watch.answered(sent[3], waits(seconds = 0))
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 1), watch.shown)

        timer.pass(PasscodeWatch.ASKS_AGAIN)
        assertEquals(0, taken)
        watch.answered(sent[4], added)
        assertEquals(1, taken)
        assertEquals(PasscodeWatch.Shown.None, watch.shown)
        assertFalse(watch.underWay)
        timer.pass(60_000)
        assertEquals(5, sent.size)
    }

    @Test
    fun whileTheScreenIsDarkNothingIsAskedAndTheDigitsAreThereWhenItIsTakenUpAgain() {
        begun()
        watch.unseen(screen)
        timer.pass(90_000)
        assertEquals(1, sent.size)
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 5), watch.shown)
        // They were typed meanwhile, and that is known at once.
        watch.seen(screen)
        assertEquals(listOf(true, null), asked())
        watch.answered(sent[1], added)
        assertEquals(1, taken)

        // An answer that comes while it is dark is taken too, and begins no asking.
        watch.begin()
        watch.unseen(screen)
        watch.answered(sent[2], waits("0007"))
        timer.pass(60_000)
        assertEquals(3, sent.size)
        assertEquals(PasscodeWatch.Shown.Digits("0007", "RateCue Remote", 5), watch.shown)
    }

    @Test
    fun toPutTheListAwayEndsNothingAndTheDigitsAreThereWhenItIsOpenedAgain() {
        begun()
        watch.putAway()
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 5), watch.shown)
        // The helper is asked on, so that it is known when they were typed.
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        assertEquals(listOf(true, null), asked())
        watch.answered(sent[1], added)
        assertEquals(1, taken)
        assertEquals(PasscodeWatch.Shown.None, watch.shown)

        // The same while they are still to come.
        watch.begin()
        watch.putAway()
        assertEquals(PasscodeWatch.Shown.Asked, watch.shown)
        watch.answered(sent[2], waits("0007"))
        assertEquals(PasscodeWatch.Shown.Digits("0007", "RateCue Remote", 5), watch.shown)

        // Why there are none has been read by then, and the button is back.
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        watch.answered(sent[3], nothing)
        assertEquals(PasscodeWatch.Shown.RanOut, watch.shown)
        watch.putAway()
        assertEquals(PasscodeWatch.Shown.None, watch.shown)
        watch.begin()
        watch.answered(sent[4], Outcome.Lost(connected = true))
        assertIs<PasscodeWatch.Shown.Failed>(watch.shown)
        watch.putAway()
        assertEquals(PasscodeWatch.Shown.None, watch.shown)

        // The helper was never told to wait no more.
        timer.pass(60_000)
        assertEquals(listOf(true, null, true, null, true), asked())
    }

    @Test
    fun digitsThatNobodyTypedInTimeRunOutAndOthersCanBeAskedFor() {
        begun()
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        watch.answered(sent[1], nothing)
        assertEquals(PasscodeWatch.Shown.RanOut, watch.shown)
        timer.pass(60_000)
        assertEquals(2, sent.size)
        watch.begin()
        watch.answered(sent[2], waits("1906"))
        assertEquals(PasscodeWatch.Shown.Digits("1906", "RateCue Remote", 5), watch.shown)
        assertEquals(0, taken)
    }

    @Test
    fun aLostConnectionLeavesTheDigitsAndTheHelperIsAskedAfterTheNextHello() {
        begun()
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        watch.lost()
        watch.answered(sent[1], Outcome.Lost(connected = false))
        assertEquals(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 5), watch.shown)
        timer.pass(60_000)
        assertEquals(2, sent.size)
        watch.connected()
        assertEquals(3, sent.size)
        // One answer that does not come changes nothing either.
        watch.answered(sent[2], Outcome.Lost(connected = true))
        timer.pass(PasscodeWatch.ASKS_AGAIN)
        assertEquals(listOf(true, null, null, null), asked())

        // Another helper knows nothing of them.
        watch.forget()
        assertEquals(PasscodeWatch.Shown.None, watch.shown)
        watch.connected()
        timer.pass(60_000)
        assertEquals(4, sent.size)
    }

    @Test
    fun whereThereAreNoDigitsItIsSaidWhy() {
        watch.seen(screen)
        watch.connected()
        fun ended(outcome: Outcome): PasscodeWatch.Shown {
            watch.begin()
            watch.answered(sent.last(), outcome)
            return watch.shown
        }
        assertEquals(
            PasscodeWatch.Shown.Failed("The helper could not make itself known to Music."),
            ended(Outcome.Refused(RemoteError(Errors.UP_NEXT_UNAVAILABLE, "The helper could not make itself known to Music. "))),
        )
        assertEquals(PasscodeWatch.Shown.Failed("The helper did not answer."), ended(Outcome.Lost(connected = true)))
        assertEquals(PasscodeWatch.Shown.Failed(Says.NO_PASSCODE), ended(Outcome.Done(reply(""""open":true"""))))
        assertEquals(PasscodeWatch.Shown.Failed(Says.NO_PASSCODE), ended(Outcome.Refused(RemoteError(Errors.BAD_REQUEST, " "))))
        // With no connection the line at the top of the screen says so.
        assertEquals(PasscodeWatch.Shown.None, ended(Outcome.Lost(connected = false)))
        watch.begin()
        watch.lost()
        assertEquals(PasscodeWatch.Shown.None, watch.shown)
        timer.pass(60_000)
        assertTrue(asked().all { it == true })
    }

    // MARK: What stands in the list's place

    @Test
    fun theOpenedListHasTheDigitsAndWhereTheyAreTyped() {
        val refused = "Music at the Mac does not know the helper as a remote yet."
        fun instead(passcode: PasscodeWatch.Shown?) = UpNextPage.instead(null, refused, passcode = passcode)
        assertEquals(UpNextInstead(refused), instead(null))
        assertEquals(UpNextInstead(Says.MUSIC_DOES_NOT_KNOW, offer = "Show the passcode"), instead(PasscodeWatch.Shown.None))
        assertEquals(UpNextInstead("Asking the helper…"), instead(PasscodeWatch.Shown.Asked))
        assertEquals(
            UpNextInstead(
                "In Music on the Mac, select RateCue Remote below Devices in the sidebar, and type this passcode:",
                digits = "4821",
                after = "Do not press Return or Enter, which can make Music quit. Click OK there instead. The passcode counts for 5 minutes more.",
            ),
            instead(PasscodeWatch.Shown.Digits("4821", "RateCue Remote", 5)),
        )
        assertEquals(UpNextInstead(Says.PASSCODE_RAN_OUT, offer = "Show another passcode"), instead(PasscodeWatch.Shown.RanOut))
        assertEquals(UpNextInstead("It would not.", offer = "Show the passcode"), instead(PasscodeWatch.Shown.Failed("It would not.")))
        // A list that is there is shown, whatever else goes on.
        assertNull(UpNextPage.instead(UpNextListing(listOf(UpNextLine("Two"))), null, passcode = PasscodeWatch.Shown.Asked))

        assertTrue(Says.onceTyped(1).endsWith("The passcode counts for a minute more."))
        // Return is spoken of whether the helper says how long they count or not, and first.
        assertEquals("Do not press Return or Enter, which can make Music quit. Click OK there instead.", Says.onceTyped(null))
        for (minutes in listOf(null, 1, 2, 5)) assertTrue(Says.onceTyped(minutes).startsWith("Do not press Return or Enter"))
        assertTrue(Says.typeIt(null).startsWith("In Music on the Mac, select the remote below Devices"))
        assertEquals("not set up yet", Says.comes(null, refused, notPaired = true))
        assertEquals("this track again", Says.comes(null, refused, MusicRepeat.One, notPaired = true))
        assertEquals("Two", Says.comes(UpNextListing(listOf(UpNextLine("Two"))), null, notPaired = true))
    }
}
