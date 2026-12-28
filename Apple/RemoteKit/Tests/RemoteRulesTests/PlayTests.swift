// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct PlayTests {
    private final class Told { var changes = 0 }

    private let clock = HandClock()
    private let told = Told()
    private let watch: PlayWatch

    init() {
        let told = self.told
        watch = PlayWatch(clock: clock) { told.changes += 1 }
    }

    private let accepted = Outcome.done(Reply(id: 7))
    private func refused(_ code: String, _ message: String) -> Outcome { .refused(RemoteError(code: code, message: message)) }

    /// A choice the helper accepted, under the request `id`.
    private func chosen(_ title: String, _ id: Int) {
        let choice = watch.choose(title)
        watch.sent(choice, id: id)
        watch.answered(choice, accepted)
    }

    private func progress(_ title: String, _ words: String, failed: Bool = false, underWay: Bool = false) -> PlayWatch.Progress {
        PlayWatch.Progress(title: title, words: words, failed: failed, underWay: underWay)
    }

    @Test func eachStageIsSaidWhileItHappens() {
        chosen("Take Five", 7)
        #expect(watch.progress == progress("Take Five", "Asking the helper…", underWay: true))
        watch.event(PlayEvent(request: 7, stage: .opening))
        #expect(watch.progress?.words == "Opening the album…")
        watch.event(PlayEvent(request: 7, stage: .starting))
        #expect(watch.progress?.words == "Starting…")
        watch.event(PlayEvent(request: 7, stage: .skipping, track: 2, of: 3))
        #expect(watch.progress?.words == "Skipping to track 2 of 3…")
        #expect(watch.progress?.underWay == true)
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(watch.progress == progress("Take Five", "Playing."))
        // Each of them was told to the screens.
        #expect(told.changes == 5)
    }

    @Test func theLastStageIsPutAwayAfterAMoment() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .playing))
        clock.pass(PlayWatch.endStays - 1)
        #expect(watch.progress != nil)
        clock.pass(1)
        #expect(watch.progress == nil)
    }

    @Test func aFailureIsSaidInTheHelpersWordsAndStaysLonger() {
        chosen("Blue in Green", 7)
        let words = "Music started another album than the one chosen. Music is on \"So What\" from \"Kind of Blue\"."
        watch.event(PlayEvent(
            request: 7, stage: .failed, reason: Errors.wrongTrack, message: words, playingInstead: .init(title: "So What", album: "Kind of Blue")
        ))
        #expect(watch.progress == progress("Blue in Green", words, failed: true))
        clock.pass(PlayWatch.endStays)
        #expect(watch.progress != nil)
        clock.pass(PlayWatch.failureStays)
        #expect(watch.progress == nil)
    }

    @Test func aFailureWithNoWordsIsStillSaid() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.playFailed))
        #expect(watch.progress?.words == "Music did not play what was chosen.")
        #expect(watch.progress?.failed == true)
    }

    @Test func aNewChoiceTakesThePlaceOfOneUnderWay() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .opening))
        chosen("So What", 8)
        #expect(watch.progress?.title == "So What")
        // What the helper still says of the first is dropped: that it was replaced, and anything after.
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.replaced, message: "Another choice took this one's place."))
        #expect(watch.progress == progress("So What", "Asking the helper…", underWay: true))
        watch.event(PlayEvent(request: 8, stage: .starting))
        #expect(watch.progress?.words == "Starting…")
    }

    @Test func whatIsToldOfAChoiceThatWasReplacedIsDropped() {
        let first = watch.choose("Take Five")
        chosen("So What", 8)
        watch.sent(first, id: 7)
        watch.answered(first, refused(Errors.badRequest, "play needs an item."))
        #expect(watch.progress == progress("So What", "Asking the helper…", underWay: true))
        watch.event(PlayEvent(request: 8, stage: .starting))
        #expect(watch.progress == progress("So What", "Starting…", underWay: true))
    }

    @Test func replacedBySomebodyElseItIsSaidAndIsNoFault() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.replaced, message: "Another choice took this one's place."))
        #expect(watch.progress == progress("Take Five", "Another choice took this one's place."))
    }

    @Test func nothingMoreIsHeardOfASequenceThatHasEnded() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .playing))
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.playFailed, message: "Late."))
        #expect(watch.progress?.words == "Playing.")
    }

    @Test func aChoiceThatCouldNotBeSentSaysSo() {
        let choice = watch.choose("Take Five")
        // With no connection the session answers before it gives back that there is no id.
        watch.answered(choice, .lost(connected: false))
        watch.sent(choice, id: nil)
        #expect(watch.progress == progress("Take Five", Says.playNotConnected, failed: true))
    }

    @Test func aChoiceTheHelperRefusesIsSaidInItsWords() {
        let choice = watch.choose("Take Five")
        watch.sent(choice, id: 7)
        watch.answered(choice, refused(Errors.badRequest, "play needs an item."))
        #expect(watch.progress == progress("Take Five", "play needs an item.", failed: true))
        // And nothing that comes after it under that id is taken up.
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(watch.progress?.failed == true)
    }

    @Test func aChoiceSentBeforeTheConnectionWentIsNotSaidToHaveBeenUnasked() {
        let choice = watch.choose("Take Five")
        watch.sent(choice, id: 7)
        // The session ends every request that waits when the connection goes.
        watch.answered(choice, .lost(connected: false))
        #expect(watch.progress == progress("Take Five", Says.playLost, failed: true))
    }

    @Test func aChoiceWithNoAnswerSaysSo() {
        let choice = watch.choose("Take Five")
        watch.sent(choice, id: 7)
        watch.answered(choice, .lost(connected: true))
        #expect(watch.progress?.words == Says.playNoAnswer)
    }

    @Test func aSequenceThatSaysNothingForTooLongIsToldSo() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .opening))
        clock.pass(PlayWatch.quietFor - 1)
        #expect(watch.progress?.underWay == true)
        clock.pass(1)
        #expect(watch.progress == progress("Take Five", Says.playNoEnd, failed: true))
        clock.pass(PlayWatch.failureStays)
        #expect(watch.progress == nil)
    }

    @Test func aStationHasNoOpeningAndTheOneThatIsOnAlreadyIsSaidInTheHelpersWordsAfterItsWait() {
        // Nothing is looked up for a station, so the helper says `starting` first, and `playing` when
        // another track sounds.
        chosen("Brubeck and Others", 7)
        watch.event(PlayEvent(request: 7, stage: .starting))
        #expect(watch.progress == progress("Brubeck and Others", "Starting…", underWay: true))
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(watch.progress == progress("Brubeck and Others", "Playing."))

        // For the station that is on already Music starts nothing anew. The helper waits 15 seconds for a
        // change before it says so, and the app waits longer than that for a sequence that says nothing.
        chosen("Brubeck and Others", 8)
        watch.event(PlayEvent(request: 8, stage: .starting))
        clock.pass(15_000)
        #expect(15_000 < PlayWatch.quietFor)
        #expect(watch.progress?.words == "Starting…")
        let words = "Music goes on with what it was playing. It does that when the station chosen is on already."
        func ended(_ id: Int, _ reason: String) -> PlayEvent {
            PlayEvent(request: id, stage: .failed, reason: reason, message: words, playingInstead: .init(title: "So What", album: "Kind of Blue"))
        }
        // Nothing went wrong then, and it is not said as a warning. Its two sentences stay as long as one
        // does.
        watch.event(ended(8, Errors.musicWentOn))
        #expect(watch.progress == progress("Brubeck and Others", words))
        clock.pass(PlayWatch.failureStays - 1)
        #expect(watch.progress != nil)
        clock.pass(1)
        #expect(watch.progress == nil)

        // Helper 0.3.5, the first with stations, gives it the reason of every other failure, and the app
        // can only say it as one.
        chosen("Brubeck and Others", 9)
        watch.event(PlayEvent(request: 9, stage: .starting))
        watch.event(ended(9, Errors.playFailed))
        #expect(watch.progress == progress("Brubeck and Others", words, failed: true))
    }

    @Test func eachStageGivesTheSequenceItsTimeAgain() {
        chosen("Take Five", 7)
        for track in 1...6 {
            clock.pass(PlayWatch.quietFor - 1_000)
            watch.event(PlayEvent(request: 7, stage: .skipping, track: track, of: 7))
        }
        #expect(watch.progress?.underWay == true)
    }

    @Test func withTheConnectionLostASequenceUnderWayIsToldSo() {
        chosen("Take Five", 7)
        watch.event(PlayEvent(request: 7, stage: .starting))
        watch.lost()
        #expect(watch.progress == progress("Take Five", Says.playLost, failed: true))
        // One that had ended keeps what it said.
        chosen("So What", 8)
        watch.event(PlayEvent(request: 8, stage: .playing))
        watch.lost()
        #expect(watch.progress?.words == "Playing.")
    }

    @Test func whatIsShownCanBePutAwayOnceItHasEnded() {
        chosen("Take Five", 7)
        watch.dismiss()
        #expect(watch.progress != nil, "A sequence under way is not put away.")
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.notStreamable, message: "Apple Music does not stream \"Take Five\"."))
        watch.dismiss()
        #expect(watch.progress == nil)
        // With nothing shown, nothing happens.
        let before = told.changes
        watch.dismiss()
        watch.lost()
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(told.changes == before)
    }

    @Test func playNextIsARequestOfItsOwnAndCarriesTheSongsReferenceUnchanged() {
        let song: JSONObject = ["source": "library", "libraryId": "D1713CFD2CF13A31"]
        #expect(written(.playNext(reference(song))) == ["id": 12, "type": "playNext", "item": .object(song)])
        // Not a field of play: a helper built before it would pass the field over and play the track at once.
        #expect(written(.play(reference(song))) == ["id": 12, "type": "play", "item": .object(song)])
    }

    private func written(_ request: Request) -> JSONObject? { JSON(parsing: request.text(id: 12))?.asObject }

    @Test func aTrackToPlayNextIsSaidTakenWhenTheHelperAnswers() {
        let choice = watch.next("Take Five")
        #expect(watch.progress == progress("Take Five", "Asking the helper…", underWay: true))
        watch.sent(choice, id: 7)
        watch.answered(choice, accepted)
        #expect(watch.progress == progress("Take Five", "Plays next."))
        // It has no stages: an event under its id is not taken up.
        watch.event(PlayEvent(request: 7, stage: .failed, reason: Errors.playFailed, message: "Late."))
        #expect(watch.progress?.words == "Plays next.")
        clock.pass(PlayWatch.endStays - 1)
        #expect(watch.progress != nil)
        clock.pass(1)
        #expect(watch.progress == nil)
    }

    @Test func aHelperBuiltBeforePlayNextIsSaidInTheAppsWords() {
        let choice = watch.next("Take Five")
        watch.sent(choice, id: 7)
        watch.answered(choice, refused(Errors.badRequest, "The helper does not know the request \"playNext\"."))
        #expect(watch.progress == progress("Take Five", Says.nextOlderHelper, failed: true))
        clock.pass(PlayWatch.endStays)
        #expect(watch.progress != nil, "What was not done stays as long as a failure does.")
        clock.pass(PlayWatch.failureStays)
        #expect(watch.progress == nil)
    }

    @Test func aTrackThatCannotPlayNextIsSaidInTheHelpersWords() {
        let choice = watch.next("Take Five")
        watch.sent(choice, id: 7)
        watch.answered(choice, refused(Errors.playFailed, "Nothing is playing to put it after."))
        #expect(watch.progress == progress("Take Five", "Nothing is playing to put it after.", failed: true))
        // A request the helper knows and refuses as a bad one is the helper's to word, too.
        let bad = watch.next("Time Out")
        watch.sent(bad, id: 8)
        watch.answered(bad, refused(Errors.badRequest, "playNext needs one track."))
        #expect(watch.progress?.words == "playNext needs one track.")
    }

    @Test func aTrackToPlayNextWithNoAnswerMayHaveBeenTakenAndIsSaidSo() {
        let unanswered = watch.next("Take Five")
        watch.sent(unanswered, id: 7)
        watch.answered(unanswered, .lost(connected: true))
        #expect(watch.progress == progress("Take Five", Says.nextNoAnswer, failed: true))

        let cut = watch.next("Take Five")
        watch.sent(cut, id: 8)
        watch.answered(cut, .lost(connected: false))
        #expect(watch.progress?.words == Says.nextLost)

        // The connection going is told to the watch too, and one still under way then says the same.
        let waiting = watch.next("Take Five")
        watch.sent(waiting, id: 9)
        watch.lost()
        #expect(watch.progress?.words == Says.nextLost)

        // One that could not be sent was never asked for.
        let unsent = watch.next("Take Five")
        watch.answered(unsent, .lost(connected: false))
        watch.sent(unsent, id: nil)
        #expect(watch.progress == progress("Take Five", Says.playNotConnected, failed: true))
    }

    @Test func inOneWatchATrackToPlayNextTakesThePlaceOfAChoiceBeforeIt() {
        chosen("So What", 7)
        watch.event(PlayEvent(request: 7, stage: .opening))
        let choice = watch.next("Take Five")
        watch.sent(choice, id: 8)
        // What the helper still says of the first is no longer shown here. The app keeps the two in a watch
        // each.
        watch.event(PlayEvent(request: 7, stage: .starting))
        #expect(watch.progress == progress("Take Five", "Asking the helper…", underWay: true))
    }

    @Test func playShuffledIsARequestOfItsOwnAndCarriesThePlaylistsReferenceUnchanged() {
        let evening: JSONObject = ["source": "playlist", "playlistId": "00000000000000AB"]
        #expect(written(.playShuffled(reference(evening))) == ["id": 12, "type": "playShuffled", "item": .object(evening)])
        // Not a field of play: a helper built before it would pass the field over and play the playlist in
        // its own order.
        #expect(written(.play(reference(evening))) == ["id": 12, "type": "play", "item": .object(evening)])
    }

    @Test func aPlaylistAskedForShuffledIsFollowedInItsStagesAndSaidShuffledAtItsEnd() {
        let choice = watch.choose("Evening", shuffled: true)
        #expect(watch.progress == progress("Evening", "Asking the helper…", underWay: true))
        watch.sent(choice, id: 7)
        // Accepted, as a play is: what becomes of it follows in events.
        watch.answered(choice, accepted)
        #expect(watch.progress?.underWay == true)
        watch.event(PlayEvent(request: 7, stage: .starting))
        #expect(watch.progress?.words == "Starting…")
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(watch.progress == progress("Evening", "Playing, shuffled."))
        clock.pass(PlayWatch.endStays)
        #expect(watch.progress == nil)

        // The same playlist played from its top is not said shuffled.
        chosen("Evening", 8)
        watch.event(PlayEvent(request: 8, stage: .playing))
        #expect(watch.progress?.words == "Playing.")
    }

    @Test func aHelperBuiltBeforeShuffleIsSaidInTheAppsWords() {
        let choice = watch.choose("Evening", shuffled: true)
        watch.sent(choice, id: 7)
        watch.answered(choice, refused(Errors.badRequest, "The helper does not know the request \"playShuffled\"."))
        #expect(watch.progress == progress("Evening", Says.shuffleOlderHelper, failed: true))
        clock.pass(PlayWatch.endStays)
        #expect(watch.progress != nil, "What was not done stays as long as a failure does.")
        clock.pass(PlayWatch.failureStays)
        #expect(watch.progress == nil)
        // Nothing follows under that id: the helper sent Music nothing.
        watch.event(PlayEvent(request: 7, stage: .playing))
        #expect(watch.progress == nil)
    }

    @Test func aPlaylistThatCannotBeShuffledIsSaidInTheHelpersWords() {
        // Refused when the request was read.
        let bad = watch.choose("Time Out", shuffled: true)
        watch.sent(bad, id: 7)
        watch.answered(bad, refused(Errors.badRequest, "playShuffled needs the reference of a playlist."))
        #expect(watch.progress == progress("Time Out", "playShuffled needs the reference of a playlist.", failed: true))

        // Accepted, and then failed in an event.
        let empty = watch.choose("Not Yet Filled", shuffled: true)
        watch.sent(empty, id: 8)
        watch.answered(empty, accepted)
        watch.event(PlayEvent(request: 8, stage: .failed, reason: Errors.playFailed, message: "That playlist has no tracks to play."))
        #expect(watch.progress == progress("Not Yet Filled", "That playlist has no tracks to play.", failed: true))

        // No answer, and a sequence that never says how it ended, are said as of any choice to play.
        let unanswered = watch.choose("Evening", shuffled: true)
        watch.sent(unanswered, id: 9)
        watch.answered(unanswered, .lost(connected: true))
        #expect(watch.progress?.words == Says.playNoAnswer)
        let quiet = watch.choose("Evening", shuffled: true)
        watch.sent(quiet, id: 10)
        watch.answered(quiet, accepted)
        clock.pass(PlayWatch.quietFor)
        #expect(watch.progress == progress("Evening", Says.playNoEnd, failed: true))
    }

    @Test func aSkipWithPartOfItsNumbersIsStillSaid() {
        #expect(Says.stage(PlayEvent(request: 1, stage: .skipping, of: 3)) == "Skipping to track 3…")
        #expect(Says.stage(PlayEvent(request: 1, stage: .skipping)) == "Skipping to the track…")
    }
}
