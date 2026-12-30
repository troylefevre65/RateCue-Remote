// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// What Now Playing says comes next, and the passcode by which Music comes to say it.
@MainActor @Suite struct ComingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }
    private let nowPlaying = "Now Playing"

    /// The songs that Music says come next. One with a mark before it was put there.
    private func list(_ titles: String..., more: Bool = false, from: String = "music") -> JSONObject {
        let tracks = titles.map { title -> JSON in
            let put = title.hasPrefix("+")
            return ["title": .text(put ? String(title.dropFirst()) : title), "artist": "The Made-up Quartet", "putNext": .flag(put)]
        }
        return ["upNext": ["from": .text(from), "more": .flag(more), "tracks": .list(tracks)]]
    }

    /// Now Playing is in sight, and the first list has come.
    private func begin(_ titles: JSONObject) {
        controller.upNextShown(by: nowPlaying)
        remote.connect()
        remote.pass(2_000)
        remote.answer("upNext", titles)
    }

    // MARK: Up Next

    @Test func whatComesIsAskedForAMomentAfterTheHelloWhileNowPlayingIsInSight() {
        controller.upNextShown(by: nowPlaying)
        remote.connect()
        #expect(controller.comes == "…")
        #expect(!controller.upNextKnown)
        remote.pass(1_999)
        #expect(remote.asked("upNext").isEmpty)
        remote.pass(1)
        let before = remote.told
        remote.answer("upNext", list("Second Song", "Third Song"))
        #expect(remote.told > before)
        #expect(controller.comes == "Second Song")
        #expect(controller.upNextKnown)
        #expect(controller.upNext?.lines.count == 2)
        #expect(controller.upNextInstead == nil)
    }

    @Test func outOfSightNothingIsAskedOfWhatComes() {
        remote.connect()
        remote.pass(60_000)
        #expect(remote.asked("upNext").isEmpty)
        controller.upNextShown(by: nowPlaying)
        #expect(remote.asked("upNext").count == 1, "It is asked for as it comes in sight.")
        remote.answer("upNext", list("Second Song"))
        controller.upNextHidden(by: nowPlaying)
        remote.tell(.ofAnotherAlbum)
        remote.pass(60_000)
        #expect(remote.asked("upNext").isEmpty)
    }

    @Test func theListMovesUpWithTheTrackAndIsReadAgainASecondLater() {
        begin(list("Second Song", "Third Song"))
        remote.tell(.second)
        #expect(controller.comes == "Third Song")
        remote.pass(999)
        #expect(remote.asked("upNext").isEmpty)
        remote.pass(1)
        remote.answer("upNext", list("Third Song", "Fourth Song"))
        #expect(controller.upNext?.lines.map(\.title) == ["Third Song", "Fourth Song"])
        remote.tell(.ofAnotherAlbum)
        #expect(controller.comes == "…", "Another track than the next has another list behind it.")
    }

    @Test func theOpenedListHasEachPartUnderItsWords() {
        begin(list("+Second Song", "Third Song", more: true))
        #expect(controller.upNextRows == [
            .title("Put next"), .line(UpNextLine(title: "Second Song", artist: "The Made-up Quartet", part: .putNext)),
            .title("Then"), .line(UpNextLine(title: "Third Song", artist: "The Made-up Quartet")), .last("More comes after these.")
        ])
        remote.pass(4_999)
        controller.upNextOpened()
        #expect(remote.asked("upNext").isEmpty, "The last answer is seconds old.")
        remote.pass(1)
        controller.upNextOpened()
        #expect(remote.asked("upNext").count == 1)
    }

    @Test func nothingIsAskedWhileAChoiceIsUnderWayAndTheListIsReadWhenItHasEnded() {
        begin(list("Second Song"))
        controller.play(.read(Listed.song("First Song")))
        remote.answer("play")
        remote.stage("starting")
        remote.pass(5_000)
        controller.upNextOpened()
        remote.pass(5_000)
        #expect(remote.asked("upNext").isEmpty, "Music is being handed things.")
        remote.stage("playing")
        remote.pass(1_000)
        #expect(remote.asked("upNext").count == 1)
    }

    /// The same track again is no change of the state's, and what is queued behind it is another list all the same.
    @Test func afterAChoiceTheListIsReadAgainAlsoWhereTheTrackIsTheSame() {
        begin(list("Second Song"))
        controller.play(.read(Listed.song("First Song")))
        remote.answer("play")
        remote.stage("starting")
        remote.stage("playing")
        #expect(remote.asked("upNext").isEmpty)
        remote.pass(1_000)
        #expect(remote.asked("upNext").count == 1)
    }

    @Test func withRepeatOnForTheTrackItIsWhatComes() {
        controller.upNextShown(by: nowPlaying)
        remote.connect(Playing(repeats: "one"))
        #expect(controller.comes == "this track again")
        remote.pass(2_000)
        remote.answer("upNext", list())
        #expect(controller.upNextInstead?.words == "Nothing comes after this track. Repeat is on for it, so it begins again when it ends.")
        remote.tell(Playing())
        #expect(controller.comes == "nothing")
        remote.pass(1_000)
        #expect(remote.asked("upNext").count == 1, "Another repeat may have another list.")
    }

    @Test func aHelperWithoutUpNextIsSaidNothingOf() {
        controller.upNextShown(by: nowPlaying)
        remote.connect()
        remote.pass(2_000)
        remote.doesNotKnow("upNext")
        #expect(!controller.upNextKnown)
        #expect(controller.upNext == nil)
        remote.tell(.second)
        remote.pass(60_000)
        #expect(remote.asked("upNext").isEmpty)
        remote.reconnect()
        remote.pass(2_000)
        #expect(remote.asked("upNext").count == 1, "The helper behind the next connection may have it.")
    }

    @Test func whyThereIsNoListIsSaidInItsPlace() {
        controller.upNextShown(by: nowPlaying)
        remote.connect()
        #expect(controller.upNextInstead?.words == "Asking the helper…")
        remote.pass(2_000)
        remote.refuse("upNext", Errors.upNextUnavailable, "Music did not say what plays next.")
        #expect(controller.upNextInstead == UpNextInstead("Music did not say what plays next."))
        #expect(controller.comes == "not known")
        #expect(controller.passcode == nil)
        #expect(controller.upNextKnown)
    }

    @Test func whatComesGoesFromTheScreenWithTheConnection() {
        begin(list("Second Song"))
        remote.lose()
        #expect(controller.upNext == nil)
        #expect(controller.comes == "…")
        remote.pass(500)
        remote.greet()
        remote.pass(2_000)
        #expect(remote.asked("upNext").count == 1)
    }

    // MARK: The passcode

    /// Now Playing is in sight, and Music does not know the helper.
    private func beginUnknown() {
        controller.upNextShown(by: nowPlaying)
        remote.connect()
        remote.pass(2_000)
        remote.refuse("upNext", Errors.musicNotPaired, "Music does not know the helper yet.")
    }

    private func digits(_ digits: String, _ seconds: Int) -> JSONObject {
        ["musicPairing": ["open": true, "passcode": .text(digits), "name": "A Made-up Remote", "seconds": .whole(seconds)]]
    }

    @Test func theDigitsAreShownAndTheListComesOnceMusicHasTakenThem() {
        beginUnknown()
        #expect(controller.comes == "not set up yet")
        #expect(controller.passcode == .nothing)
        #expect(controller.upNextInstead?.offer == "Show the passcode")
        #expect(remote.asked("musicPairing").isEmpty)
        controller.showPasscode()
        #expect(controller.passcodeUnderWay)
        #expect(controller.upNextInstead == UpNextInstead("Asking the helper…"))
        controller.showPasscode()
        #expect(remote.asked("musicPairing").map { $0["open"] } == [true])
        remote.answer("musicPairing", digits("4821", 300))
        #expect(controller.passcode == .digits("4821", name: "A Made-up Remote", minutes: 5))
        #expect(controller.upNextInstead?.digits == "4821")
        // No event says that they were typed, so the helper is asked every two seconds how it stands.
        remote.pass(1_999)
        #expect(remote.asked("musicPairing").isEmpty)
        remote.pass(1)
        #expect(remote.asked("musicPairing").map { $0["open"] } == [nil], "It is asked how it stands, and not for others.")
        remote.answer("musicPairing", digits("4821", 200))
        #expect(controller.passcode == .digits("4821", name: "A Made-up Remote", minutes: 4))
        remote.pass(2_000)
        #expect(remote.asked("upNext").isEmpty)
        remote.answer("musicPairing", ["musicPairing": ["open": false, "added": true]])
        #expect(controller.passcode == nil)
        #expect(!controller.passcodeUnderWay)
        remote.answer("upNext", list("Second Song"))
        #expect(controller.comes == "Second Song")
        remote.pass(60_000)
        #expect(remote.asked("musicPairing").isEmpty)
    }

    @Test func digitsThatNobodyTypedInTimeAreSaidToHaveRunOut() {
        beginUnknown()
        controller.showPasscode()
        remote.answer("musicPairing", digits("4821", 1))
        remote.pass(2_000)
        remote.answer("musicPairing", ["musicPairing": ["open": false, "added": false]])
        #expect(controller.passcode == .ranOut)
        #expect(controller.upNextInstead?.offer == "Show another passcode")
        controller.upNextPutAway()
        #expect(controller.passcode == .nothing, "It has been read, and is not said a second time.")
        controller.showPasscode()
        #expect(remote.asked("musicPairing").map { $0["open"] } == [true])
    }

    @Test func aHelperThatGivesNoDigitsSaysWhy() {
        beginUnknown()
        controller.showPasscode()
        remote.refuse("musicPairing", Errors.upNextUnavailable, "The helper cannot be found by Music.")
        #expect(controller.upNextInstead == UpNextInstead("The helper cannot be found by Music.", offer: "Show the passcode"))
    }

    @Test func digitsStayGoodWhileTheListIsPutAwayAndOutOfSight() {
        beginUnknown()
        controller.showPasscode()
        remote.answer("musicPairing", digits("4821", 300))
        controller.upNextPutAway()
        #expect(controller.passcodeUnderWay)
        controller.upNextHidden(by: nowPlaying)
        remote.pass(60_000)
        #expect(remote.asked("musicPairing").isEmpty, "Nobody looks at them.")
        #expect(controller.passcode == .digits("4821", name: "A Made-up Remote", minutes: 5))
        controller.upNextShown(by: nowPlaying)
        #expect(remote.asked("musicPairing").count == 1)
    }

    @Test func digitsOutliveALostConnectionAndAreAskedAboutOnTheNext() {
        beginUnknown()
        controller.showPasscode()
        remote.answer("musicPairing", digits("4821", 300))
        remote.lose()
        #expect(controller.passcode == .digits("4821", name: "A Made-up Remote", minutes: 5))
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("musicPairing").map { $0["open"] } == [nil])
        remote.answer("musicPairing", ["musicPairing": ["open": false, "added": true]])
        #expect(controller.passcode == nil)
        #expect(remote.asked("upNext").count == 1)
    }
}
