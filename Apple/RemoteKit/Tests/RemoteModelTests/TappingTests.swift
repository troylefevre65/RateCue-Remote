// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// After which of the listener's taps a second one at the same place does nothing. `SecondTap` has the rule, and the controller tells it what
/// a tap has done.
@MainActor @Suite struct TappingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let song = Entry.read(Listed.song("Second Song", 2))
    private let line = Entry.read(Listed.album("A Made-up Album"))
    private let playlist = Entry.read(Listed.playlist("The First Playlist"))

    /// The app is connected, and has been on show for a while.
    private func onShow(_ state: Playing = Playing()) {
        remote.connect(state)
        remote.pass(5_000)
    }

    /// A finger taps, and this is what the tap does. True where a second one at the same place, so long after, does nothing.
    private func isSecond(after millis: Int = 450, _ does: () -> Void) -> Bool {
        controller.secondTap.tapped(x: 100, y: 400, at: remote.device.clock.tick())
        does()
        controller.secondTap.lifted(x: 100, y: 400, at: remote.device.clock.tick())
        return isSecondStill(after: millis)
    }

    /// The same for a finger that comes down so much later.
    private func isSecondStill(after millis: Int) -> Bool {
        remote.pass(millis)
        return controller.secondTap.isSecond(x: 100, y: 400, at: remote.device.clock.tick())
    }

    @Test func aSongIsAskedForOnce() throws {
        onShow()
        #expect(isSecond { controller.play(song) })
        #expect(isSecond { controller.playNext(song) })
        let list = try #require(controller.openList(playlist))
        #expect(isSecond { controller.playWhole(list, shuffled: true) })
    }

    @Test func thePageThatATapOpensIsWaitedForAndThenSeen() throws {
        onShow()
        var album: OpenAlbum?
        #expect(isSecond(after: 1_000) { album = controller.open(line) }, "It is not there yet.")
        controller.shown(try #require(album))
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1), "Somebody can have seen it.")
        var list: OpenList?
        #expect(isSecond(after: 1_000) { list = controller.openList(playlist) })
        controller.shown(try #require(list))
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
        #expect(isSecond { _ = controller.open(LibraryList.songs) })
        #expect(isSecond { controller.albums(by: "The Made-up Quartet") }, "The search takes the album's place.")
    }

    /// As the playlists for a track do. Such a page takes a tap shortly before it has come to rest.
    @Test func aPageFromBelowIsWaitedForAndThenSeen() {
        onShow()
        #expect(isSecond(after: 850) { controller.pageComes() })
        controller.pageCame()
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
    }

    @Test func aPageThatComesByItselfHoldsNoTapBack() {
        onShow()
        let album = controller.open(line)
        #expect(!isSecond { controller.shown(album) })
    }

    @Test func theAnswerToAQuestionIsNotForWhatLiesUnderIt() throws {
        onShow(Playing(level: 32))
        #expect(isSecond { controller.playNext(song) }, "The question lies over the song now.")
        var held = try #require(controller.held)
        #expect(isSecond { controller.letGo(held) })
        controller.playNext(song)
        remote.pass(700)
        held = try #require(controller.held)
        #expect(isSecond { controller.putNext(held) })
    }

    @Test func whatIsAskedForAgainIsAskedForOnce() throws {
        onShow()
        let album = controller.open(line)
        remote.refuse("album", Errors.musicRefused, "Apple Music did not answer.")
        #expect(isSecond { controller.again(album) })
        let list = try #require(controller.openList(playlist))
        remote.refuse("playlist", Errors.musicRefused, "Music did not answer.")
        #expect(isSecond { controller.again(list) })
        #expect(isSecond { controller.again() })
    }

    @Test func whatIsSaidOfAChoiceIsPutAwayAndNothingUnderIt() {
        onShow()
        controller.play(song)
        remote.refuse("play", Errors.musicRefused, "Music shows a message at the Mac.")
        #expect(isSecond { controller.putAway() })
        #expect(isSecond { controller.putDeviceNoticeAway() })
    }

    /// What is tapped stays in its place there, and nothing else comes under the finger.
    @Test func twoTapsOnTheControlsAreTwo() {
        onShow(Playing(position: 10, duration: 200))
        #expect(!isSecond { controller.transport(.next) })
        #expect(!isSecond { controller.transport(.back) })
        #expect(!isSecond { controller.transport(.pause) })
        #expect(!isSecond { controller.move(by: 15) })
        #expect(!isSecond { controller.shuffle(true) })
        #expect(!isSecond { controller.favorite(true) })
    }

    @Test func twoTapsOnTheWayBackGoBackByTwo() throws {
        onShow()
        let list = controller.open(LibraryList.artists), album = controller.open(line)
        controller.shown(album)
        remote.pass(5_000)
        #expect(!isSecond {
            controller.close(album)
            controller.shown(list)
        })
    }

    // MARK: The app itself comes in front

    private func isSecondAnywhere(after millis: Int) -> Bool {
        remote.pass(millis)
        return controller.secondTap.isSecond(x: 20, y: 40, at: remote.device.clock.tick())
    }

    @Test func aSecondTapOnTheAppsIconDoesNothingInTheApp() {
        controller.arrives()
        #expect(isSecondAnywhere(after: 200), "A tap can come before the app is in hand.")
        controller.shown()
        #expect(isSecondAnywhere(after: 499))
        #expect(!isSecondAnywhere(after: 1))
    }

    @Test func anAppThatIsThereAllAtOnceHasNotBeenSeenEither() {
        controller.shown()
        #expect(isSecondAnywhere(after: 699))
        #expect(!isSecondAnywhere(after: 1))
    }

    @Test func aSecondTapBesideControlCenterDoesNothingInTheApp() {
        controller.arrives()
        controller.shown()
        remote.pass(60_000)
        // It is drawn down over the app, and a tap beside it puts it away. The app has been there all the while.
        controller.arrives()
        remote.pass(5_000)
        controller.shown()
        #expect(isSecondAnywhere(after: 299))
        #expect(!isSecondAnywhere(after: 1))
        // The app has gone, and comes back.
        controller.arrives()
        controller.hidden()
        remote.pass(5_000)
        controller.arrives()
        controller.shown()
        #expect(isSecondAnywhere(after: 699))
        #expect(!isSecondAnywhere(after: 1))
    }

    // MARK: A mark that turns into its opposite

    @Test func playTappedTwiceDoesNotPauseWhatItHasStarted() {
        onShow(Playing(player: "paused"))
        #expect(!isSecond(after: 200) { controller.transport(.play) }, "It is Play still, and asks for the same once more.")
        remote.tell(Playing())
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
        #expect(!isSecond(after: 200) { controller.transport(.pause) })
        remote.tell(Playing(player: "paused"))
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
    }

    /// Whoever taps on and on since the music is too loud gets through, and whoever does so for Play need not.
    @Test func onlyAMarkThatPausesLetsTheThirdTapThrough() {
        func isThird(_ action: TransportAction, _ then: Playing) -> Bool {
            #expect(!isSecond(after: 200) { controller.transport(action) })
            remote.tell(then)
            #expect(isSecondStill(after: 450))
            controller.secondTap.kept(at: remote.device.clock.tick())
            return isSecondStill(after: 100)
        }
        onShow(Playing(player: "paused"))
        #expect(!isThird(.play, Playing()))
        remote.pass(5_000)
        #expect(isThird(.pause, Playing(player: "paused")))
    }

    @Test func theStarAndShuffleTappedTwiceAreNotTakenBack() {
        onShow()
        #expect(!isSecond(after: 200) { controller.favorite(true) })
        remote.tell(Playing(favorite: true))
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
        #expect(!isSecond(after: 200) { controller.shuffle(true) })
        remote.tell(Playing(favorite: true, shuffle: true))
        #expect(isSecondStill(after: 499))
        #expect(!isSecondStill(after: 1))
    }

    @Test func aMarkThatIsStillAskedForDoesNotStartAnew() {
        onShow()
        #expect(!isSecond(after: 100) { controller.shuffle(true) })
        // The second tap comes before the answer, and nothing is sent for it.
        #expect(!isSecond(after: 100) { controller.shuffle(true) })
        #expect(remote.asked("shuffle").count == 1)
        remote.tell(Playing(shuffle: true))
        #expect(isSecondStill(after: 599))
        #expect(!isSecondStill(after: 1))
    }

    /// A button does what it is for as the finger is lifted, and what it is for can have changed since the finger came down.
    @Test func whatTheFirstTapHasAskedForTurnsTheMarkUnderTheSecond() {
        func fingerLies(_ does: @escaping () -> Void, _ then: Playing, _ under: () -> Void) {
            remote.pass(5_000)
            #expect(!isSecond(after: 100) { does() })
            controller.secondTap.tapped(x: 100, y: 400, at: remote.device.clock.tick())
            remote.tell(then)
            remote.pass(60)
            controller.secondTap.lifted(x: 100, y: 400, at: remote.device.clock.tick())
            remote.passOver()
            under()
        }
        onShow(Playing(player: "paused"))
        fingerLies({ controller.transport(.play) }, Playing()) { controller.transport(.pause) }
        #expect(remote.asked("transport").isEmpty)
        fingerLies({ controller.favorite(true) }, Playing(favorite: true)) { controller.favorite(false) }
        #expect(remote.asked("favorite").isEmpty)
        fingerLies({ controller.shuffle(true) }, Playing(favorite: true, shuffle: true)) { controller.shuffle(false) }
        #expect(remote.asked("shuffle").isEmpty)
        // One that is meant for what the mark is now.
        remote.pass(5_000)
        controller.transport(.pause)
        #expect(remote.asked("transport", ["action": "pause"]).count == 1)
    }

    // MARK: What changes with no tap here

    /// The phone rings, and two people reach for Pause, each with a remote.
    @Test func aTapDoesNotTakeBackWhatSomebodyElseHasJustDone() {
        onShow()
        remote.tell(Playing(player: "paused"))
        remote.pass(300)
        #expect(isSecond(after: 600) { controller.transport(.play) }, "The second of two would start the music as well.")
        #expect(remote.asked("transport").isEmpty)
        remote.pass(100)
        controller.transport(.play)
        #expect(remote.asked("transport", ["action": "play"]).count == 1)
    }

    /// Somebody has started the music, and it is too loud.
    @Test func whoeverTapsPauseAgainGetsThrough() {
        onShow(Playing(player: "paused"))
        remote.tell(Playing())
        remote.pass(200)
        #expect(!isSecond(after: 200) { controller.transport(.pause) })
        #expect(remote.asked("transport").isEmpty)
        controller.transport(.pause)
        #expect(remote.asked("transport", ["action": "pause"]).count == 1)
    }

    @Test func musicThatStandsStillForAMomentHasTurnedNothing() {
        onShow()
        remote.tell(Playing(player: "paused"))
        remote.pass(200)
        remote.tell(Playing())
        controller.transport(.pause)
        #expect(remote.asked("transport", ["action": "pause"]).count == 1)
    }

    @Test func theFirstStateTurnsNothing() {
        remote.connect(Playing(favorite: true, player: "paused", shuffle: true))
        controller.transport(.play)
        controller.favorite(false)
        controller.shuffle(false)
        #expect([remote.asked("transport").count, remote.asked("favorite").count, remote.asked("shuffle").count] == [1, 1, 1])
    }

    /// The next track has come as the finger is on its way to the star. Both have none, and still it is another one.
    @Test func theStarOfTheNextTrackIsNotTheOneThatWasMeant() {
        onShow()
        remote.tell(.second)
        remote.pass(300)
        controller.favorite(true)
        #expect(remote.asked("favorite").isEmpty)
        remote.pass(200)
        controller.favorite(true)
        #expect(remote.asked("favorite").count == 1)
    }

    @Test func aQuestionThatGoesByItselfLeavesNothingUnderTheFinger() {
        onShow()
        controller.questionGoes()
        #expect(isSecondAnywhere(after: 699))
        #expect(!isSecondAnywhere(after: 1))
        // It was answered just now, and goes for that. Where the answer was is known, and all else can be tapped.
        controller.secondTap.tapped(x: 100, y: 400, at: remote.device.clock.tick())
        remote.pass(90)
        controller.questionGoes()
        #expect(!isSecondAnywhere(after: 10))
    }

    @Test func whatGoesOneFurtherWithEachTapIsLeftAlone() {
        onShow()
        #expect(!isSecond(after: 200) { controller.repeats(.all) })
        remote.tell(Playing(repeats: "all"))
        #expect(!isSecondStill(after: 1))
        #expect(!isSecond(after: 200) { controller.transport(.next) })
        remote.tell(.second)
        #expect(!isSecondStill(after: 1))
        #expect(!isSecond(after: 200) { controller.transport(.back) })
        remote.tell(Playing())
        #expect(!isSecondStill(after: 1))
    }
}
