// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct SearchTests {
    private final class Sent {
        var askings: [SearchWatch.Asking] = []
        var inSight = true
    }

    private let clock = HandClock()
    private let box = Sent()
    private let watch: SearchWatch
    private var sent: [SearchWatch.Asking] { box.askings }

    init() { watch = SearchWatch(clock: clock, inSight: { [box] in box.inSight }) { [box] in box.askings.append($0) } }

    private func songs(_ text: String) -> SearchWatch.Query { SearchWatch.Query(text, .catalog, .songs) }

    /// What was sent, in order, as its words.
    private var texts: [String] { sent.map(\.query.text) }

    @Test func aSearchIsSentWhenTypingHasPausedAndNotForEveryKey() {
        for text in ["ta", "tak", "take", "take ", "take f"] {
            #expect(watch.typed(songs(text)))
            clock.pass(120)
        }
        #expect(texts == [])
        #expect(watch.waiting)
        clock.pass(SearchWatch.pause - 120 - 1)
        #expect(texts == [])
        clock.pass(1)
        #expect(texts == ["take f"])
        #expect(!watch.waiting)
    }

    @Test func aSubmittedSearchIsSentAtOnce() {
        watch.typed(songs("take five"))
        #expect(watch.submitted(songs("take five")))
        #expect(texts == ["take five"])
        // The pause that was running sends nothing more.
        clock.pass(5_000)
        #expect(sent.count == 1)
    }

    @Test func theSameSearchIsNotSentTwice() {
        watch.submitted(songs("take five"))
        watch.submitted(songs("take five"))
        watch.typed(songs("  take five "))
        clock.pass(5_000)
        #expect(sent.count == 1)
        // Another kind or another place is another search.
        watch.submitted(SearchWatch.Query("take five", .catalog, .albums))
        watch.submitted(SearchWatch.Query("take five", .library, .songs))
        #expect(sent.count == 3)
    }

    @Test func theWordsAreSentWithoutTheSpaceAroundThemAndNoLongerThanTheHelperTakes() {
        watch.submitted(songs("  time out  "))
        #expect(texts.last == "time out")
        watch.submitted(songs(String(repeating: "x", count: 500)))
        #expect(texts.last?.count == SearchWatch.longest)
        // The cut is not through the middle of a character. This one is two long.
        watch.submitted(songs("x" + String(repeating: "\u{1D11E}", count: 500)))
        #expect(texts.last == "x" + String(repeating: "\u{1D11E}", count: SearchWatch.longest / 2 - 1))
    }

    @Test func oneLetterIsSearchedForWhenSubmittedAndNotWhileTyping() {
        #expect(!watch.typed(songs("t")))
        clock.pass(5_000)
        #expect(sent.count == 0)
        #expect(watch.submitted(songs("t")))
        #expect(texts == ["t"])
    }

    @Test func withTheFieldEmptiedNothingIsSentAndWhatIsOnItsWayIsDropped() {
        watch.submitted(songs("take five"))
        let asking = sent.last!
        #expect(watch.counts(asking))
        #expect(!watch.typed(songs("")))
        #expect(!watch.counts(asking))
        #expect(!watch.submitted(songs("   ")))
        clock.pass(5_000)
        #expect(sent.count == 1)
        // The same words typed again are a new search.
        watch.submitted(songs("take five"))
        #expect(sent.count == 2)
    }

    @Test func anAnswerToAnEarlierSearchDoesNotCount() {
        watch.submitted(songs("take"))
        let first = sent.last!
        // More is typed, and the first answer comes before the pause is over: it is still the last sent.
        watch.typed(songs("take five"))
        #expect(watch.counts(first))
        clock.pass(SearchWatch.pause)
        #expect(!watch.counts(first))
        #expect(watch.counts(sent.last!))
    }

    @Test func toldToWaitTheSearchIsSentAgainWhenTheWaitIsOver() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last!, seconds: 12)
        #expect(watch.waiting)
        clock.pass(11_999)
        #expect(sent.count == 1)
        clock.pass(1)
        #expect(texts == ["take five", "take five"])
        #expect(watch.counts(sent.last!))
    }

    @Test func anotherSearchAskedForDuringTheWaitIsSentWhenItIsOverAndInItsPlace() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last!, seconds: 12)
        clock.pass(2_000)
        watch.submitted(songs("time out"))
        clock.pass(9_999)
        #expect(sent.count == 1)
        clock.pass(1)
        #expect(texts == ["take five", "time out"])
        clock.pass(60_000)
        #expect(sent.count == 2)
    }

    @Test func aWaitWithNoLengthIsShortAndAnAbsurdOneIsCut() {
        watch.submitted(songs("take five"))
        watch.limited(sent.last!, seconds: nil)
        clock.pass(SearchWatch.usualWait * 1_000)
        #expect(sent.count == 2)
        watch.limited(sent.last!, seconds: 86_400)
        clock.pass(SearchWatch.longestWait * 1_000)
        #expect(sent.count == 3)
    }

    // MARK: What an answer did not have yet

    @Test func aSearchWithMoreToComeIsSentAgainByItselfAndIsNotSaidToWait() {
        watch.submitted(songs("take five"))
        #expect(!sent[0].again)
        watch.unfinished(sent[0], seconds: 3)
        #expect(!watch.waiting, "Nobody is told of it.")
        clock.pass(2_999)
        #expect(sent.count == 1)
        clock.pass(1)
        #expect(texts == ["take five", "take five"])
        #expect(sent[1].again)
        #expect(watch.counts(sent[1]))
        // With all of it there, nothing more is sent.
        clock.pass(120_000)
        #expect(sent.count == 2)
    }

    @Test func aSearchIsSentAgainByItselfThreeTimesAtTheMost() {
        watch.submitted(songs("take five"))
        for number in 0..<10 where number < sent.count {
            watch.unfinished(sent[number], seconds: 3)
            clock.pass(3_000)
        }
        #expect(sent.map(\.again) == [false, true, true, true])
        // Asked for anew by the listener, after another search, it begins from the start.
        watch.submitted(songs("time out"))
        watch.submitted(songs("take five"))
        #expect(sent.last?.again == false)
        watch.unfinished(sent.last!, seconds: 3)
        clock.pass(3_000)
        #expect(sent.count == 7)
        #expect(sent.last?.again == true)
    }

    @Test func whileOtherWordsAreInTheFieldNothingIsSentAgainAndOnceTheyAreGoneItIs() {
        watch.submitted(songs("take"))
        watch.unfinished(sent[0], seconds: 1)
        clock.pass(900)
        watch.typed(songs("take f"))
        clock.pass(200)
        #expect(sent.count == 1, "It is time to, and other words are being typed.")
        watch.typed(songs("take"))
        #expect(texts == ["take", "take"])
        #expect(sent[1].again)
        // Other words that are sent take its place, and nothing is owed to the ones before.
        watch.unfinished(sent[1], seconds: 1)
        watch.submitted(songs("take five"))
        clock.pass(120_000)
        #expect(texts == ["take", "take", "take five"])
    }

    @Test func aSearchWhoseListIsOutOfSightIsSentAgainWhenTheListIsBack() {
        watch.submitted(songs("take five"))
        watch.unfinished(sent[0], seconds: 5)
        box.inSight = false
        watch.rest()
        clock.pass(60_000)
        #expect(sent.count == 1)
        box.inSight = true
        // The list is back with the same words in the field.
        watch.submitted(songs("take five"))
        #expect(sent.count == 2)
        #expect(sent[1].again)

        // Back before it is time to, it waits for the rest of the time.
        watch.unfinished(sent[1], seconds: 5)
        box.inSight = false
        clock.pass(2_000)
        box.inSight = true
        watch.back()
        clock.pass(2_999)
        #expect(sent.count == 2)
        clock.pass(1)
        #expect(sent.count == 3)
    }

    @Test func whatIsSentAgainIsForTheAnswerThatCountsAndEndsWithTheWords() {
        watch.submitted(songs("take"))
        watch.submitted(songs("take five"))
        watch.unfinished(sent[0], seconds: 1)
        clock.pass(60_000)
        #expect(sent.count == 2, "The answer was to an earlier search.")
        watch.unfinished(sent[1], seconds: 1)
        watch.typed(songs(""))
        clock.pass(60_000)
        watch.back()
        #expect(sent.count == 2, "The field was emptied.")
    }

    @Test func aWaitForWhatIsMissingIsNeitherNoneNorAbsurd() {
        for (said, waits) in [(0, 1), (12, 12), (86_400, SearchWatch.longestWait), (nil, SearchWatch.usualWait)] as [(Int?, Int)] {
            watch.submitted(songs("take \(waits)"))
            let before = sent.count
            watch.unfinished(sent.last!, seconds: said)
            clock.pass(waits * 1_000 - 1)
            #expect(sent.count == before, "\(waits)")
            clock.pass(1)
            #expect(sent.count == before + 1, "\(waits)")
        }
    }

    @Test func aSearchThatFailedIsSentAgainWhenAskedForAgain() {
        watch.submitted(songs("take five"))
        watch.failed(sent.last!)
        watch.submitted(songs("take five"))
        #expect(sent.count == 2)
    }

    @Test func toldToWaitWhileAnotherSearchIsTypedOnlyThatOneIsSent() {
        watch.submitted(songs("take"))
        watch.typed(songs("take five"))
        watch.limited(sent.last!, seconds: 12)
        clock.pass(60_000)
        #expect(texts == ["take", "take five"])
    }

    @Test func aWaitToldOfAnEarlierSearchDoesNotBringItBack() {
        watch.submitted(songs("take"))
        watch.submitted(songs("take five"))
        watch.limited(sent[0], seconds: 1)
        clock.pass(60_000)
        #expect(texts == ["take", "take five"])
        #expect(watch.counts(sent[1]))
    }

    @Test func aSearchThatWaitsForItsPauseWaitsAsLongAsTheHelperSays() {
        watch.submitted(songs("take"))
        clock.pass(300)
        watch.typed(songs("take five"))
        clock.pass(100)
        watch.limited(sent.last!, seconds: 12)
        // The pause in the typing is over long before the wait is.
        clock.pass(11_999)
        #expect(texts == ["take"])
        #expect(watch.waiting)
        clock.pass(1)
        #expect(texts == ["take", "take five"])
    }

    @Test func theLibraryIsSearchedWhileAppleMusicHasToWait() {
        let atHome = SearchWatch.Query("take five", .library, .songs)
        watch.submitted(songs("take five"))
        watch.limited(sent.last!, seconds: 12)
        clock.pass(1_000)
        // The limit is Apple's. The helper asks nobody but Music for this one.
        watch.submitted(atHome)
        #expect(sent.last?.query == atHome)
        #expect(!watch.waiting, "The listener looks elsewhere now, and the search of Apple Music is not sent again.")
        clock.pass(1_000)
        watch.submitted(songs("take five"))
        clock.pass(9_999)
        #expect(sent.count == 2, "Back in Apple Music, what is left of the wait still holds.")
        clock.pass(1)
        #expect(sent.last?.query == songs("take five"))
        #expect(sent.count == 3)
    }

    @Test func aSearchOfTheLibraryThatIsBeingTypedIsNotHeldBackByTheWaitOfTheOneBefore() {
        let atHome = SearchWatch.Query("take", .library, .songs)
        watch.submitted(songs("take"))
        watch.typed(atHome)
        watch.limited(sent.last!, seconds: 12)
        clock.pass(SearchWatch.pause)
        #expect(sent.last?.query == atHome)
        clock.pass(60_000)
        #expect(sent.count == 2)
    }

    @Test func whatIsSaidOfASearch() {
        #expect(Says.nothingFound("zzz", .catalog, .songs, originals: true) == "No songs were found in Apple Music for \"zzz\".")
        #expect(Says.nothingFound("zzz", .catalog, .albums, originals: true) == "No albums were found in Apple Music for \"zzz\".")
        // A search of songs or albums that did not look for the explicit ones says so, and where they are.
        #expect(Says.nothingFound("zzz", .catalog, .songs) == "No songs were found in Apple Music for \"zzz\". "
            + "Explicit songs are left out of this search. Look for the artist to find them.")
        #expect(Says.nothingFound("zzz", .catalog, .albums) == "No albums were found in Apple Music for \"zzz\". "
            + "Explicit albums are left out of this search. Look for the artist to find them.")
        #expect(Says.nothingFound("zzz", .catalog, .artists) == "No artists were found in Apple Music for \"zzz\".")
        #expect(Says.nothingFound("zzz", .library, .songs) == "No songs were found in the library for \"zzz\".")
        // A helper that searched the library for artists and albums too found none of the three.
        #expect(Says.nothingFound("zzz", .library, .songs, everyKind: true) == "Nothing was found in the library for \"zzz\".")
        #expect(Says.toSearch(.catalog) == "Search for songs, albums or artists.")
        #expect(Says.toSearch(.library) == "Search the library on the Mac for artists, albums or songs.")
        func limited(_ seconds: Int?) -> RemoteError {
            RemoteError(code: Errors.searchLimited, message: "Too many searches in a short time.", retryAfter: seconds)
        }
        #expect(Says.refused(limited(12)) == "Too many searches in a short time. Searching again in 12 seconds.")
        #expect(Says.refused(limited(1)) == "Too many searches in a short time. Searching again in a second.")
        #expect(Says.refused(limited(nil)) == "Too many searches in a short time.")
        #expect(Says.refused(limited(12), again: Says.askingAgain) == "Too many searches in a short time. Asking again in 12 seconds.")
        // Any other refusal is said in the helper's words as they came.
        let unreached = RemoteError(code: Errors.searchUnavailable, message: "Apple's search cannot be reached.")
        #expect(Says.refused(unreached) == "Apple's search cannot be reached.")
        #expect(Says.unanswered(connected: true) == "The helper did not answer.")
        #expect(Says.unanswered(connected: false) == "Not connected to the helper.")
    }

    @Test func aHelperBuiltBeforeItFoundArtistsIsToldByItsAnswers() {
        // The three answers the protocol gives for such a helper.
        let noArtists = RemoteError(code: Errors.badRequest, message: "search needs a scope of catalog or library and a kind of songs or albums.")
        let songsOnly = RemoteError(code: Errors.badRequest, message: "The library is searched for songs.")
        let noRequest = RemoteError(code: Errors.badRequest, message: "The helper does not know the request \"artist\".")
        #expect(noArtists.isBadRequest)
        #expect(songsOnly.isBadRequest)
        #expect(!noArtists.isUnknownRequest)
        #expect(noRequest.isUnknownRequest)
        // An artist's albums that such a helper does not list are said in the app's words, and any other refusal in the helper's.
        #expect(Says.unlistedArtist(noRequest) == Says.artistOlderHelper)
        let noArtist = RemoteError(code: Errors.badRequest, message: "Apple Music has no such artist.")
        #expect(Says.unlistedArtist(noArtist) == "Apple Music has no such artist.")
        let limited = RemoteError(code: Errors.searchLimited, message: "Too many searches in a short time.", retryAfter: 12)
        #expect(Says.unlistedArtist(limited) == "Too many searches in a short time. Asking again in 12 seconds.")
        // A search that the service does not answer is not a helper that is older.
        #expect(!RemoteError(code: Errors.searchUnavailable, message: "Apple's search cannot be reached.").isBadRequest)
        #expect(SearchKind.allCases.map(\.rawValue) == ["songs", "albums", "artists"])
    }
}
