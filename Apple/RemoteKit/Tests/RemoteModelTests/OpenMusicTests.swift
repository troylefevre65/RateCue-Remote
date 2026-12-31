// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The button that has the helper open Music, where Music is closed at the Mac.
@MainActor @Suite struct OpenMusicTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    @Test func itIsOfferedWhereMusicIsClosedAndTheHelperOpensIt() {
        #expect(!controller.canOpenMusic, "Without a connection nothing is known of Music.")
        remote.connect(.closed)
        #expect(!controller.canOpenMusic, "A helper built before the request does not say that it opens Music.")
        controller.openMusic()
        #expect(remote.asked("openMusic").isEmpty)
        remote.tell(.closedAndCanOpen)
        #expect(controller.canOpenMusic)
        remote.tell(Playing(canOpen: true))
        #expect(!controller.canOpenMusic, "Music is open.")
        controller.openMusic()
        #expect(remote.asked("openMusic").isEmpty)
        #expect(!controller.musicOpening)
        remote.tell(.closedAndCanOpen)
        remote.lose()
        #expect(!controller.canOpenMusic)
    }

    @Test func aTapAsksOnceAndTheStateSaysThatMusicIsOpen() {
        remote.connect(.closedAndCanOpen)
        #expect(!controller.musicOpening)
        let before = remote.told
        controller.openMusic()
        #expect(controller.musicOpening)
        #expect(remote.told > before)
        controller.openMusic()
        #expect(remote.asked("openMusic").count == 1, "A second tap opens nothing twice.")
        remote.answer("openMusic")
        #expect(controller.musicOpening, "The answer says only that macOS was asked.")
        controller.openMusic()
        #expect(remote.asked("openMusic").isEmpty)
        remote.tell(.closedAndCanOpen)
        #expect(controller.musicOpening, "Another look that finds Music closed ends nothing.")
        remote.tell(.unanswered)
        #expect(!controller.musicOpening, "Music is open, though it does not answer yet.")
        remote.pass(60_000)
        #expect(controller.said == nil)
        #expect(remote.asked("play").isEmpty && remote.asked("transport").isEmpty, "Nothing is played.")
    }

    @Test func theStateMayComeBeforeTheAnswer() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.tell(.nothing)
        #expect(!controller.musicOpening)
        remote.answer("openMusic")
        #expect(!controller.musicOpening)
        remote.tell(.closedAndCanOpen)
        remote.pass(60_000)
        #expect(controller.said == nil, "The answer began no wait: Music was open by then, and was closed again at the Mac.")
    }

    @Test func aMusicThatDoesNotComeIsSaidAfterAWhileAndCanBeAskedForAgain() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.answer("openMusic")
        remote.pass(OpenWatch.waits - 1)
        #expect(controller.musicOpening)
        #expect(controller.said == nil)
        remote.pass(1)
        #expect(!controller.musicOpening)
        #expect(controller.said == "Music has not opened on the Mac yet.")
        #expect(!controller.saidDone)
        controller.openMusic()
        #expect(controller.said == nil, "What was said of the last try goes with the tap.")
        #expect(remote.asked("openMusic").count == 1)
        remote.answer("openMusic")
        remote.tell(.nothing)
        remote.pass(60_000)
        #expect(controller.said == nil)
    }

    @Test func thatItHasNotOpenedYetIsNotSaidOfAMusicThatIsOpen() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.answer("openMusic")
        remote.pass(OpenWatch.waits)
        #expect(controller.said == Says.musicNotOpenedYet)
        remote.tell(.closedAndCanOpen)
        #expect(controller.said == Says.musicNotOpenedYet)
        remote.tell(Playing())
        #expect(controller.said == nil)
    }

    @Test func aRefusalIsSaidInTheHelpersWords() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.refuse("openMusic", Errors.musicNotOpened, "macOS did not open Music.")
        #expect(controller.said == "macOS did not open Music.")
        #expect(!controller.musicOpening)
        #expect(controller.canOpenMusic, "The button is there for another try.")
    }

    /// The bar in the library has the button beside what is said of a song that was tapped.
    @Test func aRefusedSongIsPutAwayByTheTapAndNotSentAgain() {
        remote.connect(.closedAndCanOpen)
        controller.play(.read(Listed.song("Second Song", 2)))
        remote.refuse("play", Errors.musicNotRunning, "Music is not open on the Mac.")
        #expect(controller.progress?.underWay == false)
        controller.openMusic()
        #expect(controller.progress == nil)
        remote.answer("openMusic")
        remote.tell(.nothing)
        remote.pass(60_000)
        #expect(remote.asked("play").isEmpty)
    }

    @Test func aHelperThatDoesNotAnswerIsSaid() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.pass(Session.usualAnswerWithin - 1)
        #expect(controller.musicOpening)
        remote.pass(1)
        #expect(!controller.musicOpening)
        #expect(controller.said == Says.playNoAnswer)
    }

    /// Whether the helper heard of it is not known.
    @Test func aLostConnectionEndsTheWaitAndIsSaid() {
        remote.connect(.closedAndCanOpen)
        controller.openMusic()
        remote.lose()
        #expect(!controller.musicOpening)
        #expect(controller.said == Says.tapLost)
        remote.pass(500)
        remote.greet(.closedAndCanOpen)
        controller.openMusic()
        remote.answer("openMusic")
        remote.reconnect(.closedAndCanOpen)
        #expect(!controller.musicOpening)
        #expect(controller.canOpenMusic)
        remote.pass(19_000)
        #expect(controller.said == nil, "The wait of the connection before is over.")
    }

    // MARK: A Music that is starting

    @Test func aMusicThatWasClosedAMomentAgoAndDoesNotAnswerIsStarting() {
        remote.connect(.closedAndCanOpen)
        #expect(controller.noTrack == "Music is not open on the Mac.")
        // How long it was closed is no matter, and no further state came meanwhile.
        remote.pass(600_000)
        remote.tell(.unanswered)
        #expect(controller.noTrack == Says.musicStarting, "Whoever opened it.")
        #expect(controller.playingSaid == Says.musicStarting)
        remote.pass(OpenWatch.starts - 1)
        #expect(controller.noTrack == Says.musicStarting)
        let before = remote.told
        remote.pass(1)
        #expect(controller.noTrack == "Music is not answering the helper.")
        #expect(controller.playingSaid == "Music is not answering the helper.")
        #expect(remote.told > before, "The words change by themselves, though no state has come.")
    }

    @Test func aMusicThatAnswersIsNoLongerStarting() {
        remote.connect(.closed)
        remote.tell(.unanswered)
        // As on the Hi-Fi Mac after a week's running.
        remote.pass(66_000)
        #expect(controller.noTrack == Says.musicStarting)
        remote.tell(.nothing)
        #expect(controller.noTrack == "Nothing is playing.")
        #expect(controller.sinceClosed == nil)
        // One that has answered and is silent a moment later is not starting.
        remote.pass(1_000)
        remote.tell(.unanswered)
        #expect(controller.noTrack == "Music is not answering the helper.")
        remote.tell(Playing())
        #expect(controller.noTrack == nil)
        #expect(controller.playingSaid == "First Song, The Made-up Quartet \u{2014} A Made-up Album")
        let before = remote.told
        remote.pass(600_000)
        #expect(remote.told == before, "Nothing is waited for any more.")
    }

    @Test func otherStatesMeanwhileDoNotBeginTheTimeAnew() {
        remote.connect(.closed)
        remote.pass(600_000)
        remote.tell(.unanswered)
        remote.pass(60_000)
        var other = Playing.unanswered
        other.notices.append(Notices.musicShowsAlert)
        remote.tell(other)
        #expect(controller.noTrack == Says.musicStarting)
        remote.pass(OpenWatch.starts - 60_001)
        #expect(controller.noTrack == Says.musicStarting)
        remote.pass(1)
        #expect(controller.noTrack == "Music is not answering the helper.")
        remote.tell(.unanswered)
        #expect(controller.noTrack == "Music is not answering the helper.")
    }

    /// A remote that is put down while Music is closed, and taken up again as it starts.
    @Test func itIsStartingAlsoOnAnotherConnection() {
        remote.connect(.closed)
        remote.pass(600_000)
        remote.lose()
        remote.pass(500)
        remote.greet(.unanswered)
        #expect(controller.noTrack == Says.musicStarting)
        remote.pass(OpenWatch.starts - 500)
        #expect(controller.noTrack == "Music is not answering the helper.")
    }

    @Test func aMusicThatWasNeverSeenClosedIsNotStarting() {
        remote.connect(.unanswered)
        #expect(controller.sinceClosed == nil)
        #expect(controller.noTrack == "Music is not answering the helper.")
        remote.lose()
        #expect(controller.noTrack == nil && controller.playingSaid == nil)
    }

    @Test func whatIsKnownOfOneMacsMusicIsNothingOfAnothers() {
        remote.connect(.closed)
        #expect(controller.sinceClosed == 0)
        controller.forget()
        #expect(controller.sinceClosed == nil)
    }
}
