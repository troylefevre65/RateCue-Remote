// SPDX-License-Identifier: GPL-3.0-only
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// A device that does not have the playing track's format, and what there is to see of that without a tap.
@MainActor @Suite struct DeviceWatchTests {
    private let clock = HandClock()
    private let watch: DeviceWatch
    private let changes = Changes()

    private final class Changes { var count = 0 }

    init() {
        watch = DeviceWatch(clock: clock) { [changes] in changes.count += 1 }
        watch.inSight = true
    }

    private static let words = "Device is at 44.1 kHz / 16-bit; track is 96 kHz / 24-bit"
    private static let otherWords = "Device is at 44.1 kHz / 16-bit; track is 48 kHz / 24-bit"
    private static let meantWords = "Device is at 44.1 kHz / 24-bit, with room for Music's changes of level; track is 44.1 kHz / 16-bit"
    private static let same = state(.matches, "Device matches the track format")
    private static let differs = state(.differs, words)
    private static let differsOtherwise = state(.differs, otherWords)
    private static let meant = state(.onPurpose, meantWords)
    /// Music pauses, and RateCue has no format to hold against the device's.
    private static let paused = state(nil, player: .paused)
    /// What a helper sends that finds no RateCue. One up to 0.3.15 did so for one look now and then, while it ran.
    private static let without = RemoteState(music: .init(running: true, player: .playing), notices: [Notices.rateCueNotRunning])

    private static let mark = DeviceWatch.Shown(mark: .differs)
    private static let notice = DeviceWatch.Shown(mark: .differs, notice: words)

    /// A device at 44.1 kHz and 16 bits, and what RateCue says of it.
    private static func state(_ match: DeviceMatch?, _ text: String? = nil, player: Player = .playing, switching: Bool = true) -> RemoteState {
        RemoteState(
            music: .init(running: true, player: player), device: .init(rateHz: 44_100, bitDepth: 16, switching: switching, match: match, matchText: text)
        )
    }

    // MARK: When there is something to see

    @Test func aDifferenceIsSeenOnceItHasStoodForFiveSeconds() {
        watch.ways.differs = .stays
        watch.state(Self.same)
        clock.pass(60_000)
        #expect(watch.shown == nil)
        #expect(clock.waiting == 0)

        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits - 1)
        #expect(watch.shown == nil)
        #expect(changes.count == 0)
        // No state comes because the time is up. The screen is told.
        clock.pass(1)
        #expect(watch.shown == Self.notice)
        #expect(changes.count == 1)
        #expect(clock.waiting == 0)

        // It stays for as long as it is so, and is gone with the state that has it otherwise.
        clock.pass(600_000)
        #expect(watch.shown == Self.notice)
        watch.state(Self.same)
        #expect(watch.shown == nil)
        #expect(changes.count == 1)
    }

    @Test func aDeviceThatIsBehindForAMomentAtAChangeOfTrackIsNotSpokenOf() {
        for track in 1...5 {
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits - 1)
            #expect(watch.shown == nil, "track \(track)")
            watch.state(Self.same)
            clock.pass(200)
        }
        clock.pass(600_000)
        #expect(watch.shown == nil)
        #expect(changes.count == 0)
        #expect(clock.waiting == 0)
    }

    @Test func aPauseAndALostConnectionHaveItBeginAnew() {
        for between in [Self.paused, Self.state(.differs, Self.words, player: .paused), Self.without, nil] {
            watch.state(Self.differs)
            clock.pass(4_000)
            watch.state(between)
            clock.pass(4_000)
            #expect(watch.shown == nil)
            watch.state(Self.differs)
            clock.pass(4_000)
            #expect(watch.shown == nil)
            clock.pass(1_000)
            #expect(watch.shown == Self.notice)
            // What is to be seen goes at once too, and has to stand anew.
            watch.state(between)
            #expect(watch.shown == nil)
        }
        #expect(changes.count == 4)
        #expect(clock.waiting == 0)
    }

    @Test func whatRateCueDoesNotSayAndWhatTheListenerChoseIsNoFault() {
        watch.ways = .init(differs: .stays, onPurpose: .stays)
        // RateCue is not set to switch the device, or it has no words for it.
        for quiet in [Self.state(.differs, Self.words, switching: false), Self.state(nil, Self.words), Self.state(.differs), Self.state(nil)] {
            watch.state(quiet)
            clock.pass(600_000)
            #expect(watch.shown == nil)
        }
        #expect(changes.count == 0)
        #expect(clock.waiting == 0)
    }

    // MARK: What the listener chose

    @Test func eachWayHasItsPartsAndEachWordItsWay() {
        for (state, word, text) in [(Self.differs, DeviceMatch.differs, Self.words), (Self.meant, .onPurpose, Self.meantWords)] {
            for way in DeviceWay.allCases {
                // The other word's way has no part in it.
                let other: DeviceWay = way == .nothing ? .stays : .nothing
                watch.ways = word == .differs ? .init(differs: way, onPurpose: other) : .init(differs: other, onPurpose: way)
                watch.state(nil)
                watch.state(state)
                clock.pass(DeviceWatch.waits)
                #expect(watch.shown?.mark == (way == .nothing ? nil : word), "\(word) \(way)")
                #expect(watch.shown?.notice == (way == .stays || way == .passes ? text : nil), "\(word) \(way)")
                clock.pass(DeviceWatch.lasts)
                #expect(watch.shown?.mark == (way == .nothing ? nil : word), "\(word) \(way), after a while")
                #expect(watch.shown?.notice == (way == .stays ? text : nil), "\(word) \(way), after a while")
                #expect(clock.waiting == 0)
            }
        }
    }

    @Test func atFirstADifferenceIsSaidForAWhileAndWhatRateCueMeansHasAMark() {
        #expect(watch.ways == .init(differs: .passes, onPurpose: .mark))
        // The app keeps them by these names, and so do the examples.
        #expect(DeviceWay.allCases.map(\.rawValue) == ["stays", "passes", "mark", "nothing"])
    }

    @Test func aChoiceMadeAnewIsShownAnew() {
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits + DeviceWatch.lasts)
        #expect(watch.shown == Self.mark)
        watch.ways.differs = .stays
        #expect(watch.shown == Self.notice)
        watch.putAway()
        #expect(watch.shown == Self.mark)
        watch.ways.differs = .nothing
        #expect(watch.shown == nil)
        // It has stood for long, so nobody waits for it, and it has its whole time.
        watch.ways.differs = .passes
        #expect(watch.shown == Self.notice)
        clock.pass(DeviceWatch.lasts - 1)
        #expect(watch.shown == Self.notice)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
    }

    // MARK: The two words

    @Test func fromTheOneWordToTheOtherIsFiveSeconds() {
        watch.ways.onPurpose = .stays
        watch.state(Self.meant)
        clock.pass(60_000)
        #expect(watch.shown == .init(mark: .onPurpose, notice: Self.meantWords))
        // The option for 24 bits was switched off at the Mac. What was to be seen goes at once.
        watch.state(Self.differs)
        #expect(watch.shown == nil)
        clock.pass(DeviceWatch.waits - 1)
        #expect(watch.shown == nil)
        clock.pass(1)
        #expect(watch.shown == Self.notice)
    }

    @Test func theMarkGoesByTheWordAndANoticeByTheWords() {
        watch.state(Self.differs)
        clock.pass(3_000)
        // The next track has another format, and the device does not have that either.
        watch.state(Self.differsOtherwise)
        clock.pass(1_999)
        #expect(watch.shown == nil)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
        clock.pass(2_999)
        #expect(watch.shown == Self.mark)
        clock.pass(1)
        #expect(watch.shown == .init(mark: .differs, notice: Self.otherWords))
        // A state comes for other reasons too. It has nobody wait longer, and nothing seen for longer.
        clock.pass(DeviceWatch.lasts - 1)
        watch.state(Self.differsOtherwise)
        #expect(watch.shown?.notice == Self.otherWords)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
    }

    @Test func aNoticeInSightTakesNewWordsAtOnceAndHasItsWholeTimeForThem() {
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits + 7_000)
        #expect(watch.shown == Self.notice)
        watch.state(Self.differsOtherwise)
        #expect(watch.shown?.notice == Self.otherWords)
        clock.pass(DeviceWatch.lasts - 1)
        #expect(watch.shown?.notice == Self.otherWords)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
    }

    // MARK: Words that went

    @Test func aNoticeThatPassesGoesAfterEightSecondsAndTheMarkStays() {
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits)
        #expect(watch.shown == Self.notice)
        clock.pass(DeviceWatch.lasts - 1)
        #expect(watch.shown == Self.notice)
        #expect(changes.count == 1)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
        #expect(changes.count == 2)
        #expect(clock.waiting == 0)
        clock.pass(600_000)
        watch.state(Self.differs)
        #expect(watch.shown == Self.mark)
    }

    @Test func aNoticeThatWasCutShortComesAgainForItsWholeTime() {
        for between in [Self.paused, Self.without, nil] {
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits + 3_000)
            #expect(watch.shown == Self.notice)
            // It did not go by itself, and has not had its time.
            watch.state(between)
            #expect(watch.shown == nil)
            clock.pass(1_000)
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits - 1)
            #expect(watch.shown == nil)
            clock.pass(1)
            #expect(watch.shown == Self.notice)
            clock.pass(DeviceWatch.lasts - 1)
            #expect(watch.shown == Self.notice)
            clock.pass(1)
            #expect(watch.shown == Self.mark)
            watch.state(Self.same)
        }
    }

    @Test func theListenerCanPutOneAway() {
        for way in [DeviceWay.stays, .passes] {
            watch.ways.differs = way
            watch.state(nil)
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits + 1_000)
            #expect(watch.shown == Self.notice)
            let before = changes.count
            watch.putAway()
            #expect(watch.shown == Self.mark)
            #expect(changes.count == before + 1)
            clock.pass(600_000)
            watch.state(Self.differs)
            #expect(watch.shown == Self.mark)
            // There is none to put away.
            watch.putAway()
            #expect(changes.count == before + 1)
            for between in [Self.paused, Self.without, nil] {
                watch.state(between)
                watch.state(Self.differs)
                clock.pass(600_000)
                #expect(watch.shown == Self.mark)
            }
            watch.forget()
        }
    }

    @Test func wordsThatWentAreNotSaidAgainUntilRateCueHasAnotherAnswer() {
        func isSaidAgain(after between: RemoteState?...) -> Bool {
            watch.forget()
            watch.state(nil)
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits)
            #expect(watch.shown == Self.notice)
            clock.pass(DeviceWatch.lasts)
            #expect(watch.shown == Self.mark)
            for state in between {
                watch.state(state)
                clock.pass(1_000)
            }
            watch.state(Self.differs)
            clock.pass(DeviceWatch.waits)
            #expect(watch.shown?.mark == .differs)
            return watch.shown?.notice != nil
        }
        // Another track with the same words, a pause, a look without RateCue, and a connection that was lost for a moment. RateCue has
        // given no other answer.
        #expect(!isSaidAgain(after: Self.differs))
        #expect(!isSaidAgain(after: Self.paused))
        #expect(!isSaidAgain(after: Self.without))
        #expect(!isSaidAgain(after: nil))
        #expect(!isSaidAgain(after: Self.state(nil), Self.paused, nil))
        #expect(!isSaidAgain(after: Self.state(.differs, Self.words, switching: false)))
        #expect(!isSaidAgain(after: Self.state(nil, "Words that go with a word this build does not know")))
        // Other words with the same answer, which were gone before a notice had them.
        #expect(!isSaidAgain(after: Self.differsOtherwise))
        // It has given one.
        #expect(isSaidAgain(after: Self.same))
        #expect(isSaidAgain(after: Self.meant))
        #expect(isSaidAgain(after: nil, Self.same, nil))
    }

    @Test func wordsThatWentAreSaidAgainOnceOthersWereOnShow() {
        for state in [Self.differs, Self.differsOtherwise, Self.differs] {
            watch.state(state)
            clock.pass(DeviceWatch.waits)
            #expect(watch.shown?.notice == state.device?.matchText)
            clock.pass(DeviceWatch.lasts)
            #expect(watch.shown == Self.mark)
        }
    }

    @Test func onceTheAppWasLeftTheyAre() {
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits + DeviceWatch.lasts)
        #expect(watch.shown == Self.mark)
        watch.state(nil)
        watch.forget()
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits)
        #expect(watch.shown == Self.notice)
    }

    // MARK: What the listener can see

    @Test func theTimeOfANoticeRunsOnlyWhileItIsInSight() {
        watch.state(Self.differs)
        clock.pass(DeviceWatch.waits + 3_000)
        watch.inSight = false
        clock.pass(600_000)
        #expect(clock.waiting == 0)
        // It was not in sight for its time, so it has all of it once more.
        watch.inSight = true
        #expect(watch.shown == Self.notice)
        clock.pass(DeviceWatch.lasts - 1)
        #expect(watch.shown == Self.notice)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
        // In sight to its end it is not there again.
        watch.inSight = false
        watch.inSight = true
        #expect(watch.shown == Self.mark)
    }

    @Test func oneThatNobodyCouldSeeComesWhenItCanBeSeen() {
        watch.inSight = false
        watch.state(Self.differs)
        clock.pass(600_000)
        #expect(watch.shown == Self.mark)
        watch.inSight = true
        #expect(watch.shown == Self.notice)
        clock.pass(1_000)
        // RateCue has new words for it while it is out of sight. Nobody has seen those.
        watch.inSight = false
        watch.state(Self.differsOtherwise)
        #expect(watch.shown == Self.mark)
        clock.pass(1_000)
        watch.inSight = true
        #expect(watch.shown == Self.mark)
        clock.pass(DeviceWatch.waits - 1_000)
        #expect(watch.shown?.notice == Self.otherWords)
        clock.pass(DeviceWatch.lasts - 1)
        #expect(watch.shown?.notice == Self.otherWords)
        clock.pass(1)
        #expect(watch.shown == Self.mark)
    }

    @Test func noNoticePassesByWhileTheWordsAreOpenBehindTheTap() {
        // They are open as it is to come, and as it is there. They have been read there, so none comes once they are closed.
        for opened in [1_000, DeviceWatch.waits + 1_000] {
            watch.forget()
            watch.state(nil)
            watch.state(Self.differs)
            clock.pass(opened)
            #expect((watch.shown == Self.notice) == (opened > DeviceWatch.waits))
            watch.isOpen = true
            clock.pass(DeviceWatch.waits)
            #expect(watch.shown == Self.mark)
            watch.isOpen = false
            clock.pass(600_000)
            #expect(watch.shown == Self.mark)
        }
        // They were closed again before the device had differed for long enough to be spoken of.
        watch.forget()
        watch.state(nil)
        watch.state(Self.differs)
        watch.isOpen = true
        clock.pass(1_000)
        watch.isOpen = false
        clock.pass(DeviceWatch.waits - 1_000)
        #expect(watch.shown == Self.notice)
    }

    @Test func behindALibraryNobodyReadsThem() {
        watch.isOpen = true
        watch.inSight = false
        watch.state(Self.differs)
        clock.pass(600_000)
        watch.isOpen = false
        watch.inSight = true
        #expect(watch.shown == Self.notice)
    }

    @Test func oneThatStaysDoesSoWithTheWordsOpen() {
        watch.ways.differs = .stays
        watch.isOpen = true
        watch.state(Self.differs)
        clock.pass(600_000)
        #expect(watch.shown == Self.notice)
    }

    // MARK: Behind the tap

    @Test func behindTheTapTheDevicesFormatIsSaidOnce() {
        #expect(DeviceWatch.behindTheTap(Self.same, noticed: false) == .init(format: "44.1 kHz / 16-bit", match: "Device matches the track format"))
        // RateCue's words for a difference have the format in them.
        #expect(DeviceWatch.behindTheTap(Self.differs, noticed: false) == .init(match: Self.words))
        // While they stand in plain view, the format stands here.
        #expect(DeviceWatch.behindTheTap(Self.differs, noticed: true) == .init(format: "44.1 kHz / 16-bit"))
        #expect(DeviceWatch.behindTheTap(Self.state(nil), noticed: false) == .init(format: "44.1 kHz / 16-bit"))
        #expect(DeviceWatch.behindTheTap(RemoteState(music: .init(running: true, player: .playing)), noticed: false) == nil)
    }

    // MARK: Where what plays is shown alone

    @Test func whereItIsShownAloneRateCuesWordsStandAtAnyTime() {
        func said(_ state: RemoteState, _ seen: DeviceWatch.Shown?) -> DeviceWatch.Said? { DeviceWatch.standingAlone(state, seen: seen) }
        #expect(said(Self.same, nil) == .init(match: "Device matches the track format"))
        // A device that differs may do so for a moment. Its format is no news, and stands there until then.
        #expect(said(Self.differs, nil) == .init(format: "44.1 kHz / 16-bit"))
        #expect(said(Self.differs, Self.mark) == .init(match: Self.words))
        #expect(said(Self.differs, Self.notice) == .init(match: Self.words))
        #expect(said(Self.meant, nil) == .init(format: "44.1 kHz / 16-bit"))
        #expect(said(Self.meant, .init(mark: .onPurpose)) == .init(match: Self.meantWords))
        // RateCue says nothing of it: in a pause, and one up to 0.11.0 at any time.
        #expect(said(Self.paused, nil) == .init(format: "44.1 kHz / 16-bit"))
        #expect(said(Self.state(nil, "Words that go with a word this build does not know"), nil) == .init(format: "44.1 kHz / 16-bit"))
        #expect(said(Self.without, nil) == nil)
    }
}
