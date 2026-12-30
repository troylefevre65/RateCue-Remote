// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The picture of the playing track: how large it is asked for, when it is shown, and what is kept of it.
@MainActor @Suite struct PlayingPictureTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let red = Drawn.bytes(0xCC2222)
    private let blue = Drawn.bytes(0x2222CC)

    /// The helper answers what was asked of the picture last, and the picture is read.
    private func give(_ bytes: Data) async {
        remote.answer("artwork", Drawn.sent(bytes))
        await remote.written()
    }

    /// The names and the sizes that pictures are asked for by.
    private var asked: [String] { remote.asked("artwork").map { "\($0.text("ref") ?? "") \($0.whole("size") ?? 0)" } }
    private var shown: Int? { controller.artwork?.mark }

    /// The track's picture has come twice the same, and it is asked about no more.
    private func settle(_ bytes: Data) async {
        await give(bytes)
        remote.pass(2_500)
        await give(bytes)
    }

    @Test func itIsAskedForAsLargeAsTheScreenDrawsItAndShownOnceItHasCome() async {
        controller.pictureHasRoom(810)
        remote.connect()
        #expect(asked == ["track-1 900"], "It is the next full hundred.")
        #expect(controller.artwork == nil)
        let before = remote.told
        await give(red)
        #expect(shown == KeptPicture.mark(of: red))
        #expect(controller.artwork?.image.width == 4)
        #expect(remote.told > before)
    }

    @Test func aPictureThatHasGivenWayToANoticeIsNotAskedForSmaller() {
        controller.pictureHasRoom(810)
        controller.pictureHasRoom(300)
        remote.connect()
        #expect(asked == ["track-1 900"])
    }

    @Test func noLargerPictureIsAskedForThanTheHelperGives() {
        controller.pictureHasRoom(4_000)
        remote.connect()
        #expect(asked == ["track-1 1200"])
    }

    @Test func beforeNowPlayingIsLaidOutItIsAskedForInTheScreensSizeAndThenInTheRoomThereIs() async {
        remote.connect()
        #expect(asked == ["track-1 600"])
        controller.pictureHasRoom(1_000)
        await give(red)
        remote.pass(2_500)
        #expect(asked == ["track-1 1000"])
    }

    // MARK: What plays, shown alone

    @Test func aPictureThatCameForLessRoomIsAskedForOnceMoreWhereItStandsAlone() async {
        controller.pictureHasRoom(500)
        remote.connect()
        await settle(red)
        remote.pass(8_000)
        await give(red)
        #expect(asked.isEmpty)
        controller.pictureStandsAlone(990)
        #expect(asked == ["track-1 1000"])
        await give(blue)
        #expect(shown == KeptPicture.mark(of: blue), "The same cover in another size is another picture, by its mark.")
        controller.pictureStandsAlone(990)
        controller.pictureStandsAlone(700)
        #expect(asked.isEmpty, "It has come in that size.")
        remote.tell(.ofAnotherAlbum)
        #expect(asked == ["track-9 1000"])
    }

    @Test func oneThatTheHelperHasNoLargerIsNotAskedForAtEveryLook() async {
        controller.pictureHasRoom(500)
        remote.connect()
        await settle(red)
        remote.pass(8_000)
        await give(red)
        controller.pictureStandsAlone(990)
        #expect(asked == ["track-1 1000"])
        await give(red)
        controller.pictureStandsAlone(990)
        #expect(asked.isEmpty)
    }

    @Test func withNoPictureOnShowNothingMoreIsAskedForItsSize() {
        controller.pictureStandsAlone(990)
        #expect(asked.isEmpty)
        remote.connect()
        #expect(asked == ["track-1 1000"])
        controller.pictureStandsAlone(1_190)
        #expect(asked == ["track-1 1000"], "The one that was asked for is still to come.")
    }

    /// It is known by its own size then: nobody kept the one it was asked for in.
    @Test func thePictureKeptFromBeforeIsAskedForOnceMoreWhereItIsSmall() async {
        remote.connect()
        await settle(red)
        await remote.startAgain()
        remote.connect()
        #expect(shown == KeptPicture.mark(of: red))
        #expect(asked.isEmpty)
        controller.pictureStandsAlone(990)
        #expect(asked == ["track-1 1000"])
    }

    @Test func aJPEGIsAPictureAndWhatIsNoneIsNotShown() async {
        remote.connect()
        await give(Data("no picture".utf8))
        #expect(controller.artwork == nil)
        remote.pass(2_500)
        remote.answer("artwork", ["mime": "image/png"])
        await remote.written()
        #expect(controller.artwork == nil)
        remote.pass(8_000)
        await give(Drawn.bytes(0x22CC22, side: 16, as: .jpeg))
        #expect(controller.artwork?.image.width == 16)
    }

    @Test func aTrackWithNoPictureIsAskedAboutNowAndThen() {
        remote.connect()
        for wait in [2_500, 8_000, 20_000, 20_000] {
            remote.refuse("artwork", "artworkUnavailable", "Music has no picture of this track.")
            remote.pass(wait - 1)
            #expect(asked.isEmpty)
            remote.pass(1)
            #expect(asked.count == 1)
        }
        #expect(controller.said == nil, "It is no refusal of anything the listener did.")
    }

    // MARK: Another track

    @Test func anotherTrackOfTheAlbumHasThePictureAtOnce() async {
        remote.connect()
        await give(red)
        remote.tell(.second)
        #expect(shown == KeptPicture.mark(of: red))
        #expect(asked == ["track-2 600"], "It is asked about all the same.")
    }

    @Test func thePictureOfAnotherAlbumIsNotShown() async {
        remote.connect()
        await give(red)
        remote.tell(.ofAnotherAlbum)
        #expect(controller.artwork == nil)
        // Music can go on giving the picture of the track before, under the new track's name.
        await give(red)
        #expect(controller.artwork == nil)
        remote.pass(2_500)
        await give(blue)
        #expect(shown == KeptPicture.mark(of: blue))
    }

    @Test func aPictureThatComesTooLateIsNotShownForTheNextTrack() async {
        remote.connect()
        remote.tell(.ofAnotherAlbum)
        remote.answer("artwork", Drawn.sent(red), to: ["ref": "track-1"])
        await remote.written()
        #expect(controller.artwork == nil)
    }

    @Test func thePictureGoesWithTheConnectionAndIsBackWithTheTrack() async {
        remote.connect()
        await give(red)
        remote.lose()
        #expect(controller.artwork == nil)
        remote.pass(500)
        remote.greet()
        #expect(shown == KeptPicture.mark(of: red))
    }

    // MARK: What is kept

    @Test func aSettledPictureIsThereAtTheNextStartWithNothingAsked() async {
        remote.connect()
        await settle(red)
        remote.reconnect()
        #expect(asked.isEmpty, "The question goes to Music, and is not asked without need.")
        await remote.startAgain()
        #expect(controller.artwork == nil)
        remote.connect()
        #expect(shown == KeptPicture.mark(of: red))
        remote.pass(60_000)
        #expect(asked.isEmpty)
    }

    @Test func aPictureThatCameOnceIsAskedForAtTheNextStart() async {
        remote.connect()
        await give(red)
        await remote.startAgain()
        remote.connect()
        #expect(controller.artwork == nil)
        #expect(asked == ["track-1 600"])
    }

    @Test func theKeptPictureIsNotShownForAnotherTrackAtTheNextStart() async {
        remote.connect()
        await settle(red)
        await remote.startAgain()
        remote.connect(.ofAnotherAlbum)
        #expect(controller.artwork == nil)
        #expect(asked == ["track-9 600"])
    }

    @Test func thePictureKeptOfAnotherHelperIsNotShown() async {
        remote.connect()
        await settle(red)
        remote.device.store.pairing?.certificate = Fingerprint(parsing: String(repeating: "cd", count: 32))!
        await remote.startAgain()
        remote.connect()
        #expect(controller.artwork == nil)
        #expect(asked == ["track-1 600"])
    }

    // MARK: The covers of what was chosen

    /// Under its own name the helper may give the picture Music has for it, which can be another's.
    @Test func aSongChosenFromAppleMusicIsAskedAboutByItsLinesCover() async {
        remote.connect(.nothing)
        controller.play(.read(Listed.song("First Song", cover: "cover-5")))
        remote.tell(Playing(picture: "track-1"))
        #expect(asked == ["cover-5 600"])
        await remote.startAgain()
        remote.connect()
        #expect(asked == ["cover-5 600"], "It is still known at the next start.")
    }

    @Test func aSongPutNextIsAskedAboutByItsLinesCoverWhenItPlays() {
        remote.connect(.ofAnotherAlbum)
        controller.playNext(.read(Listed.song("Second Song", 2, cover: "cover-6")))
        remote.passOver()
        remote.tell(.second)
        #expect(asked == ["cover-6 600"])
    }

    @Test func theTracksOfAnAlbumThatWasChosenAreAskedAboutByItsCover() throws {
        remote.connect(.nothing)
        controller.play(try #require(AlbumListing([
            "title": "A Made-up Album", "item": ["source": "catalog", "albumId": 100],
            "tracks": [.object(Listed.song("First Song", 1, cover: "cover-5")), .object(Listed.song("Second Song", 2, cover: "cover-5"))]
        ])))
        remote.tell(.second)
        #expect(asked == ["cover-5 600"])
    }

    @Test func aLineOfUpNextHasTheHelpersCoverOrThatOfTheChosenSong() {
        remote.connect()
        controller.playNext(.read(Listed.song("Second Song", 2, cover: "cover-6")))
        let line = UpNextLine(title: "Second Song", artist: "The Made-up Quartet", album: "A Made-up Album")
        #expect(controller.cover(of: line) == "cover-6")
        let named = UpNextLine(title: "Second Song", artist: "The Made-up Quartet", album: "A Made-up Album", artwork: "cover-1")
        #expect(controller.cover(of: named) == "cover-1")
        #expect(controller.cover(of: UpNextLine(title: "Third Song", artist: "The Made-up Quartet", album: "A Made-up Album")) == nil)
        #expect(controller.cover(of: UpNextLine(title: "Second Song")) == nil, "With no album named, nothing says that it is the same song.")
    }

    @Test func thePictureGivesSomePointsOfItsColor() async throws {
        remote.connect()
        await give(Drawn.bytes(0xFF0000))
        let points = try #require(controller.artwork).points
        #expect(points.count == 256)
        #expect(points.allSatisfy { $0 >> 16 & 0xFF > 0xC0 && $0 & 0xFF < 0x40 })
    }
}
