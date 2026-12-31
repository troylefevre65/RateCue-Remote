// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// What the listener has the helper do with the track that plays, and what the screen says of it: the transport, the star,
/// Add to playlist, and the check for updates.
@MainActor @Suite struct SayingTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }

    private let first = Entry.read(Listed.playlist("The First Playlist", "A1", takes: true))

    // MARK: The transport

    @Test func eachControlAsksForWhatItSays() throws {
        remote.connect()
        controller.transport(.playpause)
        controller.seek(to: 61.5)
        #expect(remote.asked("transport").map { $0["action"] } == ["playpause", "seek"])
        #expect(remote.asked("transport").last?["position"] == 61.5)
        controller.fullVolume()
        #expect(remote.asked("musicVolume").map { $0["percent"] } == [100])
        controller.shuffle(true)
        #expect(remote.asked("shuffle").map { $0["on"] } == [true])
        controller.repeats(.one)
        #expect(remote.asked("repeat").map { $0["mode"] } == ["one"])
        #expect(controller.said == nil)
    }

    @Test func aMarkIsNotAskedForAgainBeforeItsAnswer() {
        remote.connect()
        for _ in 1...3 { controller.shuffle(true) }
        #expect(remote.asked("shuffle").count == 1)
        controller.repeats(.all)
        #expect(remote.asked("repeat").count == 1, "The other mark waits for nothing.")
        remote.refuse("shuffle", Errors.playFailed, "Music leaves its shuffle off while this plays.")
        #expect(controller.said == "Music leaves its shuffle off while this plays.")
        controller.shuffle(true)
        #expect(remote.asked("shuffle").count == 1, "It is asked for again.")
        // An answer that never comes, and a connection that ends, hold no mark for good.
        remote.pass(30_000)
        remote.passOver()
        controller.shuffle(true)
        #expect(remote.asked("shuffle").count == 1)
        remote.reconnect()
        remote.passOver()
        controller.shuffle(true)
        controller.repeats(.one)
        #expect(remote.asked("shuffle").count == 1)
        #expect(remote.asked("repeat").count == 1)
    }

    @Test func aPlaceThatIsNoNumberIsNotAskedFor() {
        remote.connect()
        controller.seek(to: .nan)
        controller.seek(to: .infinity)
        controller.seek(to: -1)
        #expect(remote.asked("transport").isEmpty)
        controller.seek(to: 0)
        #expect(remote.asked("transport").count == 1)
    }

    // MARK: The position

    /// The places that were asked for and have no answer yet.
    private var places: [JSON?] { remote.asked("transport", ["action": "seek"]).map { $0["position"] } }

    @Test func thePlaceWhereItWasLetGoIsShownUntilTheStateHasIt() {
        remote.connect(Playing(position: 12, duration: 300))
        #expect(controller.position == 12)
        controller.seek(to: 180, in: "track-1")
        #expect(places == [180])
        #expect(controller.position == 180)
        remote.answer("transport")
        // The helper's first look after its answer can still have the old position.
        remote.pass(400)
        remote.tell(Playing(position: 12.4, duration: 300))
        #expect(controller.position == 180)
        remote.tell(Playing(position: 180.5, duration: 300))
        #expect(controller.position == 180.5)
        remote.tell(Playing(position: 40, duration: 300))
        #expect(controller.position == 40, "What a person at the Mac does is shown at once again.")
    }

    @Test func theWordsGoByAPlaceCloseByAtOnceAndTheBarByTheState() {
        let before = Playing(position: 17.5, duration: 300, readAt: "2026-12-27T12:00:00.000Z", player: "paused")
        remote.connect(before)
        controller.seek(to: 18.6)
        #expect(controller.position == 17.5 && controller.positionForWords == 18.6)
        remote.answer("transport")
        remote.pass(400)
        #expect(controller.positionForWords == 18.6)
        remote.tell(Playing(position: 18.62, duration: 300, readAt: "2026-12-27T12:00:00.400Z", player: "paused"))
        #expect(controller.position == 18.62 && controller.positionForWords == 18.62)
        controller.seek(to: 17.9)
        remote.refuse("transport", Errors.musicRefused, "Music did not take the command.")
        #expect(controller.positionForWords == 18.62)
    }

    @Test func aRefusedPlaceIsLetGoAtOnce() {
        remote.connect(Playing(position: 12, duration: 300))
        controller.seek(to: 180, in: "track-1")
        remote.refuse("transport", Errors.musicRefused, "Music did not take the command.")
        #expect(controller.position == 12)
        #expect(controller.said == "Music did not take the command.")
    }

    @Test func aMusicThatWentSomewhereElseIsShownThereTwoSecondsAfterTheAnswer() {
        remote.connect(Playing(position: 12, duration: 300, player: "paused"))
        controller.seek(to: 180, in: "track-1")
        remote.answer("transport")
        remote.pass(1_999)
        #expect(controller.position == 180)
        // Nothing plays, so no clock of the screen's draws the bar anew. The controller has it done.
        let before = remote.told
        remote.pass(1)
        #expect(remote.told > before)
        #expect(controller.position == 12)
    }

    /// The bar's far end is the track's whole length, and Music goes on to the next track from there.
    @Test func letGoAtTheFarEndTheNextTrackIsShownFromItsBeginningAndAfterTheLastThereIsNone() {
        remote.connect(Playing(position: 12, duration: 300))
        controller.seek(to: 300, in: "track-1")
        #expect(places == [300])
        remote.answer("transport")
        #expect(controller.position == 300)
        // No time has gone by since the answer, and the bar is at the new track's beginning all the same.
        remote.tell(Playing(title: "Second Song", picture: "track-2", position: 0.1, duration: 200))
        #expect(controller.position == 0.1)

        controller.seek(to: 200, in: "track-2")
        #expect(places == [200])
        remote.answer("transport")
        // The track is said to be at its very end once more, and then there is none.
        remote.tell(Playing(title: "Second Song", picture: "track-2", position: 200, duration: 200))
        #expect(controller.position == 200)
        remote.tell(.nothing)
        #expect(controller.position == nil)
    }

    @Test func aPlaceTakenHoldOfInTheTrackBeforeIsNotAskedFor() {
        remote.connect(Playing(position: 290, duration: 300))
        remote.tell(Playing(title: "Second Song", picture: "track-2", position: 0, duration: 200))
        controller.seek(to: 150, in: "track-1")
        #expect(places.isEmpty)
        #expect(controller.position == 0)
    }

    @Test func stepsAreGatheredAndAskedForOnce() {
        remote.connect(Playing(position: 100, duration: 300))
        for (place, millis) in [(115.0, 499), (130, 499), (145, 499)] {
            controller.move(by: 15)
            #expect(controller.position == place, "It is shown at once.")
            remote.pass(millis)
            #expect(places.isEmpty)
        }
        remote.pass(1)
        #expect(places == [145])
        #expect(controller.position == 145)
        remote.pass(5_000)
        #expect(places == [145])
        // A place taken by hand meanwhile is the one that counts.
        remote.answer("transport")
        remote.tell(Playing(position: 145, duration: 300))
        controller.move(by: -15)
        controller.seek(to: 20, in: "track-1")
        remote.pass(5_000)
        #expect(places == [20])
    }

    @Test func aStepGoesNoFurtherThanTheTrack() {
        remote.connect(Playing(position: 5, duration: 300))
        controller.move(by: -15)
        #expect(controller.position == 0)
        remote.pass(500)
        remote.tell(Playing(position: 0, duration: 300))
        controller.move(by: 295)
        controller.move(by: 15)
        remote.pass(500)
        #expect(places == [0, 300])
    }

    @Test func aStepIsForgottenWhenItsTrackHasEnded() {
        remote.connect(Playing(position: 290, duration: 300))
        controller.move(by: 5)
        remote.tell(Playing(title: "Second Song", picture: "track-2", position: 0.2, duration: 200))
        #expect(controller.position == 0.2)
        remote.pass(5_000)
        #expect(places.isEmpty)
    }

    @Test func nothingIsMovedWhereThereIsNothingToMove() {
        controller.move(by: 15)
        remote.connect(.nothing)
        controller.move(by: 15)
        remote.tell(Playing())
        #expect(controller.position == nil)
        controller.move(by: 15)
        remote.tell(Playing(title: nil, player: "stopped", running: false))
        controller.move(by: 15)
        remote.pass(5_000)
        #expect(places.isEmpty)
        #expect(controller.position == nil)
    }

    // MARK: What is said

    @Test func aRefusalIsSaidForSevenSeconds() {
        remote.connect()
        controller.transport(.next)
        remote.refuse("transport", Errors.musicRefused, "Music did not take the command.")
        #expect(controller.said == "Music did not take the command.")
        #expect(!controller.saidDone)
        remote.pass(6_999)
        #expect(controller.said != nil)
        let before = remote.told
        remote.pass(1)
        #expect(controller.said == nil)
        #expect(remote.told > before, "The screen is told that the words go.")
    }

    @Test func aSecondRefusalHasItsOwnSevenSeconds() {
        remote.connect()
        controller.transport(.next)
        remote.refuse("transport", Errors.musicRefused, "The first words.")
        remote.pass(5_000)
        controller.fullVolume()
        remote.refuse("musicVolume", Errors.volumeLocked, "The second words.")
        remote.pass(6_999)
        #expect(controller.said == "The second words.")
        remote.pass(1)
        #expect(controller.said == nil)
    }

    @Test func whatTheHelperDoesIsNotSaid() {
        remote.connect()
        controller.transport(.pause)
        remote.answer("transport")
        #expect(controller.said == nil)
    }

    @Test func aCommandWithNoAnswerIsSaidToHaveNone() {
        remote.connect()
        controller.transport(.play)
        remote.pass(13_000)
        #expect(controller.said == "The helper did not answer.")
    }

    /// The line that says so is on the screen already.
    @Test func withNoConnectionNothingIsSaidOfACommand() {
        controller.transport(.play)
        #expect(controller.said == nil)
        remote.connect()
        remote.lose()
        controller.transport(.play)
        controller.favorite(true)
        #expect(controller.said == nil)
    }

    /// A Mac that has just fallen asleep answers nothing, and the app finds that out seconds after the tap.
    @Test func aTapThatIsLostWithTheConnectionIsSaidToBe() {
        let taps: [(name: String, tap: () -> Void)] = [
            ("play", { controller.transport(.play) }), ("next", { controller.transport(.next) }), ("position", { controller.seek(to: 30) }),
            ("shuffle", { controller.shuffle(true) }), ("repeat", { controller.repeats(.all) }), ("volume", { controller.fullVolume() }),
            ("star", { controller.favorite(true) })
        ]
        remote.connect()
        for (name, tap) in taps {
            tap()
            #expect(controller.said == nil, "\(name)")
            remote.lose()
            #expect(controller.said == Says.tapLost, "\(name)")
            remote.pass(500)
            remote.greet(Playing())
            remote.pass(20_000)
            #expect(controller.said == nil, "\(name)")
        }
    }

    /// It may have been taken, and a second skip would skip twice.
    @Test func aTapThatIsLostIsNotSentAgain() {
        remote.connect()
        controller.transport(.play)
        #expect(remote.asked("transport").count == 1)
        remote.passOver()
        remote.reconnect()
        remote.pass(20_000)
        #expect(remote.asked("transport").isEmpty)
    }

    @Test func aTapThatWasAnsweredIsNotLostWithTheConnection() {
        remote.connect()
        controller.transport(.play)
        remote.answer("transport")
        remote.lose()
        #expect(controller.said == nil)
    }

    /// Then the app has let the connection go by itself, and there is no Mac that may be connected again.
    @Test func whoeverLeavesIsNotToldOfALostTap() {
        remote.connect()
        controller.transport(.play)
        controller.hidden()
        #expect(controller.said == nil)
        remote.connect()
        controller.transport(.pause)
        remote.line.hear(.text(#"{"type": "bye", "reason": "removed"}"#))
        #expect(controller.link == .removed)
        #expect(controller.said == nil, "The screen says that the Mac does not know this remote any more.")
    }

    @Test func whoeverTakesThePairingAwayIsNotToldOfALostTap() {
        remote.connect()
        controller.transport(.play)
        controller.forget()
        #expect(controller.said == nil)
    }

    // MARK: The star

    @Test func theStarStaysClosedUntilTheStateHasTheMark() {
        remote.connect()
        #expect(!controller.starAsked)
        controller.favorite(true)
        #expect(controller.starAsked)
        controller.favorite(true)
        #expect(remote.asked("favorite").map { [$0["ref"], $0["on"]] } == [["track-1", true]], "A second tap makes no second edit.")
        remote.answer("favorite")
        #expect(controller.starAsked, "The answer comes before Music has made the mark.")
        controller.favorite(true)
        #expect(remote.asked("favorite").isEmpty)
        remote.tell(Playing(favorite: true))
        #expect(!controller.starAsked)
        controller.favorite(false)
        #expect(remote.asked("favorite").map { $0["on"] } == [false])
    }

    @Test func aMarkThatDoesNotComeOpensTheStarAfterTenSeconds() {
        remote.connect()
        controller.favorite(true)
        remote.answer("favorite")
        remote.pass(9_999)
        #expect(controller.starAsked)
        let before = remote.told
        remote.pass(1)
        #expect(!controller.starAsked)
        #expect(remote.told > before)
    }

    @Test func anotherTrackHasItsStarOpen() {
        remote.connect()
        controller.favorite(true)
        remote.answer("favorite")
        remote.tell(.second)
        #expect(!controller.starAsked)
    }

    @Test func aStarThatIsRefusedSaysWhyAndIsOpenAgain() {
        remote.connect()
        controller.favorite(true)
        remote.refuse("favorite", Errors.wrongTrack, "Music has gone on to another track.")
        #expect(controller.said == "Music has gone on to another track.")
        #expect(!controller.starAsked)
    }

    @Test func aHelperWithoutTheStarIsSaidInPlainWords() {
        remote.connect()
        controller.favorite(true)
        remote.doesNotKnow("favorite")
        #expect(controller.said == "The helper on the Mac does not have the star. Nothing was changed.")
    }

    @Test func aStarWithNoAnswerSaysThatTheMarkIsAsItWasRead() {
        remote.connect()
        controller.favorite(true)
        remote.pass(13_000)
        #expect(controller.said == "The helper did not answer. The star is as the helper last read it.")
        #expect(!controller.starAsked)
    }

    @Test func aTrackThatNamesNoPictureHasNoStarToTap() {
        remote.connect(Playing(picture: nil))
        controller.favorite(true)
        #expect(remote.asked("favorite").isEmpty)
        #expect(!controller.starAsked)
    }

    @Test func aStarIsNotWaitedForOnceTheConnectionIsLost() {
        remote.connect()
        controller.favorite(true)
        remote.answer("favorite")
        remote.reconnect()
        #expect(!controller.starAsked)
        #expect(controller.said == nil)
    }

    // MARK: Add to playlist

    @Test func thePlaylistsOfferedAreThoseThatTakeATrack() {
        remote.connect()
        #expect(controller.takers == nil)
        controller.accessoriesShown()
        let playlists = [Listed.playlist("The First Playlist", takes: true), Listed.playlist("Filled by Rules", "A2")]
        remote.answer("playlists", ["playlists": .list(playlists.map(JSON.object))])
        #expect(controller.takers?.map(\.title) == ["The First Playlist"])
        #expect(controller.playlists?.count == 2)
    }

    @Test func anAddedTrackIsSaidToBeAddedAndThePlaylistsAreReadAgain() {
        remote.connect()
        controller.add("track-1", to: first)
        #expect(controller.addAsked)
        controller.add("track-1", to: first)
        #expect(remote.asked("addToPlaylist").count == 1, "No other is chosen until the first is answered.")
        #expect(remote.asked("addToPlaylist").first?["ref"] == "track-1")
        #expect(remote.asked("addToPlaylist").first?["playlist"] == ["source": "playlist", "playlistId": "A1"])
        #expect(remote.asked("playlists").isEmpty)
        remote.answer("addToPlaylist")
        #expect(!controller.addAsked)
        #expect(controller.said == "Added to \"The First Playlist\".")
        #expect(controller.saidDone, "What was done is not written as a warning is.")
        #expect(remote.asked("playlists").count == 1)
        remote.pass(7_000)
        #expect(controller.said == nil)
    }

    /// Until Dec 28, 2026 everything that was said went after seven seconds, and the helper's longest words were not read by then.
    @Test func longWordsStayForAsLongAsTheyTakeToRead() {
        remote.connect()
        controller.add("track-1", to: first)
        let long = "Music was told to add the track and gave no error, and then did not say whether the playlist has it. Look there before adding it again."
            + " Music was asked to put the track in the library, and that was not undone."
        remote.refuse("addToPlaylist", Errors.notConfirmed, long)
        remote.pass(7_000)
        #expect(controller.said == long)
        remote.pass(7_539)
        #expect(controller.said == long)
        remote.pass(1)
        #expect(controller.said == nil)
        // Short words that come over long ones have their own time, and not what was left of the others'.
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", Errors.notConfirmed, long)
        remote.pass(1_000)
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", Errors.notAdded, "The track is in that playlist already. Nothing was added.")
        remote.pass(6_999)
        #expect(controller.said == "The track is in that playlist already. Nothing was added.")
        remote.pass(1)
        #expect(controller.said == nil)
    }

    @Test func aTrackThatWentIntoTheLibraryAsWellIsSaidToHave() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.answer("addToPlaylist", ["addedToLibrary": true])
        #expect(controller.said == "Added to \"The First Playlist\", and to the library.")
    }

    @Test func aTrackThatWasNotAddedIsAWarning() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.answer("addToPlaylist")
        remote.answer("playlists", ["playlists": .list([])])
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", Errors.notAdded, "The track is in that playlist already. Nothing was added.")
        #expect(controller.said == "The track is in that playlist already. Nothing was added.")
        #expect(!controller.saidDone)
        #expect(!controller.addAsked)
        // Nothing was added, so there is nothing to read again: not at once, and not later either.
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty)
    }

    /// The helper told Music to add the track and could not see what came of it. Its words send the listener to the playlist.
    @Test func afterAnAddThatCouldNotBeConfirmedThePlaylistsAreReadAgain() {
        remote.connect()
        controller.add("track-1", to: first)
        #expect(remote.asked("playlists").isEmpty)
        let words = "Music was told to add the track, and the playlist does not show it yet. The playlist itself says whether it was added."
        // The code as the helper writes it, and not the app's name for it: no example of it is in the protocol's folder.
        remote.refuse("addToPlaylist", "notConfirmed", words)
        #expect(controller.said == words, "The helper's words, as they come.")
        #expect(!controller.saidDone, "It is not said as something done.")
        #expect(!controller.addAsked)
        #expect(remote.asked("addToPlaylist").isEmpty, "It is not sent a second time: that could add the track twice.")
        // Not at once: Music may be later with the track than the helper looked. Five seconds after the answer, as the app for Android.
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(4_999)
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(1)
        #expect(remote.asked("playlists").count == 1)
        // Once, and not again.
        remote.answer("playlists", ["playlists": .list([])])
        remote.pass(60_000)
        #expect(remote.asked("playlists").isEmpty)
    }

    @Test func whereTheConnectionWentMeanwhileTheyAreReadOnTheNextOne() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", "notConfirmed", "Music was told to add the track, and did not answer in time. Look in the playlist before adding it again.")
        remote.pass(1_000)
        remote.lose()
        remote.pass(4_000)
        #expect(remote.asked("playlists").isEmpty, "There is nobody to ask.")
        remote.greet()
        #expect(remote.asked("playlists").count == 1)
        #expect(remote.asked("addToPlaylist").isEmpty)
    }

    /// A second one within the five seconds reads them once, after the later of the two.
    @Test func twoSuchAddsAreLookedAfterOnce() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", "notConfirmed", "Music was told to add the track, and did not answer in time. Look in the playlist before adding it again.")
        remote.pass(3_000)
        controller.add("track-1", to: first)
        remote.refuse("addToPlaylist", "notConfirmed", "Music was told to add the track, and did not answer in time. Look in the playlist before adding it again.")
        remote.pass(4_999)
        #expect(remote.asked("playlists").isEmpty)
        remote.pass(1)
        #expect(remote.asked("playlists").count == 1)
    }

    @Test func anAddWhoseConnectionWentBeforeTheAnswerIsNotTakenForOneThatWasNeverSent() {
        remote.connect()
        controller.add("track-1", to: first)
        #expect(remote.asked("addToPlaylist").count == 1)
        remote.lose()
        #expect(controller.said == "The connection was lost before the helper answered. The playlist itself says whether the track was added.")
        #expect(!controller.saidDone && !controller.addAsked)
        // On the next connection the playlists are read again, and the track is not sent a second time: that could add it twice.
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("addToPlaylist").isEmpty)
        #expect(remote.asked("playlists").count == 1)
        // Once, and not at every connection after it.
        remote.answer("playlists", ["playlists": .list([])])
        remote.reconnect()
        #expect(remote.asked("playlists").isEmpty)
    }

    @Test func anAddThatCouldNotBeSentIsSaidToHaveAskedNothing() {
        remote.connect()
        remote.lose()
        controller.add("track-1", to: first)
        #expect(controller.said == "Not connected to the helper, so nothing was asked.")
        #expect(!controller.addAsked)
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("addToPlaylist").isEmpty && remote.asked("playlists").isEmpty, "Nothing was sent, so there is nothing to look for.")
    }

    @Test func oneThatWasCutOffIsStillLookedForWhenTheNextOneCouldNotBeSent() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.lose()
        // Chosen once more before the helper is back: it cannot be sent, and says so. The first one may have been done all the same.
        controller.add("track-1", to: first)
        #expect(controller.said == "Not connected to the helper, so nothing was asked.")
        remote.pass(500)
        remote.greet()
        #expect(remote.asked("addToPlaylist").isEmpty)
        #expect(remote.asked("playlists").count == 1, "The playlists say what came of the first.")
    }

    @Test func anAddThatWasSentBeforeDoesNotMakeTheNextOneLookSent() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.answer("addToPlaylist")
        remote.lose()
        controller.add("track-1", to: first)
        #expect(controller.said == "Not connected to the helper, so nothing was asked.")
    }

    @Test func aHelperWithoutAddToPlaylistIsSaidInPlainWords() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.doesNotKnow("addToPlaylist")
        #expect(controller.said == "The helper on the Mac does not have Add to playlist. Nothing was changed.")
    }

    /// The helper waits some fourteen seconds for a track that goes into the library first.
    @Test func anAddIsWaitedForLongerThanTheRest() {
        remote.connect()
        controller.add("track-1", to: first)
        remote.pass(16_999)
        #expect(controller.addAsked)
        #expect(controller.said == nil)
        remote.pass(1)
        #expect(controller.said == "The helper did not answer. The playlist itself says whether the track was added.")
        #expect(!controller.addAsked)
        controller.add("track-1", to: first)
        remote.lose()
        #expect(!controller.addAsked)
    }

    // MARK: The check for updates

    @Test func settingsAsksWhatIsReleasedAsItComesOnShow() throws {
        remote.connect()
        #expect(remote.asked("updates").isEmpty)
        controller.settings(shown: true)
        #expect(controller.releasesAsking)
        controller.wantReleases(fresh: true)
        #expect(remote.asked("updates").count == 1, "One is asked at a time.")
        #expect(remote.asked("updates").first?["fresh"] == nil)
        remote.answer("updates", try #require(try Fixtures.read("replies.json")["updatesWithANewerHelperAndAnApp"]))
        #expect(!controller.releasesAsking)
        #expect(controller.releases?.helperNewer == true)
        #expect(controller.releases?.newestHelper?.version == "0.3.4")
        #expect(controller.releasesSaid == nil)
        controller.wantReleases(fresh: true)
        #expect(remote.asked("updates").first?["fresh"] == true)
    }

    @Test func aHelperWithNoSuchCheckIsSaidNothingOf() {
        remote.connect()
        controller.settings(shown: true)
        remote.doesNotKnow("updates")
        #expect(controller.releasesUnknown)
        #expect(controller.releasesSaid == nil)
        #expect(controller.releases == nil)
        // The helper behind the next connection may have it.
        remote.reconnect()
        #expect(!controller.releasesUnknown)
        #expect(remote.asked("updates").count == 1)
    }

    @Test func settingsThatHasGoneAsksNothingOnTheNextConnection() {
        remote.connect()
        controller.settings(shown: true)
        remote.answer("updates", ["updates": [:]])
        controller.settings(shown: false)
        remote.reconnect()
        #expect(remote.asked("updates").isEmpty)
    }

    @Test func whatWasFoundStaysWhenTheReleasesCannotBeLookedAtAgain() {
        remote.connect()
        controller.settings(shown: true)
        remote.answer("updates", ["updates": ["helper": ["version": "0.3.3", "newer": true, "newest": ["version": "0.3.4"]]]])
        controller.wantReleases(fresh: true)
        remote.refuse("updates", Errors.updatesUnavailable, "The releases were asked for too often.", retryAfter: 1_200)
        #expect(controller.releases?.helperNewer == true)
        #expect(controller.releasesSaid == "The releases were asked for too often.")
        controller.wantReleases()
        remote.refuse("updates", Errors.updatesOff, "The check for updates is turned off at the Mac.")
        #expect(controller.releases == nil, "Turned off, nothing is said of a release.")
        #expect(controller.releasesSaid == "The check for updates is turned off at the Mac.")
        #expect(!controller.releasesUnknown)
    }

    @Test func aCheckThatComesToNothingSaysSo() {
        remote.connect()
        controller.settings(shown: true)
        remote.answer("updates")
        #expect(controller.releasesSaid == "The helper's answer said nothing of releases.")
        controller.wantReleases()
        remote.pass(17_999)
        #expect(controller.releasesAsking)
        remote.pass(1)
        #expect(!controller.releasesAsking)
        #expect(controller.releasesSaid == "The helper did not answer.")
    }

    @Test func withNoConnectionThereIsNobodyToAskOfReleases() {
        controller.settings(shown: true)
        #expect(!controller.releasesAsking)
        #expect(controller.releasesSaid == nil)
        remote.connect()
        #expect(remote.asked("updates").count == 1)
    }
}
