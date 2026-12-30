// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The library of an app that the system ended while it was out of sight, and that is opened again. What it had in front is there
/// again, and is searched for once there is a connection.
@MainActor @Suite struct GoingOnTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private func results(_ title: String) -> JSONObject { ["results": .list([.object(Listed.song(title))])] }
    private func own(_ title: String) -> JSONObject { ["playlists": .list([.object(Listed.playlist(title))])] }

    /// The app is opened, and had this in front as it was left. It is not connected yet.
    private func open(_ shelf: Controller.Shelf, _ kind: SearchKind = .songs, _ sought: String = "") {
        controller.goOn(with: .init(shelf: shelf, kind: kind, sought: sought))
        controller.shelvesShown()
        controller.shown()
    }

    @Test func theLibraryIsSearchedForTheSameWordsAgain() {
        open(.library, .songs, "made")
        #expect(controller.shelf == .library)
        #expect(controller.sought == "made")
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false), "It has not failed. There is no connection yet.")
        remote.greet()
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
    }

    @Test func appleMusicIsSearchedForTheSameKindAgain() {
        open(.appleMusic, .artists, "made")
        remote.greet()
        #expect(controller.kind == .artists)
        #expect(remote.asked("search", ["scope": "catalog", "kind": "artists", "text": "made"]).count == 1)
        #expect(remote.asked("home").isEmpty, "The start page is not in front.")
    }

    /// Nobody says which of two views comes on show first.
    @Test func theListsMayBeOnShowAlready() {
        controller.shelvesShown()
        controller.shown()
        controller.goOn(with: .init(shelf: .library, kind: .songs, sought: "made"))
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        remote.greet()
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
        #expect(remote.asked("home").isEmpty)
        controller.go(to: .appleMusic)
        #expect(controller.shelfSaid?.words == "Searching…")
    }

    /// What was in front is kept as text by the system, and read by an app that was started from nothing.
    @Test func whatIsKeptIsWhatWasInFront() async throws {
        remote.connect()
        controller.shelvesShown()
        controller.choose(.albums)
        controller.go(to: .library)
        controller.typed("  two words ")
        let kept = try JSONEncoder().encode(controller.front)
        await remote.startAgain()
        #expect(controller.front == .init(shelf: .appleMusic, kind: .songs, sought: ""), "It begins from nothing.")
        controller.goOn(with: try JSONDecoder().decode(Controller.Front.self, from: kept))
        #expect(controller.shelf == .library)
        #expect(controller.kind == .albums)
        #expect(controller.sought == "  two words ")
        controller.shelvesShown()
        remote.connect()
        #expect(remote.asked("search", ["scope": "library", "text": "two words"]).count == 3)
    }

    @Test func behindNowPlayingItWaitsUntilTheListenerIsBack() {
        controller.library(covered: true)
        open(.library, .songs, "made")
        remote.greet()
        #expect(remote.asked("search").isEmpty)
        controller.library(covered: false)
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
    }

    // MARK: Before the first connection

    @Test func afterTheFirstTryItIsSaidThatThereIsNoConnection() {
        open(.library, .songs, "made")
        remote.lose()
        #expect(controller.shelfSaid == .init(words: "Not connected to the helper.", failed: true))
        remote.pass(500)
        #expect(controller.shelfSaid?.failed == true, "The next try has not brought one either.")
        remote.greet()
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        remote.answer("search", results("First Song"), to: ["kind": "songs"])
        for kind in ["albums", "artists"] { remote.answer("search", ["results": []], to: ["kind": .text(kind)]) }
        #expect(controller.found?.map(\.title) == ["First Song"])
        #expect(controller.shelfSaid == nil)
    }

    @Test func thePlaylistsAreAskedForAndSaidToBe() {
        open(.playlists)
        #expect(controller.shelfSaid == .init(words: "Asking the helper…", failed: false))
        remote.lose()
        #expect(controller.shelfSaid == .init(words: "Not connected to the helper.", failed: true))
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("playlists").count == 1)
        #expect(controller.shelfSaid == .init(words: "Asking the helper…", failed: false))
    }

    @Test func thePlaylistsLastSeenAreThereAndAreAskedForAgain() async {
        remote.connect()
        controller.go(to: .playlists)
        remote.answer("playlists", own("The First Playlist"))
        await remote.startAgain()
        open(.playlists)
        #expect(controller.playlists?.map(\.title) == ["The First Playlist"])
        #expect(controller.shelfSaid == nil, "They are to be read, and nothing has failed.")
        remote.greet()
        #expect(remote.asked("playlists").count == 1)
        remote.answer("playlists", own("Another Playlist"))
        #expect(controller.playlists?.map(\.title) == ["Another Playlist"])
    }

    /// The same list, asked for while there is no connection. What says so is not to stay once there is one, also where Music is
    /// closed at the Mac.
    @Test(arguments: [Playing(), .closed]) func playlistsThatCouldNotBeAskedForAreAskedForOnTheNextConnection(_ music: Playing) {
        remote.connect()
        controller.shelvesShown()
        controller.go(to: .playlists)
        remote.answer("playlists", own("The First Playlist"))
        controller.go(to: .library)
        remote.lose()
        controller.go(to: .playlists)
        #expect(controller.shelfSaid == .init(words: "Not connected to the helper.", failed: true))
        remote.pass(500)
        remote.greet(music)
        #expect(remote.asked("playlists").count == 1)
        #expect(controller.shelfSaid == nil)
        #expect(controller.playlists?.count == 1, "They stay on show while they are asked for again.")
    }

    /// The app was left while a search was on its way, and is on show again in the same process.
    @Test func aSearchThatWasCutOffAsTheAppWasLeftIsSaidToBeOnItsWay() {
        open(.library)
        remote.greet()
        controller.submitted("made")
        controller.hidden()
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        controller.shown()
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        remote.greet()
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
    }

    @Test func whatTheHelperRefusedIsStillSaidWhileItIsConnected() {
        open(.library, .songs, "made")
        remote.greet(.closed)
        for kind in ["songs", "albums", "artists"] {
            remote.refuse("search", Errors.musicNotRunning, "Music is not open on the Mac.", to: ["kind": .text(kind)])
        }
        #expect(controller.shelfSaid == .init(words: "Music is not open on the Mac.", failed: true))
    }
}
