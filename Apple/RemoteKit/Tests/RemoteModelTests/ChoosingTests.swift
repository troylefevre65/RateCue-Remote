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
}
