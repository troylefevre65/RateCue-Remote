// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteCore

@Suite struct StateTests {
    static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func rateCue(_ fields: String) throws -> RateCueStatus {
        try RateCueStatus.parse(Data("""
            {"schemaVersion": 2, "snapshotAt": "2026-12-21T16:47:13Z", "processIdentifier": 70548, \(fields)}
            """.utf8))
    }

    static let track = TrackInfo(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 328.8, databaseID: 13976, persistentID: "D1713CFD2CF13A31")

    @Test func theFormatIsRateCuesAndNothingElse() throws {
        let status = try Self.rateCue("""
            "playbackState": "playing", "displayRateHz": 96000, "displayBitDepth": 24, "certaintyLevel": "decoderConfirmed",
            "certainty": "Confirmed by Music's decoder", "deviceRateHz": 96000, "deviceBitDepth": 24, "switchesDevice": true,
            "upcoming": {"stage": "prebuffered", "rateHz": 44100, "bitDepth": 16, "changesCurrentItem": false}
            """)
        let state = StateBuilder.make(music: .success(NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)), rateCue: status, now: Self.now)
        #expect(state.format.available)
        #expect(state.format.text == "96 kHz / 24-bit")
        #expect(state.format.confirmed)
        #expect(state.device == RemoteState.Device(rateHz: 96000, bitDepth: 24, switching: true))
        #expect(state.next?.rateHz == 44100)
        #expect(state.next?.stage == "prebuffered")
        #expect(state.notices.isEmpty)
        #expect(state.track?.artwork == "track-13976")

        let json = state.json
        #expect((json["format"] as? [String: Any])?["text"] as? String == "96 kHz / 24-bit")
        #expect((json["track"] as? [String: Any])?["from"] as? String == "catalog")
        #expect((json["music"] as? [String: Any])?["player"] as? String == "playing")
    }

    @Test func theNextFormatIsShownOnlyWhileMusicPlays() throws {
        let status = try Self.rateCue(#""certaintyLevel": "unknown", "upcoming": {"stage": "queued", "rateHz": 48000, "bitDepth": 24}"#)
        let stopped = StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100)), rateCue: status, now: Self.now)
        #expect(stopped.next == nil)
        #expect(stopped.json["next"] == nil)
        let playing = StateBuilder.make(music: .success(NowPlaying(state: .playing, position: 1, track: Self.track, volume: 100)), rateCue: status, now: Self.now)
        #expect(playing.next?.rateHz == 48000)
    }

    @Test func withoutRateCueThereIsNoFormatAndItSaysWhy() {
        let state = StateBuilder.make(music: .success(NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)), rateCue: nil, now: Self.now)
        #expect(!state.format.available)
        #expect(state.format.text == nil)
        #expect(state.notices == ["ratecueNotRunning"])
        // The track is still shown: transport does not need RateCue.
        #expect(state.track?.title == "Take Five")
        let format = state.json["format"] as? [String: Any]
        #expect(format?["available"] as? Bool == false)
        #expect(format?.count == 1)
    }

    @Test func aNextItemInDolbyAtmosHasNoRateOfTheRemotesMaking() throws {
        let status = try Self.rateCue(#""certaintyLevel": "unknown", "upcomingDolbyAtmos": "queued""#)
        #expect(status.next == RateCueStatus.Upcoming(stage: "queued", rateHz: nil, bitDepth: nil, dolbyAtmos: true))
    }

    @Test func musicsVolumeAndRateCuesWarningsBecomeNotices() throws {
        let status = try Self.rateCue(#""certaintyLevel": "unknown", "switchesDevice": true, "otherRateSwitchers": ["LosslessSwitcher"], "logHelper": "notRunning""#)
        let low = StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 70)), rateCue: status, now: Self.now)
        #expect(low.notices == ["logHelperNotRunning", "musicVolumeBelowFull", "otherRateSwitcher"])
        let zero = StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 0)), rateCue: nil, now: Self.now)
        #expect(zero.notices == ["musicVolumeZero", "ratecueNotRunning"])
        // Another switcher is a conflict only while RateCue switches too.
        let reading = try Self.rateCue(#""certaintyLevel": "unknown", "switchesDevice": false, "otherRateSwitchers": ["LosslessSwitcher"]"#)
        #expect(StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100)), rateCue: reading, now: Self.now).notices.isEmpty)
    }

    @Test func aMusicThatIsNotThereOrNotAllowedIsSaid() {
        let away = StateBuilder.make(music: .failure(.notRunning), rateCue: nil, now: Self.now)
        #expect(!away.music.running)
        #expect(away.track == nil)
        let refused = StateBuilder.make(music: .failure(.notAllowed), rateCue: nil, now: Self.now)
        #expect(refused.music.running)
        #expect(!refused.music.allowed)
        let stuck = StateBuilder.make(music: .success(NowPlaying(state: .paused, volume: 100)), rateCue: nil, now: Self.now)
        #expect(stuck.notices.contains("musicNotResponding"))
        // Music passes through that state as it quits. Seen only just now, it is not yet said.
        let passing = StateBuilder.make(music: .success(NowPlaying(state: .paused, volume: 100)), rateCue: nil, now: Self.now, stuckIsConfirmed: false)
        #expect(!passing.notices.contains("musicNotResponding"))
    }

    @Test func aPositionThatOnlyTimeMovedIsNoChange() {
        func state(position: Double, after seconds: Double, player: PlayerState = .playing, title: String = "Take Five") -> RemoteState {
            let track = TrackInfo(title: title, artist: "", album: "Time Out", databaseID: 1)
            return StateBuilder.make(music: .success(NowPlaying(state: player, position: position, track: track, volume: 100)), rateCue: nil, now: Self.now.addingTimeInterval(seconds))
        }
        let first = state(position: 10, after: 0)
        #expect(state(position: 11, after: 1).looksTheSame(as: first))
        #expect(state(position: 11.9, after: 1).looksTheSame(as: first))
        // A seek, a pause and another track are changes.
        #expect(!state(position: 95, after: 1).looksTheSame(as: first))
        #expect(!state(position: 11, after: 1, player: .paused).looksTheSame(as: first))
        #expect(!state(position: 11, after: 1, title: "Three to Get Ready").looksTheSame(as: first))
        // Paused, the position stays where it was.
        let paused = state(position: 10, after: 0, player: .paused)
        #expect(state(position: 10, after: 30, player: .paused).looksTheSame(as: paused))
    }
}

@Suite struct ServiceTests {
    static let album = CatalogAlbum(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", tracks: [
        CatalogTrack(trackID: 1, albumID: 193085545, title: "Blue Rondo À la Turk", artist: "", album: "Time Out", trackNumber: 1),
        CatalogTrack(trackID: 2, albumID: 193085545, title: "Strange Meadow Lark", artist: "", album: "Time Out", trackNumber: 2),
        CatalogTrack(trackID: 3, albumID: 193085545, title: "Take Five", artist: "", album: "Time Out", trackNumber: 3),
        CatalogTrack(trackID: 4, albumID: 193085545, title: "Not To Be Streamed", artist: "", album: "Time Out", trackNumber: 4, streamable: false)
    ])

    func music() -> FakeMusic {
        let music = FakeMusic()
        let fake = FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title))
        music.albums = [
            MusicLink.album(193085545)!.text: fake, MusicLink.album(193085545, track: 3)!.text: fake
        ]
        music.library = [LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")]
        music.playlists = [LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 2)]
        music.playlistContents = ["00000000000000AB": [
            LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue"),
            LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue")
        ]]
        music.wholeLibrary = [
            LibraryTrack(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 3),
            LibraryTrack(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 1)
        ]
        return music
    }

    func error(_ body: () throws -> Void) -> RemoteError? {
        do {
            try body()
            return nil
        } catch {
            return error as? RemoteError
        }
    }

    @Test func eachTransportActionIsOneCommand() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        for action in [TransportAction.play, .pause, .playpause, .next, .back, .previous, .seek(61.5)] {
            try service.transport(action)
        }
        #expect(music.sent == ["play", "pause", "playpause", "next", "back", "previous", "seek 61.5"])
    }

    @Test func aFailureOfMusicIsNamedAsTheProtocolNamesIt() {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        music.fails = .notRunning
        #expect(error { try service.transport(.play) }?.code == .musicNotRunning)
        music.fails = .notAllowed
        #expect(error { try service.transport(.play) }?.code == .musicRefused)
        music.fails = .timedOut
        #expect(error { _ = try service.playlists() }?.code == .musicTimeout)
    }

    @Test func theVolumeIsSetTo100AndNothingElse() throws {
        let music = music()
        music.volume = 40
        var service = MusicService(music: music, pacing: music)
        #expect(error { try service.setVolume(60) }?.code == .volumeLocked)
        #expect(music.volume == 40)
        try service.setVolume(100)
        #expect(music.volume == 100)
        // Unless the listener has turned the slider on.
        service.volumeSliderAllowed = true
        try service.setVolume(60)
        #expect(music.volume == 60)
    }

    @Test func aChosenTrackOfTheCatalogPlays() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        var stages: [PlayStage] = []
        let result = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us", report: { stages.append($0) })
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Take Five")
        #expect(stages == [.opening, .starting, .skipping(track: 2, of: 3), .skipping(track: 3, of: 3), .playing])
    }

    @Test func whatCannotBePlayedIsRefusedBeforeMusicIsTouched() {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        #expect(error { _ = try service.play(.catalog(albumID: 193085545, trackID: 4), album: Self.album, country: "us") }?.code == .notStreamable)
        #expect(error { _ = try service.play(.catalog(albumID: 193085545, trackID: 99), album: Self.album, country: "us") }?.code == .badRequest)
        #expect(error { _ = try service.play(.catalog(albumID: 193085545, trackID: 3), album: nil, country: "us") }?.code == .badRequest)
        #expect(!music.sent.contains { $0.hasPrefix("open") || $0 == "play" })
    }

    @Test func musicAtVolumeZeroIsNotSentASequence() {
        let music = music()
        music.volume = 0
        let service = MusicService(music: music, pacing: music)
        #expect(error { _ = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us") }?.code == .musicVolumeZero)
        #expect(music.sent.isEmpty)
    }

    @Test func aMusicThatDoesNotComeOutOfPausedIsNotSentASequence() {
        let music = music()
        music.stuck = true
        let service = MusicService(music: music, pacing: music)
        #expect(error { _ = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us") }?.code == .musicNotResponding)
        // One stop, to tell the state from a Music that is merely paused, and nothing more.
        #expect(music.sent == ["stop"])
    }

    @Test func aLibraryTrackPlaysDirectlyAndIsCheckedByItsIdentifier() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us")
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        // No link and no skips. Music is asked whether it has the track before it is stopped for it.
        #expect(music.sent == ["look for library D1713CFD2CF13A31", "stop", "play library D1713CFD2CF13A31"])
    }

    @Test func aLibraryTrackThatDoesNotStartIsSaid() throws {
        let music = music()
        music.tracksThatDoNotStart = ["D1713CFD2CF13A31"]
        var service = MusicService(music: music, pacing: music)
        service.settings.soundTimeout = 2
        let result = try service.play(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us")
        #expect(!result.outcome.played)
        #expect(result.error == RemoteError(.playFailed, "Music did not start playing."))
    }

    @Test func aPlaylistOfTheListenersPlays() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us")
        #expect(result.outcome.played)
        #expect(music.sent == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])
        #expect(try service.playlists().map(\.title) == ["Evening"])
    }

    @Test func aPlaylistWithNoTracksIsNotStoppedFor() throws {
        let music = music()
        music.playlists.append(LibraryEntry(persistentID: "00000000000000EE", title: "Nothing yet", trackCount: 0))
        music.playlistContents["00000000000000EE"] = []
        // The listener has something on.
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        var stages: [PlayStage] = []
        let result = try service.play(.playlist(persistentID: "00000000000000EE"), album: nil, country: "us", report: { stages.append($0) })
        #expect(!result.outcome.played)
        #expect(result.outcome.failure == .emptyPlaylist)
        #expect(result.error == RemoteError(.playFailed, "That playlist has no tracks to play."))
        // Music was asked the one question and sent no command, and it goes on with what it had.
        #expect(music.sent == ["look for playlist 00000000000000EE"])
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.album == "Time Out")
        // Nothing was said to be starting.
        #expect(stages == [.failed(.emptyPlaylist)])
    }

    @Test func whatMusicNoLongerHasIsNotStoppedFor() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        let gone = RemoteError(.playFailed, "Music no longer has what was chosen.")
        // A track that has left the library, a playlist that is no longer there, a track of a
        // playlist that is no longer there, and a track that has left its playlist.
        let choices: [ItemReference] = [
            .library(persistentID: "00000000000000FF"),
            .playlist(persistentID: "00000000000000CD"),
            .playlistTrack(playlistID: "00000000000000CD", trackID: "D1713CFD2CF13A31", index: 1),
            .playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000FF", index: 2)
        ]
        for choice in choices {
            #expect(error { _ = try service.play(choice, album: nil, country: "us") } == gone)
        }
        #expect(music.sent.count == choices.count)
        #expect(music.sent.allSatisfy { $0.hasPrefix("look for ") })
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.album == "Time Out")
    }

    @Test func whenTheLookFailsMusicIsNotStopped() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        music.refuses = "look for"
        let service = MusicService(music: music, pacing: music)
        #expect(throws: FakeMusic.Refusal.self) { _ = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us") }
        #expect(music.sent == ["look for playlist 00000000000000AB"])
        #expect(try music.nowPlaying().state == .playing)
    }

    @Test func aPlaylistIsPlayedFromOneOfItsTracksAndCheckedByThatTrack() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let contents = try service.playlist("00000000000000AB")
        #expect(contents.title == "Evening")
        #expect(contents.tracks.map(\.title) == ["So What", "Blue in Green"])
        let second = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
        let result = try service.play(second, album: nil, country: "us")
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        // The one command, to the playlist and not to the library: the playlist goes on from there.
        #expect(music.sent == [
            "playlist tracks 00000000000000AB", "look for playlist 00000000000000AB track D1713CFD2CF13A31", "stop",
            "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"
        ])
    }

    @Test func whatMusicNoLongerHasIsSaidInWords() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        // A track that has left the playlist since it was listed.
        let gone = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000FF", index: 2)
        #expect(error { _ = try service.play(gone, album: nil, country: "us") } == RemoteError(.playFailed, "Music no longer has what was chosen."))
        // A playlist that Music does not have.
        #expect(error { _ = try service.playlist("00000000000000CD") }?.code == .badRequest)
        // An error of Music's that is not that one keeps its own words.
        music.fails = .notRunning
        #expect(error { _ = try service.playlist("00000000000000AB") }?.code == .musicNotRunning)
        #expect(error { _ = try service.library() }?.code == .musicNotRunning)
    }

    @Test func theLibraryIsReadWholeAndAPartOfItIsNotPlayed() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let index = try service.library()
        #expect(index.trackCount == 2)
        #expect(index.page(.songs, within: LibraryScope(album: "Kind of Blue")).items.map(\.title) == ["So What", "Blue in Green"])
        #expect(music.sent == ["library"])
        let album = ItemReference.librarySet(LibraryScope(artist: "Miles Davis", album: "Kind of Blue"))
        #expect(error { _ = try service.play(album, album: nil, country: "us") }?.code == .badRequest)
        // Music was sent nothing for it: not even the stop that comes before a play.
        #expect(music.sent == ["library"])
    }

    @Test func aNewChoiceEndsTheOneUnderWay() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        var asked = 0
        // The listener chooses something else once the first skip has gone out.
        let result = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us", isCancelled: {
            asked += 1
            return music.sent.contains("next")
        })
        #expect(!result.outcome.played)
        #expect(result.outcome.failure == .replaced)
        #expect(result.error?.code == .replaced)
        // It sent Music nothing more after it was replaced.
        #expect(music.sent.filter { $0 == "next" }.count == 1)
        #expect(asked > 0)
    }

    @Test func eachWayASequenceEndsHasWordsForTheScreen() {
        for failure in [PlayFailure.musicDidNotStart, .wrongAlbum, .skipNotActedOn, .wrongTrack, .noSound, .replaced] {
            var outcome = PlayOutcome()
            outcome.failure = failure
            outcome.leftOn = TrackInfo(title: "So What", artist: "", album: "Kind of Blue", databaseID: 1)
            let error = MusicService.error(for: outcome)
            #expect(error != nil)
            #expect(!(error?.message.isEmpty ?? true))
        }
        #expect(MusicService.error(for: PlayOutcome()) == nil)
    }

    @Test func aLibrarySearchGivesReferencesThatPlay() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let found = try service.searchLibrary("blue", limit: 10)
        #expect(found.count == 1)
        #expect(found[0].item == .library(persistentID: "D1713CFD2CF13A31"))
    }
}

@Suite struct SearchLimitTests {
    @Test func twentySearchesAMinuteAndNoMore() {
        var limiter = SearchLimiter()
        for second in 0..<20 { #expect(limiter.admit(at: Double(second)) == nil) }
        #expect(limiter.admit(at: 20) == 40)
        #expect(limiter.admit(at: 59.5) == 1)
        // The first search is a minute old: one more may go.
        #expect(limiter.admit(at: 60) == nil)
        #expect(limiter.admit(at: 60.1) == 1)
    }

    @Test func anAnswerIsKeptForFiveMinutes() {
        var answers = RecentAnswers<[Int]>(capacity: 2, lifetime: 300)
        answers.keep([1], for: "a", at: 0)
        #expect(answers.value(for: "a", at: 299) == [1])
        #expect(answers.value(for: "a", at: 300) == nil)
        answers.keep([1], for: "a", at: 400)
        answers.keep([2], for: "b", at: 401)
        answers.keep([3], for: "c", at: 402)
        // Only the two newest are kept.
        #expect(answers.value(for: "a", at: 403) == nil)
        #expect(answers.value(for: "b", at: 403) == [2])
        #expect(answers.value(for: "c", at: 403) == [3])
    }
}
