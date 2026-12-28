// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// The search field over Apple Music and over the listener's library, and what is found.
@MainActor @Suite struct SearchingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    /// The lists are on show, and the connection stands.
    private func begin(_ shelf: Controller.Shelf = .appleMusic) {
        remote.connect()
        controller.shelvesShown()
        controller.go(to: shelf)
    }

    private func results(_ titles: String...) -> JSONObject { ["results": .list(titles.map { .object(Listed.song($0)) })] }
    private var found: [String]? { controller.found?.map(\.title) }

    // MARK: Apple Music

    @Test func typingIsSearchedForOnceItPauses() {
        begin()
        controller.typed("ma")
        remote.pass(200)
        controller.typed("made")
        remote.pass(399)
        #expect(remote.asked("search").isEmpty)
        #expect(controller.searching, "It waits to be sent, and the screen may say so.")
        remote.pass(1)
        #expect(remote.asked("search").count == 1)
        #expect(remote.asked("search", ["text": "made", "scope": "catalog", "kind": "songs", "limit": 50]).count == 1)
        #expect(controller.found == nil)
        remote.answer("search", results("First Song", "Second Song"))
        #expect(found == ["First Song", "Second Song"])
        #expect(!controller.searching)
        #expect(controller.searchSaid == nil)
    }

    @Test func aSubmittedSearchGoesOutAtOnceAndOnlyOnce() {
        begin()
        controller.typed("made")
        controller.submitted("made")
        #expect(remote.asked("search").count == 1)
        remote.pass(1_000)
        controller.submitted("made")
        #expect(remote.asked("search").count == 1)
    }

    @Test func oneLetterIsSearchedForOnlyWhenItIsSubmitted() {
        begin()
        controller.typed("m")
        remote.pass(1_000)
        #expect(remote.asked("search").isEmpty)
        controller.submitted("m")
        #expect(remote.asked("search").count == 1)
    }

    @Test func anAnswerToAnEarlierSearchIsNotShown() {
        begin()
        controller.submitted("one")
        controller.submitted("two")
        remote.answer("search", results("Found for One"), to: ["text": "one"])
        #expect(found == nil)
        #expect(controller.searching)
        remote.answer("search", results("Found for Two"), to: ["text": "two"])
        #expect(found == ["Found for Two"])
    }

    @Test func aSearchThatFindsNothingSaysSoAndIsNoFault() {
        begin()
        controller.submitted("nothing like it")
        remote.answer("search", results().merging(["originals": true]) { $1 })
        #expect(controller.searchSaid == "No songs were found in Apple Music for \"nothing like it\".")
        #expect(!controller.searchFailed)
        controller.submitted("nor this")
        remote.answer("search", results())
        #expect(controller.searchSaid == Says.nothingFound("nor this", .catalog, .songs), "The helper did not say that it looked for the explicit ones.")
        #expect(controller.searchSaid?.hasSuffix("Look for the artist to find them.") == true)
        controller.submitted("something")
        #expect(controller.searchSaid == nil, "The words of the last search go with the next one.")
    }

    @Test func anEmptiedFieldTakesTheResultsAway() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.typed("")
        #expect(found == nil)
        #expect(controller.atHome)
        #expect(!controller.searching)
    }

    @Test func anotherKindIsSearchedForAtOnceAndTheSongsGo() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.choose(.albums)
        #expect(found == nil, "Songs are not shown as albums.")
        #expect(remote.asked("search", ["text": "made", "kind": "albums"]).count == 1)
        controller.choose(.albums)
        #expect(remote.asked("search").count == 1)
    }

    @Test func theListAndTheKindInFrontAreNotChosenAnew() {
        begin()
        controller.typed("made")
        controller.choose(.songs)
        controller.go(to: .appleMusic)
        #expect(remote.asked("search").isEmpty, "Typing has not paused yet.")
        remote.pass(400)
        #expect(remote.asked("search").count == 1)
    }

    @Test func thePlaylistsAreNotSearchedAndTheWordsWaitForAListThatIs() {
        begin(.playlists)
        controller.submitted("made")
        controller.typed("made up")
        remote.pass(1_000)
        #expect(remote.asked("search").isEmpty)
        controller.go(to: .library)
        #expect(remote.asked("search", ["scope": "library", "text": "made up"]).count == 3)
    }

    @Test func moreOfTheSameWordsLeavesWhatWasFoundOnShow() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.typed("made up")
        remote.pass(400)
        #expect(found == ["First Song"], "What was found stays until the next answer.")
        remote.answer("search", results("Second Song"))
        #expect(found == ["Second Song"])
    }

    // MARK: The library

    @Test func theLibraryIsSearchedForSongsAlbumsAndArtistsAndShownWhenAllHaveCome() {
        begin(.library)
        controller.submitted("made")
        #expect(remote.asked("search", ["scope": "library"]).map { $0["kind"] } == ["songs", "albums", "artists"])
        remote.answer("search", ["results": [.object(Listed.part("artist", "The Made-up Quartet"))]], to: ["kind": "artists"])
        remote.answer("search", results("First Song"), to: ["kind": "songs"])
        #expect(found == nil)
        #expect(controller.searching)
        remote.answer("search", ["results": [.object(Listed.part("album", "A Made-up Album"))]], to: ["kind": "albums"])
        #expect(found == ["First Song"])
        #expect(controller.foundAlbums?.map(\.title) == ["A Made-up Album"])
        #expect(controller.foundArtists?.map(\.title) == ["The Made-up Quartet"])
        #expect(!controller.searching)
    }

    @Test func aHelperThatSearchesTheLibraryForSongsAloneShowsItsSongs() {
        begin(.library)
        controller.submitted("made")
        remote.answer("search", results("First Song"), to: ["kind": "songs"])
        remote.refuse("search", Errors.badRequest, "The library is searched for songs.", to: ["kind": "albums"])
        remote.refuse("search", Errors.badRequest, "The library is searched for songs.", to: ["kind": "artists"])
        #expect(found == ["First Song"])
        #expect(controller.foundAlbums == nil)
        #expect(controller.foundArtists == nil)
        #expect(controller.searchSaid == nil)
        #expect(!controller.searchFailed)
    }

    @Test func aSearchOfTheLibraryThatFindsNothingSaysWhatWasLookedFor() {
        begin(.library)
        controller.submitted("made")
        for kind in ["songs", "albums", "artists"] { remote.answer("search", results(), to: ["kind": .text(kind)]) }
        #expect(controller.searchSaid == "Nothing was found in the library for \"made\".")
        controller.submitted("other")
        remote.answer("search", results(), to: ["kind": "songs"])
        remote.refuse("search", Errors.badRequest, "The library is searched for songs.", to: ["kind": "albums"])
        remote.refuse("search", Errors.badRequest, "The library is searched for songs.", to: ["kind": "artists"])
        #expect(controller.searchSaid == "No songs were found in the library for \"other\".")
    }

    @Test func aSearchOfTheLibraryThatFindsAnAlbumAloneHasFoundSomething() {
        begin(.library)
        controller.submitted("made")
        remote.answer("search", results(), to: ["kind": "songs"])
        remote.answer("search", ["results": [.object(Listed.part("album", "A Made-up Album"))]], to: ["kind": "albums"])
        remote.answer("search", results(), to: ["kind": "artists"])
        #expect(found == [])
        #expect(controller.foundAlbums?.map(\.title) == ["A Made-up Album"])
        #expect(controller.searchSaid == nil)
    }

    @Test func whatAppleMusicHasIsNotShownAsWhatTheLibraryHas() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.go(to: .library)
        #expect(found == nil)
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
    }

    // MARK: From the one to the other

    /// The library answers the three searches for the words in the field.
    private func answerFromTheLibrary(_ title: String) {
        for kind in ["songs", "albums", "artists"] { remote.answer("search", kind == "songs" ? results(title) : results(), to: ["scope": "library", "kind": .text(kind)]) }
    }

    @Test func whatWasFoundInTheOneIsStillThereAfterALookAtTheOther() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("From Apple Music"))
        controller.go(to: .library)
        answerFromTheLibrary("From the Library")
        #expect(found == ["From the Library"])
        #expect(controller.finding(in: .catalog).lines?.map(\.title) == ["From Apple Music"], "Its list may still be in sight as the next comes.")
        controller.go(to: .appleMusic)
        #expect(found == ["From Apple Music"])
        controller.go(to: .playlists)
        controller.go(to: .library)
        #expect(found == ["From the Library"])
        #expect(controller.foundAlbums == [])
        #expect(remote.asked("search").isEmpty, "Neither was searched again.")
        #expect(!controller.searching)
    }

    @Test func whatWasFoundForOtherWordsIsNotShownInTheOther() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("From Apple Music"))
        controller.go(to: .library)
        controller.submitted("other")
        controller.go(to: .appleMusic)
        #expect(found == nil)
        #expect(remote.asked("search", ["scope": "catalog", "text": "other"]).count == 1)
        controller.go(to: .library)
        controller.typed("")
        controller.go(to: .appleMusic)
        #expect(controller.atHome)
        #expect(!controller.searching)
        remote.answer("search", results("Found for Other"), to: ["scope": "catalog"])
        #expect(found == nil, "Nothing is searched for any more.")
    }

    @Test func aSearchOnItsWayIsAnsweredThoughTheOtherIsInFront() {
        begin()
        controller.submitted("made")
        controller.go(to: .library)
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        remote.answer("search", results("From Apple Music"), to: ["scope": "catalog"])
        #expect(found == nil, "The library has not answered.")
        #expect(controller.searching)
        controller.go(to: .appleMusic)
        #expect(found == ["From Apple Music"])
        #expect(!controller.searching)
        #expect(remote.asked("search", ["scope": "catalog"]).isEmpty)
    }

    @Test func aSearchOnItsWayIsStillSaidToBeAfterALookAtTheOther() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.submitted("made up")
        #expect(controller.searching)
        controller.go(to: .library)
        controller.go(to: .appleMusic)
        #expect(controller.found == nil, "It was found for other words.")
        #expect(controller.searching)
        #expect(controller.shelfSaid == .init(words: "Searching…", failed: false))
        #expect(remote.asked("search", ["scope": "catalog", "text": "made up"]).count == 1, "It is not sent again.")
        remote.answer("search", results("Second Song"), to: ["scope": "catalog"])
        #expect(controller.found?.map(\.title) == ["Second Song"])
        #expect(!controller.searching)
        #expect(controller.shelfSaid == nil)
    }

    @Test func wordsTypedJustBeforeAnotherListIsChosenAreSearchedForThereAlone() {
        begin()
        controller.typed("made")
        controller.go(to: .library)
        remote.pass(1_000)
        #expect(remote.asked("search", ["scope": "catalog"]).isEmpty)
        #expect(remote.asked("search", ["scope": "library", "text": "made"]).count == 3)
        controller.go(to: .appleMusic)
        #expect(remote.asked("search", ["scope": "catalog", "text": "made"]).count == 1)
    }

    @Test func aSearchToldToWaitIsNotSentWhileItsListIsNotInFront() {
        begin()
        controller.submitted("made")
        remote.refuse("search", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 12)
        controller.go(to: .library)
        #expect(remote.asked("search", ["scope": "library"]).count == 3, "The limit is Apple's, and not the library's.")
        remote.pass(5_000)
        controller.go(to: .appleMusic)
        #expect(remote.asked("search", ["scope": "catalog"]).isEmpty)
        #expect(controller.searching)
        controller.go(to: .playlists)
        remote.pass(20_000)
        #expect(remote.asked("search", ["scope": "catalog"]).isEmpty)
        controller.go(to: .appleMusic)
        #expect(remote.asked("search", ["scope": "catalog"]).count == 1)
        // It is told so while the library is in front.
        controller.go(to: .library)
        remote.refuse("search", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 12, to: ["scope": "catalog"])
        remote.pass(12_000)
        #expect(remote.asked("search", ["scope": "catalog"]).isEmpty)
        controller.go(to: .appleMusic)
        #expect(remote.asked("search", ["scope": "catalog"]).count == 1)
    }

    @Test func aSearchThatWentWrongInTheOneIsMadeAgainOnTheWayBack() {
        begin(.library)
        controller.submitted("made")
        controller.go(to: .appleMusic)
        remote.lose()
        #expect(controller.finding(in: .library).failed)
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("search", ["scope": "library"]).isEmpty)
        controller.go(to: .library)
        #expect(remote.asked("search", ["scope": "library"]).count == 3)
        #expect(controller.searchSaid == nil)
    }

    @Test func aLibrarySearchThatMusicWasNotThereForIsSentAgainWhenMusicIsBack() {
        remote.connect(.closed)
        controller.shelvesShown()
        controller.go(to: .library)
        controller.submitted("made")
        for kind in ["songs", "albums", "artists"] {
            remote.refuse("search", Errors.musicNotRunning, "Music is not open on the Mac.", to: ["kind": .text(kind)])
        }
        #expect(controller.searchFailed)
        #expect(controller.searchSaid == "Music is not open on the Mac.")
        remote.tell(Playing())
        #expect(remote.asked("search").count == 3)
        #expect(controller.searchSaid == nil)
        for kind in ["songs", "albums", "artists"] {
            remote.refuse("search", Errors.musicTimeout, "Music did not answer.", to: ["kind": .text(kind)])
        }
        remote.tell(.second)
        #expect(remote.asked("search").isEmpty, "Music was there already.")
    }

    @Test func aMusicThatDoesNotAnswerIsNotBackYet() {
        let quiet = Playing(notices: [Notices.musicNotAnswering])
        remote.connect(quiet)
        controller.shelvesShown()
        controller.go(to: .library)
        controller.submitted("made")
        for kind in ["songs", "albums", "artists"] {
            remote.refuse("search", Errors.musicTimeout, "Music did not answer.", to: ["kind": .text(kind)])
        }
        remote.tell(quiet)
        #expect(remote.asked("search").isEmpty)
        remote.tell(Playing())
        #expect(remote.asked("search").count == 3)
    }

    // MARK: Artists

    @Test func aHelperThatFindsNoArtistsIsSaidInPlainWords() {
        begin()
        controller.choose(.artists)
        controller.submitted("the made-up quartet")
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
        #expect(controller.searchSaid == "The helper on the Mac does not find artists yet. It finds songs and albums.")
        #expect(!controller.searchFailed)
        #expect(controller.kind == .artists)
        controller.again()
        #expect(remote.asked("search").isEmpty, "The same helper is not asked the same again.")
    }

    @Test func theHelperBehindTheNextConnectionIsAskedForArtistsAgain() {
        begin()
        controller.choose(.artists)
        controller.submitted("the made-up quartet")
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
        remote.reconnect()
        #expect(controller.searchSaid == nil)
        #expect(remote.asked("search", ["kind": "artists"]).count == 1)
        remote.answer("search", ["results": [.object(Listed.artist("The Made-up Quartet"))]])
        #expect(found == ["The Made-up Quartet"])
    }

    @Test func moreByThisArtistSearchesAppleMusicForTheArtist() {
        begin(.playlists)
        controller.albums(by: "The Made-up Quartet")
        #expect(controller.shelf == .appleMusic)
        #expect(controller.sought == "The Made-up Quartet")
        #expect(controller.kind == .artists)
        #expect(remote.asked("search", ["text": "The Made-up Quartet", "kind": "artists", "scope": "catalog"]).count == 1)
        remote.answer("search", ["results": [.object(Listed.artist("The Made-up Quartet"))]])
        #expect(found == ["The Made-up Quartet"])
    }

    @Test func moreByThisArtistFindsAlbumsWhereTheHelperFindsNoArtists() {
        begin()
        controller.albums(by: "The Made-up Quartet")
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
        #expect(controller.kind == .albums)
        #expect(remote.asked("search", ["text": "The Made-up Quartet", "kind": "albums"]).count == 1)
        #expect(controller.searchSaid == nil)
        // The helper is known by now, and the next one goes to the albums at once.
        controller.albums(by: "The Other Quartet")
        #expect(remote.asked("search", ["kind": "artists"]).isEmpty)
        #expect(remote.asked("search", ["text": "The Other Quartet", "kind": "albums"]).count == 1)
    }

    /// The field is told of the words it was given, as if they had been typed.
    @Test func theArtistsNameInTheFieldIsNoTypingOfTheListeners() {
        begin()
        controller.albums(by: "The Made-up Quartet")
        controller.typed("The Made-up Quartet")
        remote.pass(400)
        #expect(remote.asked("search").count == 1)
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
        #expect(controller.kind == .albums)
    }

    /// Once a list or a kind was chosen the search is the listener's own again, and stays one for artists.
    @Test func aListOrAKindChosenMakesTheSearchTheListenersOwn() {
        begin()
        controller.albums(by: "The Made-up Quartet")
        controller.go(to: .library)
        controller.go(to: .appleMusic)
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.", to: ["scope": "catalog"])
        #expect(controller.kind == .artists)
        #expect(controller.searchSaid == Says.artistsOlderHelper)
        remote.reconnect()
        controller.albums(by: "The Other Quartet")
        controller.choose(.songs)
        remote.passOver()
        controller.choose(.artists)
        remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
        #expect(controller.kind == .artists)
    }

    @Test func aSearchTheListenerTypedForArtistsIsNotMadeOneForAlbums() {
        begin()
        for submits in [false, true] {
            controller.albums(by: "The Made-up Quartet")
            remote.passOver()
            if submits { controller.submitted("a third quartet") } else { controller.typed("the other quartet") }
            remote.pass(400)
            remote.refuse("search", Errors.badRequest, "A search is for songs or albums.")
            #expect(controller.kind == .artists)
            #expect(remote.asked("search").isEmpty)
            #expect(controller.searchSaid == Says.artistsOlderHelper)
            // The helper behind the next connection may find them.
            remote.reconnect()
        }
    }

    // MARK: What an answer did not have yet

    /// The answer of a helper that had no time to look for the explicit songs, and says when the same search has them.
    private func unfinished(_ titles: String..., in seconds: Int = 3) -> JSONObject {
        ["results": .list(titles.enumerated().map { .object(Listed.song($1, $0 + 1)) }), "retryAfter": .whole(seconds)]
    }

    private func finished(_ titles: String...) -> JSONObject {
        ["results": .list(titles.enumerated().map { .object(Listed.song($1, $0 + 1)) }), "originals": true]
    }

    @Test func whatAnAnswerDidNotHaveComesByItselfAndNobodyIsTold() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished("The Clean One"))
        #expect(found == ["The Clean One"])
        remote.pass(2_999)
        #expect(remote.asked("search").isEmpty)
        let told = remote.told
        remote.pass(1)
        #expect(remote.asked("search", ["text": "made", "kind": "songs", "scope": "catalog"]).count == 1)
        #expect(!controller.searching)
        #expect(controller.searchSaid == nil)
        #expect(found == ["The Clean One"], "It stays on show until the answer is there.")
        #expect(remote.told == told)
        remote.answer("search", finished("The Original", "The Clean One"))
        #expect(found == ["The Original", "The Clean One"])
        remote.pass(120_000)
        #expect(remote.asked("search").isEmpty)
    }

    @Test func aSearchThatFoundNothingAtFirstMayFindSomethingByItself() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished())
        #expect(controller.searchSaid == Says.nothingFound("made", .catalog, .songs))
        #expect(controller.finding.brought == nil)
        remote.pass(3_000)
        #expect(controller.searchSaid == Says.nothingFound("made", .catalog, .songs))
        remote.answer("search", finished("The Original"))
        #expect(found == ["The Original"])
        #expect(controller.searchSaid == nil)
        #expect(controller.finding.brought?.text == "made", "It is news, though the words are the same.")
    }

    @Test func aSearchSentAgainThatBringsNothingChangesNothingAndIsTriedThreeTimes() {
        begin()
        // What becomes of it, and how long the next try waits then.
        let endings: [(String, Int, () -> Void)] = [
            ("refused with a wait", 12, { [remote] in
                remote.refuse("search", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 12)
            }),
            ("refused", SearchWatch.usualWait, { [remote] in
                remote.refuse("search", Errors.searchUnavailable, "Apple's search did not answer.")
            }),
            ("answered with no list", SearchWatch.usualWait, { [remote] in remote.answer("search") }),
        ]
        for (ending, wait, ends) in endings {
            controller.submitted("made \(ending)")
            remote.answer("search", unfinished("The Clean One"))
            remote.pass(3_000)
            for time in 1...3 {
                #expect(remote.asked("search").count == 1, "\(ending), \(time)")
                let told = remote.told
                ends()
                #expect(found == ["The Clean One"], "\(ending), \(time)")
                #expect(controller.searchSaid == nil, "\(ending), \(time)")
                #expect(!controller.searchFailed && !controller.searching, "\(ending), \(time)")
                #expect(remote.told == told, "\(ending), \(time)")
                remote.pass(wait * 1_000 - 1)
                #expect(remote.asked("search").isEmpty, "\(ending), \(time)")
                remote.pass(1)
            }
            remote.pass(120_000)
            #expect(remote.asked("search").isEmpty, "\(ending)")
        }
    }

    @Test func aSearchSentAgainTakesNothingAway() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished("The Clean One"))
        remote.pass(3_000)
        let told = remote.told
        remote.answer("search", unfinished())
        #expect(found == ["The Clean One"], "Apple's search gave nothing this time.")
        #expect(controller.searchSaid == nil)
        #expect(remote.told == told)
        // There may still be more to come.
        remote.pass(3_000)
        remote.answer("search", finished("The Original", "The Clean One"))
        #expect(found == ["The Original", "The Clean One"])
    }

    @Test func aHandsetLockedWhileASearchIsSentAgainStillGetsWhatWasMissing() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished("The Clean One"))
        remote.pass(3_000)
        #expect(remote.asked("search").count == 1)
        controller.hidden()
        remote.pass(600_000)
        controller.shown()
        remote.greet()
        #expect(remote.asked("search", ["text": "made", "scope": "catalog"]).count == 1)
        #expect(found == ["The Clean One"])
        remote.answer("search", finished("The Original", "The Clean One"))
        #expect(found == ["The Original", "The Clean One"])
    }

    @Test func whereNothingWasFoundWhatComesIsShownWhereverTheListIs() {
        begin()
        controller.foundTakesLines(false)
        controller.submitted("made")
        remote.answer("search", unfinished())
        remote.pass(3_000)
        remote.answer("search", unfinished("The Original"))
        #expect(found == ["The Original"], "There was no line that could have moved.")
        // Now there is one.
        remote.pass(3_000)
        remote.answer("search", finished("Another", "The Original"))
        #expect(found == ["The Original"])
        controller.foundTakesLines(true)
        #expect(found == ["Another", "The Original"])
    }

    @Test func whatIsMissingIsNotAskedForBehindSomethingElse() {
        begin()
        func looksElsewhere(_ away: () -> Void, _ back: () -> Void, _ place: String) {
            controller.submitted("made \(place)")
            remote.answer("search", unfinished("The Clean One"))
            away()
            remote.pass(30_000)
            #expect(remote.asked("search", ["scope": "catalog"]).isEmpty, "\(place)")
            back()
            #expect(remote.asked("search", ["scope": "catalog", "text": .text("made \(place)")]).count == 1, "\(place)")
            #expect(found == ["The Clean One"], "\(place)")
            remote.answer("search", finished("The Original", "The Clean One"), to: ["scope": "catalog"])
            #expect(found?.count == 2, "\(place)")
            remote.passOver()
        }
        looksElsewhere({ controller.library(covered: true) }, { controller.library(covered: false) }, "behind Now Playing")
        looksElsewhere({ controller.go(to: .playlists) }, { controller.go(to: .appleMusic) }, "behind the playlists")
        looksElsewhere({ controller.go(to: .library) }, { controller.go(to: .appleMusic) }, "behind the library")
        looksElsewhere({ controller.shelvesHidden() }, { controller.shelvesShown() }, "behind an album")
        // The next try for a connection is the one the helper answers.
        func answersTheNextTry() {
            let tries = remote.line.opened
            while remote.line.opened == tries { remote.pass(100) }
            remote.greet()
        }
        looksElsewhere({ remote.lose() }, answersTheNextTry, "with no connection")
    }

    @Test func linesThatComeByThemselvesWaitUntilTheListIsAtItsTop() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished("The Clean One", "Another"))
        controller.foundTakesLines(false)
        remote.pass(3_000)
        let told = remote.told
        remote.answer("search", finished("The Original", "Another", "The Clean One"))
        #expect(found == ["The Clean One", "Another"], "Nothing moves under whoever reads further down.")
        #expect(remote.told == told)
        #expect(controller.linesCame == 0)
        controller.foundTakesLines(false)
        #expect(found?.count == 2)
        controller.foundTakesLines(true)
        #expect(found == ["The Original", "Another", "The Clean One"])
        #expect(controller.linesCame == 1)
        #expect(remote.told > told)
        // That was all, and at its top again the list has nothing more to take.
        controller.foundTakesLines(false)
        controller.foundTakesLines(true)
        #expect(controller.linesCame == 1)
    }

    @Test func atItsTopTheListTakesLinesAtOnceAndTheSameOnesAreNoNews() {
        begin()
        controller.submitted("made")
        remote.answer("search", unfinished("The Clean One"))
        remote.pass(3_000)
        remote.answer("search", unfinished("The Clean One"))
        #expect(controller.linesCame == 0)
        remote.pass(3_000)
        remote.answer("search", finished("The Original", "The Clean One"))
        #expect(found?.count == 2)
        #expect(controller.linesCame == 1)
        // A search the listener made is not one that comes by itself.
        controller.submitted("something")
        remote.answer("search", finished("First Song"))
        #expect(controller.linesCame == 1)
    }

    @Test func linesThatWaitedAreNotShownForAnotherSearch() {
        begin()
        func waits(_ then: () -> Void, _ place: String) {
            controller.foundTakesLines(true)
            controller.submitted("made \(place)")
            remote.answer("search", unfinished("The Clean One"), to: ["scope": "catalog"])
            controller.foundTakesLines(false)
            remote.pass(3_000)
            remote.answer("search", finished("The Original", "The Clean One"), to: ["scope": "catalog"])
            #expect(found == ["The Clean One"], "\(place)")
            then()
            controller.foundTakesLines(true)
            #expect(found?.contains("The Original") != true, "\(place)")
            remote.passOver()
        }
        waits({ controller.typed("") }, "and the field is emptied")
        waits({ controller.submitted("other words") }, "and another is on its way")
        waits({
            controller.submitted("other words again")
            remote.answer("search", finished("First Song"), to: ["scope": "catalog"])
        }, "and another is answered")
        waits({ controller.choose(controller.kind == .songs ? .albums : .songs) }, "and another kind is searched for")
    }

    // MARK: What goes wrong

    @Test func toldToWaitTheSearchIsSentAgainWhenTheWaitIsOver() {
        begin()
        controller.submitted("made")
        remote.refuse("search", Errors.searchLimited, "Too many searches in a short time.", retryAfter: 12)
        #expect(controller.searchSaid == "Too many searches in a short time. Searching again in 12 seconds.")
        #expect(controller.searchFailed)
        #expect(controller.searching)
        remote.pass(11_999)
        #expect(remote.asked("search").isEmpty)
        remote.pass(1)
        #expect(remote.asked("search", ["text": "made"]).count == 1)
        #expect(controller.searchSaid == nil)
        remote.answer("search", results("First Song"))
        #expect(found == ["First Song"])
        #expect(!controller.searchFailed)
    }

    @Test func aSearchThatWentWrongIsSentAgainWhenTheListenerAsks() {
        begin()
        controller.submitted("made")
        remote.refuse("search", Errors.searchUnavailable, "Apple's search did not answer.")
        #expect(controller.searchSaid == "Apple's search did not answer.")
        #expect(controller.searchFailed)
        #expect(!controller.searching)
        controller.again()
        #expect(remote.asked("search").count == 1)
        remote.pass(13_000)
        #expect(controller.searchSaid == "The helper did not answer.")
        remote.passOver()
        controller.again()
        remote.answer("search")
        #expect(controller.searchSaid == "The helper's answer had no list in it.")
        #expect(controller.searchFailed)
        controller.again()
        #expect(remote.asked("search").count == 1)
    }

    @Test func aSearchThatWasAnsweredIsNotSentAgain() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        controller.again()
        #expect(remote.asked("search").isEmpty)
        #expect(found == ["First Song"])
    }

    @Test func aSearchUnderWayWhenTheConnectionGoesIsSentOnTheNext() {
        begin()
        controller.submitted("made")
        remote.lose()
        #expect(controller.searchSaid == "Not connected to the helper.")
        #expect(!controller.searching)
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("search", ["text": "made"]).count == 1)
        #expect(controller.searchSaid == nil)
    }

    /// For whoever has the screen read out.
    @Test func howMuchWasFoundIsSaid() {
        begin()
        #expect(controller.foundSaid == "")
        controller.submitted("made")
        #expect(controller.foundSaid == "")
        remote.answer("search", results("First Song", "Second Song"))
        #expect(controller.foundSaid == "2 songs")
        controller.go(to: .library)
        #expect(controller.foundSaid == "", "The library has not answered.")
        for kind in ["albums", "artists", "songs"] { remote.answer("search", results("One"), to: ["scope": "library", "kind": .text(kind)]) }
        #expect(controller.foundSaid == "1 artist, 1 album, 1 song")
        controller.submitted("nothing")
        for kind in ["albums", "artists", "songs"] { remote.answer("search", results(), to: ["scope": "library", "kind": .text(kind)]) }
        #expect(controller.foundSaid == "" && controller.searchSaid != nil, "That has words of its own.")
        controller.go(to: .appleMusic)
        controller.typed("")
        #expect(controller.foundSaid == "")
    }

    @Test func behindNowPlayingNothingIsSearchedForOnTheNextConnection() {
        begin()
        controller.submitted("made")
        controller.shelvesHidden()
        remote.reconnect()
        #expect(remote.asked("search").isEmpty)
        controller.shelvesShown()
        #expect(remote.asked("search", ["text": "made"]).count == 1)
    }

    @Test func whatWasFoundStaysOnShowWhileTheConnectionIsAway() {
        begin()
        controller.submitted("made")
        remote.answer("search", results("First Song"))
        remote.reconnect()
        #expect(found == ["First Song"])
        #expect(remote.asked("search").isEmpty)
    }
}
