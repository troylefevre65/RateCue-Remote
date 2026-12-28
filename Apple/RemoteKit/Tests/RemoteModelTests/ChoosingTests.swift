// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// What the listener chooses to play, or to play next, and what is said of it while it happens.
@MainActor @Suite struct ChoosingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let song = Entry.read(Listed.song("Second Song", 2))

    private var words: String? { controller.progress?.words }

    /// The songs that Music says come next.
    private func comes(_ titles: String...) -> JSONObject {
        ["upNext": ["from": "music", "more": false, "tracks": .list(titles.map { ["title": .text($0), "artist": "The Made-up Quartet"] })]]
    }

    // MARK: To play

    @Test func aChoiceIsSaidStageByStageAndPutAwayAfterwards() {
        remote.connect()
        controller.play(song)
        #expect(remote.asked("play").map { $0["item"] } == [["source": "catalog", "albumId": 100, "trackId": 102]])
        #expect(controller.progress == PlayWatch.Progress(title: "Second Song", words: "Asking the helper…", failed: false, underWay: true))
        remote.answer("play")
        #expect(words == "Asking the helper…", "The helper has only taken it.")
        remote.stage("opening")
        #expect(words == "Opening the album…")
        remote.stage("starting")
        remote.stage("skipping", ["track": 2, "of": 3])
        #expect(words == "Skipping to track 2 of 3…")
        remote.stage("playing")
        #expect(controller.progress == PlayWatch.Progress(title: "Second Song", words: "Playing.", failed: false, underWay: false))
        remote.pass(3_999)
        #expect(controller.progress != nil)
        let before = remote.told
        remote.pass(1)
        #expect(controller.progress == nil)
        #expect(remote.told > before)
    }

    @Test func aChoiceThatFailsIsSaidInTheHelpersWordsForLonger() {
        remote.connect()
        controller.play(song)
        remote.answer("play")
        remote.stage("failed", ["reason": "wrongTrack", "message": "Music started another album than the one chosen."])
        #expect(words == "Music started another album than the one chosen.")
        #expect(controller.progress?.failed == true)
        remote.pass(14_999)
        #expect(controller.progress != nil)
        remote.pass(1)
        #expect(controller.progress == nil)
        controller.play(song)
        remote.refuse("play", Errors.musicRefused, "Music shows a message at the Mac.")
        #expect(words == "Music shows a message at the Mac.")
        #expect(controller.progress?.failed == true)
    }

    @Test func aNewChoiceTakesThePlaceOfTheLast() {
        remote.connect()
        controller.play(song)
        remote.answer("play")
        let first = remote.line.lastID
        controller.play(.read(Listed.song("Third Song", 3)))
        remote.answer("play")
        remote.line.hear(["type": "play", "request": .whole(first), "stage": "failed", "reason": "replaced", "message": "Another took its place."])
        #expect(controller.progress?.title == "Third Song")
        #expect(words == "Asking the helper…", "What is still said of the first is not said of the second.")
    }

    @Test func aSequenceIsNeverHeardOfAgainOnceTheConnectionIsLost() {
        remote.connect()
        controller.play(song)
        remote.answer("play")
        remote.stage("starting")
        remote.lose()
        #expect(words == "The connection was lost before the helper said how it ended.")
        #expect(controller.progress?.failed == true)
        #expect(controller.progress?.underWay == false)
    }

    @Test func withNoConnectionNothingWasAsked() {
        controller.play(song)
        #expect(words == "Not connected to the helper, so nothing was asked.")
        #expect(controller.progress?.failed == true)
    }

    @Test func whatCannotBePlayedIsNotAskedFor() {
        remote.connect()
        controller.play(.read(Listed.song("Not Streamed").merging(["streamable": false]) { $1 }))
        controller.play(.read(Listed.song("Without a File").merging(["passedOver": "noFile"]) { $1 }))
        controller.play(.read(Listed.playlist("An Empty Playlist", tracks: 0)))
        controller.play(.read(Listed.album("A Made-up Album")))
        controller.play(.read(Listed.part("artist", "The Made-up Quartet")))
        #expect(remote.asked("play").isEmpty)
        #expect(controller.progress == nil)
        controller.play(.read(Listed.playlist("The First Playlist")))
        #expect(remote.asked("play").map { $0["item"] } == [["source": "playlist", "playlistId": "A1"]])
    }

    @Test func anAlbumIsPlayedFromItsTopByItsOwnReference() throws {
        remote.connect()
        let listing = try #require(AlbumListing([
            "title": "A Made-up Album", "item": ["source": "catalog", "albumId": 100], "tracks": [.object(Listed.song("First Song"))]
        ]))
        controller.play(listing)
        #expect(remote.asked("play").map { $0["item"] } == [["source": "catalog", "albumId": 100]])
        #expect(controller.progress?.title == "A Made-up Album")
    }

    @Test func aStationOfHomeIsPlayedAndAnAlbumOfHomeIsNot() {
        remote.connect()
        let station = ItemReference(["source": "station", "stationId": "ra.1"])
        controller.play(HomeLine(kind: .station, title: "Not Played Yet"))
        controller.play(HomeLine(kind: .album, title: "A Made-up Album", item: ItemReference(["source": "catalog", "albumId": 100])))
        #expect(remote.asked("play").isEmpty)
        controller.play(HomeLine(kind: .station, title: "A Made-up Station", item: station))
        #expect(remote.asked("play").map { $0["item"] } == [["source": "station", "stationId": "ra.1"]])
        #expect(controller.progress?.title == "A Made-up Station")
    }

    @Test func aTapPutsAwayWhatIsSaidOnceItHasEnded() {
        remote.connect()
        controller.play(song)
        controller.putAway()
        #expect(controller.progress != nil, "It is still under way.")
        remote.answer("play")
        remote.stage("playing")
        controller.putAway()
        #expect(controller.progress == nil)
        controller.playNext(song)
        controller.putAway()
        #expect(controller.progress != nil)
        remote.answer("playNext")
        controller.putAway()
        #expect(controller.progress == nil)
    }

    // MARK: To play next

    @Test func aTrackPutNextIsLookedForInUpNextAndSaidToBeFirst() {
        remote.connect()
        controller.playNext(song)
        #expect(remote.asked("playNext").map { $0["item"] } == [["source": "catalog", "albumId": 100, "trackId": 102]])
        #expect(controller.progress?.title == "Second Song")
        #expect(remote.asked("upNext").isEmpty)
        remote.answer("playNext")
        #expect(words == "Plays next.")
        #expect(remote.asked("upNext").count == 1, "It is looked for at once, whatever is in sight.")
        remote.answer("upNext", comes("Second Song", "Third Song"))
        #expect(words == "Plays next. It is first in Up Next.")
        #expect(controller.progress?.failed == false)
        remote.pass(4_000)
        #expect(controller.progress == nil)
    }

    @Test func thatItPlaysNextStaysSaidWhileItIsLookedFor() {
        remote.connect()
        controller.playNext(song)
        remote.answer("playNext")
        remote.pass(10_000)
        #expect(words == "Plays next.")
        remote.answer("upNext", comes("Second Song"))
        #expect(words == "Plays next. It is first in Up Next.")
    }

    @Test func aTrackFurtherDownIsSaidWithItsPlace() {
        remote.connect()
        controller.playNext(song)
        remote.answer("playNext")
        remote.answer("upNext", comes("Third Song", "Second Song"))
        #expect(words == "It is number 2 in Up Next.")
    }

    @Test func aTrackThatUpNextDoesNotHaveIsLookedForThreeTimes() {
        remote.connect()
        controller.playNext(song)
        remote.answer("playNext")
        remote.answer("upNext", comes("Third Song"))
        #expect(words == "Plays next.")
        remote.pass(1_000)
        remote.answer("upNext", comes("Third Song"))
        remote.pass(2_000)
        #expect(words == "Plays next.")
        remote.answer("upNext", comes("Third Song"))
        #expect(words == "The helper put it next, and Up Next has no track by that name.")
        remote.pass(14_999)
        #expect(controller.progress != nil)
        remote.pass(1)
        #expect(controller.progress == nil)
        #expect(remote.asked("upNext").isEmpty)
    }

    @Test func aHelperThatDoesNotSayWhatComesLeavesItAtPlaysNext() {
        remote.connect()
        controller.playNext(song)
        remote.answer("playNext")
        remote.doesNotKnow("upNext")
        #expect(words == "Plays next.")
        remote.pass(4_000)
        controller.playNext(song)
        remote.answer("playNext")
        #expect(remote.asked("upNext").isEmpty)
        #expect(words == "Plays next.")
        remote.pass(4_000)
        #expect(controller.progress == nil)
    }

    @Test func aHelperWithoutPlayNextIsSaidInPlainWords() {
        remote.connect()
        controller.playNext(song)
        remote.doesNotKnow("playNext")
        #expect(words == "The helper on the Mac does not have Play next yet. Nothing was changed.")
        #expect(controller.progress?.failed == true)
        #expect(remote.asked("upNext").isEmpty)
    }

    @Test func onlyASongIsAskedToPlayNext() {
        remote.connect()
        controller.playNext(.read(Listed.playlist("The First Playlist")))
        controller.playNext(.read(Listed.song("Not Streamed").merging(["streamable": false]) { $1 }))
        #expect(remote.asked("playNext").isEmpty)
        #expect(controller.progress == nil)
    }

    @Test func aTrackPutNextIsNotHeardOfOnceTheConnectionIsLost() {
        remote.connect()
        controller.playNext(song)
        remote.lose()
        #expect(words == "The connection was lost before the helper answered. The track may play next, or may not.")
    }

    @Test func aSequenceGoesOnUnderWhatIsSaidOfATrackPutNext() {
        remote.connect()
        controller.play(.read(Listed.song("Third Song", 3)))
        remote.answer("play")
        remote.stage("starting")
        controller.playNext(song)
        #expect(controller.progress?.title == "Second Song")
        remote.refuse("playNext", Errors.musicRefused, "Music did not take the track.")
        remote.pass(15_000)
        #expect(controller.progress?.title == "Third Song")
        #expect(words == "Starting…")
    }

    @Test func theNextChoicePutsAwayWhatWasSaidOfATrackPutNext() {
        remote.connect()
        controller.playNext(song)
        remote.refuse("playNext", Errors.musicRefused, "Music did not take the track.")
        controller.play(.read(Listed.song("Third Song", 3)))
        #expect(controller.progress?.title == "Third Song", "The listener has gone on, and is to see this one.")
    }

    // MARK: What is asked before a song put next makes the music louder

    private var asked: Int? { controller.held?.question.rise }
    private var putNext: Int { remote.asked("playNext").count }
    /// The question that is on the screen, once somebody can have read it.
    private func read() throws -> Controller.Held {
        remote.pass(700)
        return try #require(controller.held)
    }

    @Test func aSongThatMakesTheMusicLouderWaitsForTheListener() throws {
        remote.connect(Playing(level: 32))
        let before = remote.told
        controller.playNext(song)
        #expect(asked == 10)
        #expect(controller.held?.question.title == "This will make the music louder")
        #expect(remote.told > before)
        #expect(putNext == 0 && controller.progress == nil, "Nothing is sent, and nothing said of it, before the answer.")
        remote.pass(600_000)
        #expect(putNext == 0 && asked == 10, "It waits for as long as it takes.")
        controller.putNext(try #require(controller.held))
        #expect(controller.held == nil)
        #expect(remote.asked("playNext").map { $0["item"] } == [["source": "catalog", "albumId": 100, "trackId": 102]])
        #expect(controller.progress?.title == "Second Song")
        remote.answer("playNext")
        #expect(words == "Plays next.")
    }

    @Test func cancelSendsNothing() throws {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        let before = remote.told
        controller.letGo(try #require(controller.held))
        #expect(controller.held == nil && remote.told > before)
        remote.pass(600_000)
        #expect(putNext == 0 && controller.progress == nil)
    }

    /// The system says that the question is off the screen before the button does what it does, or after.
    @Test func theAnswerCountsWheneverTheQuestionGoes() throws {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        var held = try read()
        controller.letGo(held)
        controller.putNext(held)
        #expect(putNext == 1)
        remote.answer("playNext")
        controller.playNext(song)
        held = try read()
        controller.putNext(held)
        controller.letGo(held)
        #expect(putNext == 1 && controller.held == nil)
    }

    @Test func aSongThatMakesNothingLouderIsSentAtOnce() {
        remote.connect(Playing(level: 32))
        for state in [Playing(level: 100), Playing(level: 90), Playing(level: 129), Playing()] {
            remote.tell(state)
            remote.passOver()
            controller.playNext(song)
            #expect(putNext == 1 && controller.held == nil, "\(state)")
        }
    }

    @Test func behindAStationWhoseLevelNobodyKnowsItIsAskedWithNoNumber() {
        remote.connect(Playing(station: true))
        controller.playNext(song)
        #expect(controller.held?.question.title == "This may make the music louder")
        #expect(asked == nil && putNext == 0)
    }

    @Test func whereTheMusicWouldGetLouderThanWasSaidItIsAskedOnceMore() throws {
        remote.connect(Playing(level: 58))
        controller.playNext(song)
        #expect(asked == 5)
        let first = try read()
        remote.tell(Playing(title: "Third Song", picture: "track-3", level: 32))
        #expect(controller.held == first, "What is on the screen stays as it is.")
        controller.putNext(first)
        controller.letGo(first)
        #expect(controller.held == nil && putNext == 0)
        remote.pass(699)
        #expect(controller.held == nil, "The one that was answered is still going from the screen.")
        remote.pass(1)
        #expect(asked == 10 && putNext == 0)
        controller.putNext(try read())
        #expect(putNext == 1)
    }

    /// A second tap on what asked it may meet its button.
    @Test func anAnswerThatNobodyCanHaveReadForIsAskedOnceMore() throws {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        remote.pass(699)
        controller.putNext(try #require(controller.held))
        #expect(controller.held == nil && putNext == 0)
        remote.pass(699)
        #expect(controller.held == nil)
        remote.pass(1)
        #expect(asked == 10 && putNext == 0)
        controller.putNext(try read())
        #expect(putNext == 1)
    }

    @Test func asItIsAboutToBeAskedOnceMoreTheLevelIsLookedAtAgain() throws {
        remote.connect(Playing(level: 58))
        controller.playNext(song)
        remote.tell(Playing(level: 32))
        controller.putNext(try read())
        remote.tell(Playing(level: 100))
        #expect(putNext == 0)
        remote.pass(700)
        #expect(putNext == 1 && controller.held == nil)
    }

    @Test func aSongChosenMeanwhileTakesItsPlace() throws {
        remote.connect(Playing(level: 58))
        controller.playNext(song)
        remote.tell(Playing(level: 32))
        controller.putNext(try read())
        controller.playNext(.read(Listed.song("Third Song", 3)))
        let second = try #require(controller.held)
        remote.pass(700)
        #expect(controller.held == second && putNext == 0)
        controller.putNext(second)
        #expect(remote.asked("playNext").map { $0["item"] } == [["source": "catalog", "albumId": 100, "trackId": 103]])
    }

    @Test func aQuestionGoesWithTheHelperItWasAbout() {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        controller.forget()
        #expect(controller.held == nil)
        remote.pass(700)
        #expect(putNext == 0)
    }

    /// The app may be left for a moment to turn the amplifier down with another one.
    @Test func outOfSightAQuestionWaitsForFiveMinutes() throws {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        let first = try #require(controller.held)
        controller.hidden()
        remote.pass(300_000)
        controller.shown()
        #expect(controller.held == first)
        remote.pass(300_001)
        controller.hidden()
        controller.shown()
        #expect(controller.held == first, "What counts is the time out of sight, and each time by itself.")
        controller.hidden()
        remote.pass(300_001)
        controller.shown()
        #expect(controller.held == nil && putNext == 0, "Its words are of a track that has gone by.")
    }

    @Test func withoutAConnectionTheAnswerIsSaidAsForEverySong() throws {
        remote.connect(Playing(level: 32))
        controller.playNext(song)
        remote.lose()
        #expect(asked == 10, "The connection may be back by the answer.")
        controller.putNext(try read())
        #expect(words == Says.playNotConnected && controller.progress?.failed == true)
    }
}
