// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteLink
import RemoteTestSupport
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The demo: the controller that every screen shows, with the helper that is within the app.
@MainActor @Suite struct DemoTests {
    private let clock = HandClock()
    private let controller: Controller

    init() {
        controller = Controller(.demo(app: "1.0.0 (1)", screen: 600, clock: clock) { Data($0.utf8) })
        controller.shown()
        clock.pass(200)
    }

    private func title() -> String? { controller.state?.track?.title }

    private func seek(_ words: String) {
        controller.shelvesShown()
        controller.go(to: .appleMusic)
        controller.submitted(words)
        clock.pass(1_000)
    }

    // MARK: What it keeps away from

    /// The owner's word of Dec 31, 2026 for the demo has these terms: no helper is looked for, and no pairing is read or changed.
    @Test func itLooksForNoHelperAndHasNothingOfTheDevice() throws {
        let its = controller.surroundings
        #expect(!(its.finder is Finder) && !(its.store is Vault) && !(its.line({ nil }) is HelperLine))
        #expect(controller.helpers.isEmpty && !controller.networkRefused)
        #expect(controller.address == nil, "It goes to no address.")
        #expect(!its.store.keep(HandDevice.pairing), "It keeps no pairing.")
        its.store.forget()
        #expect(its.store.read()?.helper == Demo.mark)
        #expect(its.caches.path.hasPrefix(FileManager.default.temporaryDirectory.path), "What it keeps is not where the remote's is.")
    }

    /// A pairing made on the device is there after the demo as it was before, and nothing asked for it meanwhile.
    @Test func thePairingOfTheDeviceIsNotTouched() {
        final class Watched: PairingStore {
            var touched = 0
            func read() -> Pairing? { touched += 1; return HandDevice.pairing }
            func keep(_: Pairing) -> Bool { touched += 1; return true }
            func forget() { touched += 1 }
        }
        let device = HandDevice(), store = Watched()
        var surroundings = device.surroundings
        surroundings.store = store
        let remote = Controller(surroundings)
        remote.shown()
        remote.hidden()
        let before = store.touched
        controller.transport(.next)
        controller.forget()
        clock.pass(5_000)
        controller.hidden()
        #expect(store.touched == before)
        remote.shown()
        #expect(remote.pairing == HandDevice.pairing)
    }

    @Test func aNetworkWatchThatDoesNotWatchSaysNothing() {
        let watch = NetworkWatch(watches: false)
        watch.start { Issue.record("It said that a network is there.") }
        #expect(!watch.away)
        watch.stop()
    }

    // MARK: What it says of the format

    @Test func noFormatInItIsShownAsConfirmed() throws {
        for _ in 0..<60 {
            let format = try #require(controller.state?.format)
            #expect(format.isOfTheDemo && !format.confirmed)
            #expect(format.text?.hasPrefix("Demo: ") == true, "The mark stands beside the format.")
            #expect(controller.state?.device == nil, "There is no device, so none is said to match.")
            controller.transport(.next)
            clock.pass(300)
        }
    }

    @Test func aFormatOfAHelperIsNotOfTheDemo() {
        #expect(!RemoteState.Format(available: true, text: "96 kHz / 24-bit", level: "decoderConfirmed", confirmed: true).isOfTheDemo)
        #expect(!RemoteState.Format.none.isOfTheDemo)
    }

    // MARK: What it does

    @Test func itIsThereAtOnceAndPlays() {
        #expect(controller.link.isConnected)
        #expect(controller.isDemo && controller.hasHelper && controller.canAct)
        #expect(title() == "First Light")
        #expect(controller.isPlaying)
        #expect(controller.linkSaid == Demo.said)
    }

    @Test func thePositionGoesOnAndTheNextTrackComesByItself() throws {
        let from = try #require(controller.position)
        clock.pass(10_000)
        #expect(abs(try #require(controller.position) - from - 10) < 0.2)
        clock.pass(331_000)
        #expect(title() == "The Long Pier")
        #expect(controller.isPlaying)
    }

    @Test func pauseStandsStillAndPlayGoesOn() throws {
        controller.transport(.pause)
        clock.pass(1_000)
        #expect(!controller.isPlaying)
        let at = try #require(controller.position)
        clock.pass(60_000)
        #expect(controller.position == at)
        controller.transport(.play)
        clock.pass(5_000)
        #expect(controller.isPlaying)
        #expect(try #require(controller.position) > at + 4)
    }

    @Test func itGoesOnWhileTheAppIsOutOfSight() throws {
        controller.hidden()
        #expect(clock.waiting == 0, "Out of sight it does nothing.")
        clock.pass(340_000)
        controller.shown()
        clock.pass(200)
        #expect(title() == "The Long Pier")
    }

    @Test func aSongThatWasFoundPlaysAndItsAlbumGoesOnAfterIt() throws {
        seek("light")
        let songs = try #require(controller.found)
        #expect(songs.count >= 8, "A search for it finds one song on each album.")
        let song = try #require(songs.first { $0.title == "Lightning Rod" })
        controller.play(song)
        clock.pass(3_000)
        #expect(title() == "Lightning Rod")
        #expect(controller.progress?.failed != true)
        controller.transport(.next)
        clock.pass(300)
        #expect(title() == "No Manners")
    }

    @Test func whatIsNotThereIsSaidWithWhatIs() {
        seek("zebra")
        #expect(controller.found?.isEmpty != false)
        #expect(controller.searchSaid == Demo.nothingFound("zebra"))
    }

    @Test func aSongPutNextComesNext() throws {
        seek("fernery")
        controller.playNext(try #require(controller.found?.first))
        clock.pass(1_500)
        controller.transport(.next)
        clock.pass(300)
        #expect(title() == "Fernery")
        controller.transport(.next)
        clock.pass(300)
        #expect(title() == "The Long Pier", "What was to come goes on after it.")
    }

    @Test func theMarksAreTaken() {
        controller.shuffle(true)
        clock.pass(1_000)
        #expect(controller.state?.music.shuffle == true)
        controller.repeats(.all)
        clock.pass(1_000)
        #expect(controller.state?.music.repeats == .all)
        let was = controller.state?.track?.favorite == true
        controller.favorite(!was)
        clock.pass(1_000)
        #expect(controller.state?.track?.favorite == !was)
        #expect(controller.said == nil)
    }

    @Test func theCheckForReleasesHasNothingToSay() {
        controller.settings(shown: true)
        clock.pass(1_000)
        #expect(controller.releases == nil && controller.releasesUnknown)
    }

    // MARK: Every page has something

    @Test func theStartPageAndAnAlbumAreThere() throws {
        controller.shelvesShown()
        controller.go(to: .appleMusic)
        clock.pass(1_000)
        let home = try #require(controller.home)
        #expect(home.sections.map(\.title) == DemoMusic.home.map(\.title))
        #expect(home.sections.map(\.lines.count) == DemoMusic.home.map(\.picks.count))
        seek("tidewater")
        controller.choose(.albums)
        clock.pass(1_000)
        let album = controller.open(try #require(controller.found?.first))
        controller.shown(album)
        clock.pass(1_000)
        #expect(album.listing?.tracks.map(\.title) == DemoMusic.albums[0].tracks.map(\.title))
    }

    @Test(arguments: LibraryList.allCases) func eachListOfTheLibraryHasItsLines(_ which: LibraryList) {
        controller.shelvesShown()
        controller.go(to: .library)
        let list = controller.open(which)
        controller.shown(list)
        controller.sees(list, 0)
        clock.pass(1_000)
        #expect((list.total ?? 0) > 0 && !list.lines.isEmpty)
        #expect(list.line(at: 0)?.title.isEmpty == false)
    }

    @Test func whatComesNextIsListed() throws {
        controller.upNextShown(by: "test")
        clock.pass(1_000)
        let next = try #require(controller.upNext)
        #expect(next.lines.map(\.title) == ["The Long Pier", "Tidewater", "Evening Rain", "Slack Water"])
    }

    // MARK: Its music

    /// The apps' pictures and the demo have one made-up library, kept in two places.
    @Test func itsMusicIsThatOfThePictures() throws {
        struct Kept: Decodable {
            struct Track: Decodable, Equatable { let title: String, seconds: Double }
            struct Album: Decodable, Equatable { let title, artist, cover, genre: String, year, rateHz, bitDepth: Int, tracks: [Track] }
            struct Playlist: Decodable, Equatable { let title: String, tracks: [String] }
            struct Pick: Decodable, Equatable { var album: String?, station: String?, plays: String? }
            struct Shelf: Decodable, Equatable { let title: String, reason: String?, picks: [Pick] }
            let albums: [Album], playlists: [Playlist], home: [Shelf]
        }
        var clone = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { clone.deleteLastPathComponent() }
        let kept = try JSONDecoder().decode(Kept.self, from: Data(contentsOf: clone.appendingPathComponent("Android/pictures/music.json")))
        #expect(kept.albums == DemoMusic.albums.map { a in
            Kept.Album(title: a.title, artist: a.artist, cover: a.cover, genre: a.genre, year: a.year, rateHz: a.rateHz, bitDepth: a.bitDepth, tracks: a.tracks.map { Kept.Track(title: $0.title, seconds: $0.seconds) })
        })
        #expect(kept.playlists == DemoMusic.playlists.map { Kept.Playlist(title: $0.title, tracks: $0.tracks) })
        #expect(kept.home == DemoMusic.home.map { s in Kept.Shelf(title: s.title, reason: s.reason, picks: s.picks.map { Kept.Pick(album: $0.album, station: $0.station, plays: $0.plays) }) })
        for album in DemoMusic.albums {
            #expect(FileManager.default.fileExists(atPath: clone.appendingPathComponent("Apple/App/Demo/\(album.cover).jpg").path), "\(album.title) has no cover in the app.")
        }
    }
}
