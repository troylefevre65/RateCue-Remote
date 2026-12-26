// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// What the lists show before anything is searched for: Apple Music's Home, and the listener's own playlists.
@MainActor @Suite struct StartPageTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let picks: JSONObject = [
        "home": [
            "sections": [
                [
                    "title": "Made for a Test",
                    "items": [
                        ["kind": "album", "title": "A Made-up Album", "artist": "The Made-up Quartet", "item": ["source": "catalog", "albumId": 100]],
                        ["kind": "station", "title": "A Made-up Station", "item": ["source": "station", "stationId": "ra.1"]]
                    ]
                ]
            ]
        ]
    ]
    private func own(_ titles: String...) -> JSONObject { ["playlists": .list(titles.map { .object(Listed.playlist($0)) })] }

    /// The start page in words: a title, a line, and what stands at the end with what a tap does there.
    private var page: [String] {
        controller.startPage.map { row in
            switch row {
            case let .note(words): "note \(words)"
            case let .title(title, _): "title \(title)"
            case let .line(line): "line \(line.title)"
            case let .own(entry): "own \(entry.title)"
            case let .last(words, asks): "\(asks ? "tap" : "last") \(words)"
            }
        }
    }

    // MARK: Home

    @Test func withNothingSearchedForHomeIsAskedForAndShown() {
        remote.connect()
        controller.go(to: .library)
        controller.go(to: .appleMusic)
        #expect(remote.asked("home").isEmpty, "Nobody looks at the lists yet.")
        controller.shelvesShown()
        #expect(controller.atHome)
        #expect(controller.homeAsking)
        #expect(page == [])
        remote.answer("home", picks)
        #expect(!controller.homeAsking)
        #expect(page == ["title Made for a Test", "line A Made-up Album", "line A Made-up Station"])
        #expect(remote.asked("search").isEmpty)
    }

    @Test func homeAnswersForAMinute() {
        remote.connect()
        controller.shelvesShown()
        remote.answer("home", picks)
        controller.shelvesHidden()
        remote.pass(59_999)
        controller.shelvesShown()
        #expect(remote.asked("home").isEmpty)
        controller.shelvesHidden()
        remote.pass(1)
        controller.shelvesShown()
        #expect(remote.asked("home").count == 1)
        #expect(!page.isEmpty, "What there is stays until the answer has come.")
    }

    @Test func aHomeThatIsOffIsSaidAtTheEndAndATapAsksAgain() {
        remote.connect()
        controller.shelvesShown()
        remote.refuse("home", Errors.homeNotAllowed, "Apple Music's Home is off at the Mac.")
        #expect(controller.home == nil)
        #expect(page == ["tap Apple Music's Home is off at the Mac."])
        controller.again()
        #expect(controller.homeAsking)
        remote.answer("home", picks)
        #expect(page.first == "title Made for a Test")
    }

    @Test func aHomeThatAppleMusicDidNotGiveIsSaidInTheSamePlace() {
        remote.connect()
        controller.shelvesShown()
        remote.refuse("home", Errors.homeUnavailable, "Apple Music did not answer.")
        #expect(page == ["tap Apple Music did not answer."])
    }

    @Test func aHomeThatCameWithANoteOffersToAskAgain() {
        remote.connect()
        controller.shelvesShown()
        remote.answer("home", ["home": ["sections": [], "note": "Apple's part is missing."]])
        #expect(page == ["tap Apple's part is missing."])
    }

    @Test func aHomeThatWentWrongOffersToAskAgain() {
        remote.connect()
        controller.shelvesShown()
        #expect(controller.shelfSaid == .init(words: "Asking the helper…", failed: false))
        remote.pass(23_000)
        #expect(page == [], "A fault is said over the list, and not at its end.")
        #expect(controller.shelfSaid == .init(words: "The helper did not answer.", failed: true))
        controller.again()
        #expect(remote.asked("home").count == 2)
    }

    /// A tap would ask the same helper the same again, and the answer is known.
    @Test func aHelperBuiltBeforeHomeOffersNoTapAndIsNotAskedAgain() {
        remote.connect()
        controller.shelvesShown()
        remote.doesNotKnow("home")
        #expect(page == ["last Home is not here: the helper on the Mac does not have it yet."])
        controller.shelvesHidden()
        controller.shelvesShown()
        #expect(remote.asked("home").isEmpty)
        remote.reconnect()
        #expect(remote.asked("home").count == 1, "The helper behind the next connection may have it.")
    }

    @Test func aHomeWithNothingInItOffersNoTap() {
        remote.connect()
        controller.shelvesShown()
        remote.answer("home", ["home": ["sections": []]])
        #expect(page == ["last Apple Music's Home has nothing that the helper plays."])
    }

    @Test func aHomeWhoseConnectionWasLostIsAskedForOnTheNext() {
        remote.connect()
        controller.shelvesShown()
        remote.lose()
        #expect(page == [], "The line at the top of the screen says that there is no connection.")
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("home").count == 1)
    }

    // MARK: The playlists under it

    @Test func thePlaylistsAreAskedForFiveSecondsAfterTheHelloAndStandUnderHome() {
        remote.connect()
        controller.shelvesShown()
        remote.answer("home", picks)
        remote.pass(4_999)
        #expect(remote.asked("playlists").isEmpty, "The first tap after the app is opened does not wait behind them.")
        remote.pass(1)
        let before = remote.told
        remote.answer("playlists", own("The First Playlist"))
        #expect(remote.told > before)
        #expect(page == ["title Made for a Test", "line A Made-up Album", "line A Made-up Station", "title Playlists", "own The First Playlist"])
    }

    @Test func thePlaylistsAnswerForTenMinutes() {
        remote.connect()
        controller.shelvesShown()
        remote.pass(5_000)
        remote.answer("playlists", own("The First Playlist"))
        controller.shelvesHidden()
        remote.pass(60_000)
        remote.device.today += 599_999
        controller.shelvesShown()
        #expect(remote.asked("playlists").isEmpty)
        controller.shelvesHidden()
        remote.device.today += 1
        controller.shelvesShown()
        #expect(remote.asked("playlists").count == 1)
        #expect(page.contains("own The First Playlist"))
    }

    @Test func aCommandOfTheListenersPutsThemOff() {
        remote.connect()
        remote.pass(60_000)
        controller.transport(.next)
        controller.shelvesShown()
        remote.pass(3_000)
        controller.transport(.next)
        remote.pass(4_999)
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(1)
        #expect(remote.asked("playlists").count == 1)
    }

    @Test func aChoiceAStarAndAnAdditionPutThemOffToo() {
        let song = Entry.read(Listed.song("Second Song", 2))
        let commands: [(String, (Controller) -> Void)] = [
            ("play", { $0.play(song) }), ("playNext", { $0.playNext(song) }), ("favorite", { $0.favorite(true) }),
            ("addToPlaylist", { $0.add("track-1", to: .read(Listed.playlist("The First Playlist"))) }), ("shuffle", { $0.shuffle(true) })
        ]
        for (type, command) in commands {
            let remote = HandRemote()
            remote.connect()
            remote.pass(60_000)
            command(remote.controller)
            // It has ended at once, and the page comes on show with nothing under way.
            remote.refuse(type, Errors.musicRefused, "Music shows a message at the Mac.")
            remote.controller.shelvesShown()
            remote.pass(4_999)
            #expect(remote.asked("playlists").isEmpty, "\(type)")
            remote.pass(1)
            #expect(remote.asked("playlists").count == 1, "\(type)")
        }
    }

    @Test func whileTheyAreOnTheirWayNoOtherAskingIsBegun() {
        remote.connect()
        controller.shelvesShown()
        remote.pass(5_000)
        controller.transport(.next)
        controller.shelvesHidden()
        controller.shelvesShown()
        remote.refuse("playlists", Errors.musicTimeout, "Music did not answer.")
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty, "What did not come is not asked for by the clock.")
    }

    @Test func withNoConnectionTheyAreNotAskedFor() {
        remote.connect()
        remote.pass(60_000)
        remote.lose()
        controller.shelvesShown()
        #expect(!controller.playlistsFailed)
        #expect(controller.playlistsSaid == nil)
        remote.pass(500)
        remote.greet()
        remote.pass(4_999)
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(1)
        #expect(remote.asked("playlists").count == 1)
    }

    @Test func theyAreNotAskedForWhileAChoiceIsUnderWay() {
        remote.connect()
        controller.shelvesShown()
        controller.play(.read(Listed.song("First Song")))
        remote.answer("play")
        remote.stage("starting")
        remote.pass(20_000)
        #expect(remote.asked("playlists").isEmpty)
        remote.stage("playing")
        remote.pass(2_000)
        #expect(remote.asked("playlists").count == 1)
    }

    @Test func aPageThatCameOnShowAnewWaitsAnew() {
        remote.connect()
        remote.pass(60_000)
        controller.play(.read(Listed.song("First Song")))
        remote.answer("play")
        remote.stage("starting")
        remote.pass(6_000)
        controller.shelvesShown()
        remote.pass(1_000)
        controller.shelvesHidden()
        controller.shelvesShown()
        remote.stage("playing")
        remote.pass(1_999)
        #expect(remote.asked("playlists").isEmpty, "The first look was put off by two seconds, and does not count any more.")
        remote.pass(1)
        #expect(remote.asked("playlists").count == 1)
    }

    @Test func aPageThatHasGoneAsksForNone() {
        remote.connect()
        controller.shelvesShown()
        controller.shelvesHidden()
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty)
    }

    @Test func thePlaylistsOfTheLastStartAreThereWithNothingAsked() async {
        remote.connect()
        controller.shelvesShown()
        remote.pass(5_000)
        remote.answer("playlists", own("The First Playlist", "The Second Playlist"))
        await remote.startAgain()
        #expect(page == ["title Playlists", "own The First Playlist", "own The Second Playlist"], "They are there before the connection is.")
        remote.connect()
        controller.shelvesShown()
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty)
        remote.device.today += 600_000
        controller.shelvesHidden()
        controller.shelvesShown()
        #expect(remote.asked("playlists").count == 1, "They are ten minutes old.")
    }

    @Test func thePlaylistsOfAnotherHelperAreNotShownAtTheNextStart() async {
        remote.connect()
        controller.go(to: .playlists)
        remote.answer("playlists", own("The First Playlist"))
        remote.device.store.pairing?.certificate = Fingerprint(parsing: String(repeating: "cd", count: 32))!
        await remote.startAgain()
        #expect(controller.playlists == nil)
    }

    // MARK: The list of playlists

    @Test func theListOfPlaylistsAsksEachTimeItComesInFront() {
        remote.connect()
        controller.shelvesShown()
        controller.go(to: .playlists)
        #expect(controller.playlistsAsking)
        #expect(controller.playlists == nil)
        remote.answer("playlists", own("The First Playlist"))
        #expect(!controller.playlistsAsking)
        #expect(controller.playlists?.map(\.title) == ["The First Playlist"])
        controller.go(to: .library)
        controller.go(to: .playlists)
        #expect(remote.asked("playlists").count == 1)
        #expect(controller.playlists?.count == 1, "They stay on show while they are asked for again.")
        controller.go(to: .playlists)
        controller.shelvesShown()
        #expect(remote.asked("playlists").count == 1, "One asking is under way.")
        remote.answer("playlists", own("The First Playlist"))
        controller.go(to: .playlists)
        #expect(remote.asked("playlists").isEmpty, "It is in front already.")
        controller.shelvesHidden()
        controller.shelvesShown()
        #expect(remote.asked("playlists").count == 1, "They may have changed at the Mac.")
    }

    @Test func aLibraryWithNoPlaylistsSaysSo() {
        remote.connect()
        controller.shelvesShown()
        controller.go(to: .playlists)
        remote.answer("playlists", own())
        #expect(controller.playlistsSaid == "The library has no playlists of the listener's own.")
        #expect(!controller.playlistsFailed)
    }

    @Test func playlistsThatDidNotComeAreAskedForAgain() {
        remote.connect()
        controller.shelvesShown()
        controller.go(to: .playlists)
        remote.refuse("playlists", Errors.musicTimeout, "Music did not answer.")
        #expect(controller.playlistsSaid == "Music did not answer.")
        #expect(controller.playlistsFailed)
        controller.again()
        #expect(controller.playlistsSaid == nil)
        remote.answer("playlists")
        #expect(controller.playlistsSaid == "The helper's answer had no list in it.")
        #expect(controller.playlistsFailed)
        controller.again()
        remote.lose()
        #expect(controller.playlistsSaid == "Not connected to the helper.")
        remote.pass(500)
        remote.greet(.closed)
        #expect(remote.asked("playlists").count == 1, "Also where Music is closed: there is a connection again.")
        #expect(controller.playlistsSaid == nil)
    }

    @Test func playlistsThatMusicWasNotThereForAreAskedForWhenItIsBack() {
        remote.connect(.closed)
        controller.shelvesShown()
        controller.go(to: .playlists)
        remote.refuse("playlists", Errors.musicNotRunning, "Music is not open on the Mac.")
        remote.tell(.nothing)
        #expect(remote.asked("playlists").count == 1)
        #expect(controller.playlistsSaid == nil)
    }

    @Test func aMusicThatIsBackIsAskedNothingWhileNobodyLooksAtTheLists() {
        remote.connect(.closed)
        controller.shelvesShown()
        controller.go(to: .playlists)
        remote.refuse("playlists", Errors.musicNotRunning, "Music is not open on the Mac.")
        controller.shelvesHidden()
        remote.tell(Playing())
        #expect(remote.asked("playlists").isEmpty)
    }

    @Test func theStartPageAsksForItsPlaylistsAgainWhenMusicIsBack() {
        remote.connect(.closed)
        controller.shelvesShown()
        remote.pass(5_000)
        remote.refuse("playlists", Errors.musicNotRunning, "Music is not open on the Mac.")
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty)
        remote.tell(Playing())
        #expect(remote.asked("playlists").count == 1)
    }

    // MARK: The words over the list

    @Test func overTheListItIsSaidHowToSearchWhatIsOnItsWayAndWhatWentWrong() {
        func says(_ words: String, failed: Bool = false) -> Bool { controller.shelfSaid == .init(words: words, failed: failed) }
        remote.connect()
        controller.shelvesShown()
        #expect(says("Asking the helper…"))
        remote.refuse("home", Errors.homeNotAllowed, "Apple Music's Home is off at the Mac.")
        #expect(says("Search Apple Music for songs or albums."), "Why there is no Home is said at the end of the page.")
        controller.typed("made up")
        #expect(says("Searching…"))
        remote.pass(SearchWatch.pause)
        remote.refuse("search", Errors.searchUnavailable, "Apple's search did not answer.")
        #expect(says("Apple's search did not answer.", failed: true))
        controller.again()
        remote.answer("search", ["results": [.object(Listed.song("First Song"))]])
        #expect(controller.shelfSaid == nil)
        controller.typed("m")
        #expect(says("Search Apple Music for songs or albums."), "It is too little to search for.")
        controller.go(to: .library)
        #expect(says("Searching…"), "One letter that was typed before is searched for when the list is chosen.")
        controller.typed("")
        #expect(controller.shelfSaid == nil, "The library has its own lists.")
        controller.go(to: .playlists)
        #expect(says("Asking the helper…"))
        remote.answer("playlists", own("The First Playlist"))
        #expect(controller.shelfSaid == nil)
        controller.again()
        #expect(controller.shelfSaid == nil, "The playlists on show stay while they are asked for again.")
    }

    // MARK: Behind Now Playing

    /// On a phone the library stands behind Now Playing and is there all the same. On a tablet it is beside it.
    @Test func behindNowPlayingNothingIsAskedForUntilTheLibraryIsInSight() {
        remote.connect()
        controller.library(covered: true)
        controller.shelvesShown()
        #expect(remote.asked("home").isEmpty)
        let album = controller.open(.read(Listed.album("A Made-up Album")))
        controller.shown(album)
        remote.refuse("album", Errors.searchUnavailable, "Apple's search did not answer.")
        let list = controller.open(.songs)
        controller.shown(list)
        remote.refuse("library", Errors.musicTimeout, "Music did not answer.")
        remote.reconnect()
        remote.pass(60_000)
        for type in ["home", "playlists", "album", "library"] { #expect(remote.asked(type).isEmpty, "\(type)") }
        controller.library(covered: false)
        for type in ["home", "playlists", "album", "library"] { #expect(remote.asked(type).count == 1, "\(type)") }
        controller.library(covered: false)
        #expect(remote.asked("album").count == 1, "Nothing has changed.")
    }
}
