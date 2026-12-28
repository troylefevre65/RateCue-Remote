// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// Forgetting the helper, and pairing with another or with the same one again: what goes from the screen and from the device,
/// and what the next helper is asked.
@MainActor @Suite struct ForgettingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }
    private var device: HandDevice { remote.device }

    private let another = Pairing(
        helper: "Another Mac", certificate: Fingerprint(parsing: String(repeating: "cd", count: 32))!, host: "192.168.1.40", port: 47_827,
        token: "another token", handsetName: "A remote", handsetID: "9f8e7d6c"
    )
    private let red = Drawn.bytes(0xCC2222)

    private var files: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: device.caches.path)) ?? []).sorted() }

    /// Everything a helper gives is on the screen, and what is kept of it is on the device.
    private func fill() async {
        controller.upNextShown(by: "Now Playing")
        remote.connect()
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        remote.pass(2_500)
        remote.answer("artwork", Drawn.sent(red))
        remote.answer("upNext", ["upNext": ["from": "music", "tracks": [["title": "Second Song"]]]])
        controller.settings(shown: true)
        remote.answer("updates", ["updates": ["helper": ["version": "0.3.3", "newer": true, "newest": ["version": "0.3.4"]]]])
        controller.settings(shown: false)
        controller.shelvesShown()
        remote.answer("home", ["home": ["sections": [], "note": "Apple's part is missing."]])
        controller.accessoriesShown()
        remote.answer("playlists", ["playlists": [.object(Listed.playlist("The First Playlist"))]])
        controller.play(.read(Listed.song("First Song", cover: "cover-5")))
        remote.answer("play")
        remote.stage("playing")
        controller.submitted("made")
        remote.answer("search", ["results": [.object(Listed.song("First Song"))]])
        await remote.written()
    }

    private func expectNothingOfTheLastHelper(_ here: SourceLocation = #_sourceLocation) {
        #expect(controller.sought == "", sourceLocation: here)
        #expect(controller.found == nil, sourceLocation: here)
        #expect(controller.searchSaid == nil, sourceLocation: here)
        #expect(controller.playlists == nil, sourceLocation: here)
        #expect(controller.startPage.isEmpty, sourceLocation: here)
        #expect(controller.releases == nil, sourceLocation: here)
        #expect(controller.upNext == nil, sourceLocation: here)
        #expect(!controller.upNextKnown, sourceLocation: here)
        #expect(controller.state == nil, sourceLocation: here)
        #expect(controller.artwork == nil, sourceLocation: here)
    }

    @Test func aForgottenHelperIsGoneFromTheScreenAndTheDevice() async {
        await fill()
        #expect(controller.found != nil)
        #expect(controller.releases != nil)
        #expect(controller.upNext != nil)
        #expect(controller.artwork != nil)
        #expect(files == ["chosen", "covers", "playing", "playlists"] || files == ["chosen", "playing", "playlists"])
        #expect(device.endpoints[0]() != nil)
        #expect(controller.address == "192.168.1.20:47826")
        let album = controller.open(.read(Listed.album("A Made-up Album")))
        controller.forget()
        #expect(controller.pairing == nil)
        #expect(device.store.pairing == nil)
        #expect(controller.link == .idle)
        #expect(controller.address == nil)
        expectNothingOfTheLastHelper()
        await remote.written()
        #expect(!files.contains { ["chosen", "playing", "playlists"].contains($0) })
        remote.pass(60_000)
        controller.shown(album)
        #expect(remote.line.opened == 1, "There is no helper to look for.")
        #expect(controller.cover(of: UpNextLine(title: "First Song", artist: "The Made-up Quartet", album: "A Made-up Album")) == nil)
    }

    @Test func aForgottenHelperIsNotLookedForWhenTheAppIsOnShowAgain() {
        remote.connect()
        controller.forget()
        controller.hidden()
        controller.shown()
        #expect(remote.line.opened == 1)
        #expect(controller.link == .idle)
    }

    @Test func pairedWithAnotherItConnectsToThatOne() async {
        await fill()
        #expect(controller.keep(another))
        #expect(controller.pairing == another)
        #expect(device.store.pairing == another)
        expectNothingOfTheLastHelper()
        #expect(device.endpoints[0]() == Endpoint(host: "192.168.1.40", port: 47_827, certificate: .only(another.certificate)))
        remote.line.hear(.opened)
        #expect(remote.line.last["token"] == "another token")
        await remote.written()
        #expect(!files.contains { ["chosen", "playing", "playlists"].contains($0) })
    }

    @Test func pairedOutOfSightItConnectsOnceItIsOnShow() {
        #expect(controller.keep(another))
        #expect(remote.line.opened == 0)
        controller.shown()
        #expect(remote.line.opened == 1)
        remote.line.hear(.opened)
        #expect(remote.line.last["token"] == "another token")
    }

    @Test func aDeviceThatDoesNotKeepThePairingStaysWithTheOneItHas() {
        remote.connect()
        controller.accessoriesShown()
        remote.answer("playlists", ["playlists": [.object(Listed.playlist("The First Playlist"))]])
        device.store.takes = false
        #expect(!controller.keep(another))
        #expect(controller.pairing == HandDevice.pairing)
        #expect(controller.link.isConnected)
        #expect(controller.playlists?.count == 1)
    }

    @Test func anAnswerTheLastHelperStillOwedIsNotShownForTheNext() {
        remote.connect()
        controller.shelvesShown()
        controller.submitted("made")
        controller.accessoriesShown()
        #expect(controller.keep(another))
        #expect(!controller.searching)
        #expect(controller.searchSaid == nil)
        #expect(!controller.playlistsAsking)
        remote.greet()
        #expect(remote.asked("search").isEmpty, "The words went with the last helper.")
        #expect(remote.asked("home").count == 1)
    }

    @Test func theDigitsOfTheLastHelperAreNotShownForTheNext() {
        controller.upNextShown(by: "Now Playing")
        remote.connect()
        remote.pass(2_000)
        remote.refuse("upNext", Errors.musicNotPaired, "Music does not know the helper yet.")
        controller.showPasscode()
        remote.answer("musicPairing", ["musicPairing": ["open": true, "passcode": "4821", "name": "A Made-up Remote", "seconds": 300]])
        #expect(controller.passcodeUnderWay)
        #expect(controller.keep(another))
        #expect(!controller.passcodeUnderWay)
        #expect(controller.passcode == nil)
        remote.greet()
        remote.pass(60_000)
        #expect(remote.asked("musicPairing").isEmpty)
    }

    /// A name is one helper's. Another helper's track may well have the same one.
    @Test func aPictureKeptOfOneHelperIsNotShownForTheNext() async {
        remote.connect()
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        remote.pass(2_500)
        remote.answer("artwork", Drawn.sent(red))
        await remote.startAgain()
        #expect(controller.keep(another))
        remote.connect()
        #expect(controller.artwork == nil)
        #expect(remote.asked("artwork").count == 1)
    }

    @Test func theLyricsOfOneHelperAreNotShownForTheNext() {
        remote.connect()
        controller.lyrics(shown: true)
        remote.answer("lyrics", ["lyrics": ["lines": [["at": 1, "text": "A line that is made up"]]]])
        #expect(controller.lyrics.sheet != nil)
        #expect(controller.keep(another))
        remote.connect()
        #expect(controller.lyrics == .asking && remote.asked("lyrics").count == 1)
    }

    @Test func theCoversChosenAtOneHelperAreNotAskedOfAnotherAtTheNextStart() async {
        remote.connect(.nothing)
        controller.play(.read(Listed.song("First Song", cover: "cover-5")))
        device.store.pairing = another
        await remote.startAgain()
        remote.connect()
        #expect(remote.asked("artwork").map { $0["ref"] } == ["track-1"])
    }

    /// The playing track is the one it was, and the picture last shown is still its own.
    @Test func pairedAgainWithTheSameMacThePlayingTrackHasItsPictureBack() async {
        remote.connect()
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        remote.pass(2_500)
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        #expect(controller.artwork != nil)
        var again = HandDevice.pairing
        again.token = "another token"
        #expect(controller.keep(again))
        #expect(controller.artwork == nil, "With no connection there is no track.")
        remote.greet()
        #expect(controller.artwork?.mark == KeptPicture.mark(of: red))
    }

    @Test func aPictureWhoseFileWentIsKeptAnewWhenItsTrackIsBack() async {
        func settle() async {
            for _ in 0..<2 {
                remote.answer("artwork", Drawn.sent(red))
                await remote.written()
                remote.pass(2_500)
            }
        }
        remote.connect()
        await settle()
        #expect(controller.keep(HandDevice.pairing))
        remote.greet(.ofAnotherAlbum)
        remote.passOver()
        remote.tell(Playing())
        await settle()
        await remote.startAgain()
        remote.connect()
        #expect(controller.artwork?.mark == KeptPicture.mark(of: red))
    }

    @Test func pairedAgainBeforeThePictureWasSettledItIsShownToo() async {
        remote.connect()
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        controller.forget()
        #expect(controller.keep(HandDevice.pairing))
        remote.greet()
        remote.answer("artwork", Drawn.sent(red))
        await remote.written()
        #expect(controller.artwork?.mark == KeptPicture.mark(of: red))
    }
}
