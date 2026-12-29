// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// What `Protocol/rules/second-tap.json` does not have, since only Apple's devices are told of it: a tap is told as the finger comes down
/// there, and has its lifting told after what it did. The place and the times are made up: a finger comes down at 100 by 400, at 10,000 ms.
@MainActor @Suite struct SecondTapTests {
    private let taps = SecondTap()

    private func comesDown() { taps.tapped(x: 100, y: 400, at: 10_000) }
    private func lifted(at now: Int) { taps.lifted(x: 100, y: 400, at: now) }

    /// Whether another one at the same place, that long after the first came down, is its second half.
    private func second(after: Int) -> Bool { taps.isSecond(x: 100, y: 400, at: 10_000 + after) }

    @Test func theTimeRunsFromTheLiftingWhicheverIsToldFirst() {
        comesDown()
        taps.did(at: 10_095)
        lifted(at: 10_090)
        #expect(second(after: 789))
        #expect(!second(after: 790))
        comesDown()
        lifted(at: 10_090)
        taps.did(at: 10_095)
        #expect(second(after: 789))
        #expect(!second(after: 790))
    }

    @Test func aTapThatHasDoneNothingIsStillThatOnceItIsLifted() {
        comesDown()
        lifted(at: 10_090)
        #expect(!second(after: 200))
    }

    @Test func aPageThatIsWaitedForIsNotWaitedForLongerThanItsTime() {
        comesDown()
        taps.opens()
        lifted(at: 10_090)
        #expect(second(after: 1_999))
        #expect(!second(after: 2_000))
        // It comes, and has its half second.
        taps.came(at: 11_800)
        #expect(second(after: 2_299))
        #expect(!second(after: 2_300))
    }

    @Test func aMenuThatIsThereAtTheNextTapCameOfTheLastOne() {
        comesDown()
        lifted(at: 10_090)
        taps.differs()
        #expect(second(after: 789))
        #expect(!second(after: 790))
        // What the screen knows of itself is told with its time, and stands.
        comesDown()
        lifted(at: 10_090)
        taps.did(at: 10_600)
        taps.differs()
        #expect(second(after: 1_099))
        #expect(!second(after: 1_100))
    }

    @Test func whoeverHasGoneOnToSomethingElseClicksOnThat() {
        comesDown()
        taps.did(at: 10_010)
        taps.forget()
        #expect(!second(after: 200))
        // What comes of it after that is of no tap any more.
        taps.did(at: 10_100)
        taps.differs()
        #expect(!second(after: 200))
    }

    @Test func aFingerThatSlidesALittleIsAtThePlaceWhereItWasLifted() {
        comesDown()
        taps.lifted(x: 130, y: 400, at: 10_090)
        taps.did(at: 10_095)
        #expect(taps.isSecond(x: 170, y: 400, at: 10_450))
        #expect(!taps.isSecond(x: 80, y: 400, at: 10_450))
    }

    // MARK: A mark that turns into its opposite

    /// Play or Pause is tapped at 10,000 ms, and lifted at 10,090.
    private func tapsPlayer() {
        comesDown()
        lifted(at: 10_090)
        #expect(taps.turns(.player, at: 10_110))
    }

    @Test func playTappedTwiceDoesNotPauseWhatItHasStarted() {
        tapsPlayer()
        #expect(!second(after: 200), "It is still Play, and asks for the same once more.")
        taps.turned(.player, toPause: true, at: 10_250)
        #expect(second(after: 789))
        #expect(!second(after: 790))
        #expect(!taps.isSecond(x: 220, y: 400, at: 10_450), "The mark for the next track.")
    }

    @Test func theTimeOfAMarkRunsFromTheLiftingWhicheverIsToldFirst() {
        comesDown()
        #expect(taps.turns(.player, at: 10_020))
        lifted(at: 10_090)
        taps.turned(.player, toPause: true, at: 10_250)
        #expect(second(after: 789))
        #expect(!second(after: 790))
    }

    @Test func aMarkThatTakesItsTimeIsThereForHalfASecondFirst() {
        tapsPlayer()
        // Music can need seconds for a song that comes from the web, and somebody taps again since nothing seemed to happen.
        taps.turned(.player, toPause: true, at: 13_000)
        #expect(second(after: 3_499))
        #expect(!second(after: 3_500))
    }

    @Test func whoeverTapsPauseAgainAndAgainIsNotHeldBack() {
        tapsPlayer()
        taps.turned(.player, toPause: true, at: 10_300)
        // The music is louder than was thought. The first of them is held back, and none after that.
        #expect(second(after: 700))
        taps.kept(at: 10_780)
        #expect(!second(after: 850))
        // It is paused by that one. The rest of them have it stay so for as long as they come.
        taps.tapped(x: 100, y: 400, at: 10_860)
        taps.lifted(x: 100, y: 400, at: 10_900)
        #expect(taps.turns(.player, at: 10_920))
        taps.turned(.player, at: 11_050)
        for after in [1_100, 1_350, 1_600, 1_850] {
            #expect(second(after: after), "The one after \(after) ms")
            taps.kept(at: 10_000 + after + 40)
        }
        #expect(!second(after: 2_200))
    }

    @Test func aFingerThatCameDownBeforeTheMarkTurnedIsOneToo() {
        tapsPlayer()
        #expect(!second(after: 180))
        taps.tapped(x: 104, y: 400, at: 10_180)
        taps.turned(.player, toPause: true, at: 10_200)
        taps.lifted(x: 104, y: 400, at: 10_260)
        #expect(!taps.turns(.player, at: 10_280), "It is lifted from a mark that is Pause by now.")
        #expect(second(after: 959))
        #expect(!second(after: 960))
        // Once. What asks for it without a finger, as a key does, is meant.
        #expect(taps.turns(.player, at: 10_290))
    }

    @Test func theMarkCanTurnBetweenTheLiftingOfTheSecondAndWhatItDoes() {
        tapsPlayer()
        taps.tapped(x: 104, y: 400, at: 10_180)
        taps.lifted(x: 104, y: 400, at: 10_240)
        taps.turned(.player, toPause: true, at: 10_250)
        #expect(!taps.turns(.player, at: 10_260))
    }

    @Test func aSecondThatWasDoneBeforeTheMarkTurnedHasAskedForTheSame() {
        tapsPlayer()
        taps.tapped(x: 104, y: 400, at: 10_180)
        taps.lifted(x: 104, y: 400, at: 10_240)
        #expect(taps.turns(.player, at: 10_260))
        taps.turned(.player, toPause: true, at: 10_300)
        #expect(second(after: 939))
        #expect(!second(after: 940))
        #expect(taps.turns(.player, at: 10_950))
    }

    @Test func aMarkThatTurnedUnderAFingerWhichDidNothingIsNoReasonLater() {
        tapsPlayer()
        taps.tapped(x: 104, y: 400, at: 10_180)
        taps.turned(.player, toPause: true, at: 10_200)
        taps.lifted(x: 130, y: 420, at: 10_260)
        #expect(taps.turns(.star, at: 10_280), "It is another mark.")
        // It was lifted beside the mark. A key of an iPad's keyboard pauses, a moment later.
        #expect(taps.turns(.player, at: 10_560))
    }

    @Test func aMarkThatTurnsKeepsNothingFromWhatWasTappedAfterIt() {
        tapsPlayer()
        // The next track was asked for as well, and is asked for once more.
        taps.tapped(x: 220, y: 400, at: 10_150)
        taps.turned(.player, toPause: true, at: 10_200)
        #expect(!taps.isSecond(x: 220, y: 400, at: 10_300))
        // It has turned by somebody else's doing long after, and nothing was tapped for it.
        taps.turned(.player, at: 60_000)
        #expect(!taps.isSecond(x: 220, y: 400, at: 60_100))
    }

    @Test func aMarkTurnsOnceForATap() {
        tapsPlayer()
        taps.turned(.player, toPause: true, at: 10_250)
        // No other finger came. What asks for it without one, as a key does, is meant, however soon.
        #expect(taps.turns(.player, at: 10_300))
        taps.turned(.player, at: 10_400)
        // Somebody lets it play on at the Mac, long after.
        taps.turned(.player, toPause: true, at: 60_000)
        #expect(!second(after: 50_100))
    }

    @Test func aTapOfItsOwnTakesNothingOverFromTheOneBefore() {
        tapsPlayer()
        taps.tapped(x: 104, y: 400, at: 10_180)
        taps.turned(.player, toPause: true, at: 10_200)
        // That finger slid off the mark. The next finds it elsewhere.
        taps.tapped(x: 600, y: 90, at: 10_300)
        #expect(taps.turns(.player, at: 10_360))
        // Of three taps on Play the third is let through. Of three on "...", which has a menu come, it is not.
        tapsPlayer()
        taps.turned(.player, toPause: true, at: 10_250)
        taps.tapped(x: 360, y: 90, at: 11_000)
        taps.lifted(x: 360, y: 90, at: 11_060)
        taps.differs()
        #expect(taps.isSecond(x: 360, y: 90, at: 11_700))
        taps.kept(at: 11_750)
        #expect(taps.isSecond(x: 360, y: 90, at: 12_000))
    }

    @Test func oneMarkIsNotTakenForAnother() {
        comesDown()
        lifted(at: 10_090)
        #expect(taps.turns(.star, at: 10_110))
        // The track ends meanwhile, and Music stops.
        taps.turned(.player, at: 10_150)
        #expect(!second(after: 200))
        taps.turned(.star, at: 10_400)
        #expect(second(after: 899))
        #expect(!second(after: 900))
    }

    @Test func aMarkIsForgottenWithItsTap() {
        // An Apple TV has one place for every click. Play was clicked, and then the focus went on to the mark for the next track.
        tapsPlayer()
        taps.forget()
        taps.tapped(x: 100, y: 400, at: 10_400)
        taps.lifted(x: 100, y: 400, at: 10_410)
        taps.turned(.player, toPause: true, at: 10_500)
        #expect(!second(after: 700), "Two of those are two.")
    }

    // MARK: What was tapped was not in the app

    @Test func aSecondTapOnTheKeyboardsSearchIsNotForWhatLiesBeneath() {
        taps.tapped(x: 100, y: 400, at: 9_000)
        taps.uncovered(from: 590, at: 10_000)
        #expect(taps.isSecond(x: 364, y: 768, at: 10_050))
        #expect(taps.isSecond(x: 20, y: 590, at: 10_699), "Any key can be the one that says so.")
        #expect(!taps.isSecond(x: 364, y: 589, at: 10_300), "The first songs that were found were in sight over the keyboard.")
        #expect(!taps.isSecond(x: 364, y: 768, at: 10_700))
        // A song over it is tapped. That is what counts from here on.
        taps.uncovered(from: 590, at: 20_000)
        taps.tapped(x: 100, y: 400, at: 20_300)
        #expect(!taps.isSecond(x: 100, y: 700, at: 20_400))
    }

    @Test func aKeyboardThatGoesInTwoStepsHadAllOfItsPlace() {
        // An iPad's leaves a bar at first.
        taps.uncovered(from: 843, at: 10_000)
        taps.uncovered(from: 1_111, at: 10_060)
        #expect(taps.isSecond(x: 754, y: 1_000, at: 10_759))
        #expect(!taps.isSecond(x: 754, y: 1_000, at: 10_760))
        #expect(!taps.isSecond(x: 754, y: 842, at: 10_300))
        // The bar alone, long after.
        taps.uncovered(from: 1_111, at: 20_000)
        #expect(!taps.isSecond(x: 754, y: 1_000, at: 20_300))
        #expect(taps.isSecond(x: 754, y: 1_128, at: 20_300))
    }

    @Test func aSecondTapBesideControlCenterIsNotForWhatLiesBeneath() {
        taps.tapped(x: 100, y: 400, at: 4_000)
        taps.covered(at: 5_000)
        // Tapped beside, it has gone after a quarter of a second.
        taps.came(at: 10_250)
        #expect(second(after: 450))
        #expect(!second(after: 550), "Whoever has swiped it away knows what was beneath.")
        taps.covered(at: 20_000)
        taps.came(at: 30_000)
        #expect(second(after: 20_299))
        taps.kept(at: 30_290)
        #expect(second(after: 20_589), "The third of three.")
        #expect(!second(after: 20_590))
    }

    @Test func aPageThatWasTappedAwayInTheAppHasItsOwnTime() {
        taps.covered(at: 9_000)
        comesDown()
        taps.did(at: 10_010)
        taps.came(at: 10_050)
        #expect(second(after: 699))
        #expect(!taps.isSecond(x: 100, y: 600, at: 10_300), "A tap somewhere else is meant.")
    }

    @Test func aSecondTapOnTheAppsIconDoesNothingInTheApp() {
        taps.arrives(at: 10_000)
        #expect(second(after: 50), "The app can be told of a tap before it is the one in front.")
        taps.came(at: 10_200)
        #expect(second(after: 300))
        #expect(taps.isSecond(x: 20, y: 40, at: 10_699), "Where the icon was is not known.")
        #expect(!second(after: 700), "The app was there for half a second.")
        // One that is there at once has the same time as anything else.
        taps.arrives(at: 20_000)
        taps.came(at: 20_050)
        #expect(second(after: 10_699))
        #expect(!second(after: 10_700))
    }

    @Test func oneMoreAfterATapThatCameWithTheAppBelongsToIt() {
        taps.arrives(at: 10_000)
        taps.came(at: 10_200)
        #expect(second(after: 650))
        taps.kept(at: 10_690)
        #expect(second(after: 989))
        #expect(!second(after: 990))
        // From here on it goes by what was tapped in the app.
        taps.tapped(x: 100, y: 400, at: 11_000)
        #expect(!second(after: 1_100))
        taps.did(at: 11_010)
        #expect(second(after: 1_400))
    }

    @Test func anAppThatDoesNotComeInFrontAfterAllWaitsForNothingLonger() {
        taps.arrives(at: 10_000)
        #expect(second(after: 1_999))
        #expect(!second(after: 2_000))
        // What comes a minute later has nothing to do with it.
        taps.came(at: 70_000)
        #expect(!second(after: 60_100))
    }

    @Test func whatWasTappedBeforeTheAppWentIsForgotten() {
        comesDown()
        taps.opens()
        taps.arrives(at: 10_400)
        taps.came(at: 10_500)
        #expect(second(after: 1_099))
        #expect(!second(after: 1_100), "The page that the tap had opened is no reason any more.")
    }

    @Test func aPageThatNeverCameIsForgottenWithItsTap() {
        comesDown()
        taps.opens()
        // The app went before the page was there, and came back without it.
        taps.arrives(at: 11_000)
        taps.came(at: 11_050)
        // What is put away long after is Control Center.
        taps.covered(at: 20_000)
        taps.came(at: 30_000)
        #expect(second(after: 20_299))
        #expect(!second(after: 20_300))
    }

    @Test func whoeverHasMovedSomethingInItHasSeenTheApp() {
        taps.arrives(at: 10_000)
        taps.came(at: 10_200)
        taps.forget()
        #expect(!second(after: 300))
    }

    // MARK: What changes with no tap

    /// The words about a choice have gone from this place at 10,000 ms, and the mark that pauses the music is there.
    private func wordsGo() { taps.changed(across: 60...340, down: 370...430, at: 10_000) }

    @Test func aTapThatWasHeldWhereSomethingHasChangedHoldsTheOneRightAfterIt() {
        taps.tapped(x: 300, y: 100, at: 9_000)
        wordsGo()
        #expect(second(after: 400))
        taps.kept(at: 10_400)
        #expect(second(after: 699))
        #expect(!second(after: 700))
    }

    @Test func aTapThatCameJustBeforeAChangeHoldsNothingMore() {
        comesDown()
        lifted(at: 10_090)
        taps.changed(across: 60...340, down: 370...430, at: 10_200)
        #expect(second(after: 699))
        #expect(!second(after: 700))
    }

    @Test func whoeverHasMovedTheListHasSeenWhatIsThere() {
        wordsGo()
        taps.forget()
        #expect(!second(after: 100))
    }

    @Test func aMarkThatAKeyHasTurnedHoldsNothingBack() {
        #expect(taps.turns(.player, at: 10_000))
        taps.turned(.player, toPause: true, at: 10_200)
        #expect(taps.turns(.player, at: 10_300))
        // One that somebody else has turned is held once.
        taps.turned(.player, toPause: false, at: 11_000)
        taps.turned(.player, toPause: true, at: 12_000)
        #expect(!taps.turns(.player, at: 12_100))
        #expect(taps.turns(.player, at: 12_200))
    }

    @Test func aMarkThatHasTurnedByItselfHoldsNoOther() {
        taps.turned(.player, at: 10_000)
        comesDown()
        #expect(taps.turns(.star, at: 10_010))
        #expect(!taps.turns(.player, at: 10_020))
    }

    /// What a tap does is on the screen at once, or comes with its page. All else that changes does so by itself.
    @Test func whatChangesRightAfterATapHasComeOfIt() {
        #expect(!taps.isDoing(at: 10_000))
        comesDown()
        #expect(taps.isDoing(at: 10_149))
        #expect(!taps.isDoing(at: 10_150))
        lifted(at: 10_090)
        #expect(taps.isDoing(at: 10_239))
        #expect(!taps.isDoing(at: 10_240))
        comesDown()
        taps.opens()
        #expect(taps.isDoing(at: 11_999))
        #expect(!taps.isDoing(at: 12_000))
        taps.came(at: 10_800)
        #expect(!taps.isDoing(at: 10_801))
    }
}
