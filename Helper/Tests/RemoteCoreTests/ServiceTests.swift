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

    @Test func thePositionHasTheTimeAtWhichMusicGaveIt() {
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100), read = Self.now.addingTimeInterval(-0.12)
        let state = StateBuilder.make(music: .success(playing), rateCue: nil, now: Self.now, readAt: read)
        #expect(state.track?.positionAt == read)
        #expect(state.at == Self.now, "The state itself is of now: a remote takes that for the helper's time.")
        #expect(StateBuilder.make(music: .success(playing), rateCue: nil, now: Self.now).track?.positionAt == Self.now)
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

    /// Music turns the tracks of a station down or up by itself, and its own volume does not show it.
    @Test func theLevelMusicGivesTheTrackIsRateCuesAndIsThereWithTheTrackAlone() throws {
        let status = try Self.rateCue(#""certaintyLevel": "unknown", "soundCheckLevel": 58"#)
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)
        let levelled = StateBuilder.make(music: .success(playing), rateCue: status, now: Self.now)
        #expect(levelled.music.soundCheckLevel == 58)
        #expect((levelled.json["music"] as? [String: Any])?["soundCheckLevel"] as? Int == 58)
        // With a station it is there for most tracks, and is no notice.
        #expect(levelled.notices.isEmpty)
        // A change of it alone is a change of the state, as when a track is put next in a station.
        let left = StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(#""certaintyLevel": "unknown", "soundCheckLevel": 100"#), now: Self.now)
        #expect(left.music.soundCheckLevel == 100)
        #expect(!left.looksTheSame(as: levelled))
        // An older RateCue gives none, and without RateCue, without a track or without Music there is none.
        for without in [
            StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(#""certaintyLevel": "unknown""#), now: Self.now),
            StateBuilder.make(music: .success(playing), rateCue: nil, now: Self.now),
            StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100)), rateCue: status, now: Self.now),
            StateBuilder.make(music: .failure(.timedOut), rateCue: status, now: Self.now)
        ] {
            #expect(without.music.soundCheckLevel == nil)
            #expect((without.json["music"] as? [String: Any])?["soundCheckLevel"] == nil)
        }
    }

    /// How loud the track was mastered, which no level of Music's changes.
    @Test func howTheTrackWasMasteredIsRateCuesAndIsThereWithTheTrackAlone() throws {
        let fields = #""certaintyLevel": "unknown", "soundCheckLevel": 32, "masterLoudness": -6, "masterLoudestPassage": -2.5, "masterTruePeak": 0.84375"#
        let status = try Self.rateCue(fields)
        #expect(status.master == RateCueStatus.Master(loudness: -6, loudestPassage: -2.5, truePeak: 0.84375))
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)
        let loud = StateBuilder.make(music: .success(playing), rateCue: status, now: Self.now)
        #expect(loud.master == status.master)
        // Beside `music`, since it is the track's own and nothing that Music does. As Music has it, not rounded.
        let sent = try #require(loud.json["master"] as? [String: Any])
        #expect(sent.count == 3)
        #expect(sent["loudness"] as? Double == -6)
        #expect(sent["loudestPassage"] as? Double == -2.5)
        #expect(sent["truePeak"] as? Double == 0.84375)
        // It is no notice: most tracks of a station have it, the good ones too.
        #expect(loud.notices.isEmpty)
        // An older RateCue gives none, and without RateCue, without a track or without Music there is none.
        for without in [
            StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(#""certaintyLevel": "unknown", "soundCheckLevel": 32"#), now: Self.now),
            StateBuilder.make(music: .success(playing), rateCue: nil, now: Self.now),
            StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100)), rateCue: status, now: Self.now),
            StateBuilder.make(music: .failure(.timedOut), rateCue: status, now: Self.now)
        ] {
            #expect(without.master == nil)
            #expect(without.json["master"] == nil)
        }
    }

    /// RateCue leaves out what Music's log did not give, and so does the state.
    @Test func aNumberOfTheMasterThatRateCueLeavesOutIsLeftOutHere() throws {
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)
        func sent(_ fields: String) throws -> [String: Any]? {
            StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(#""certaintyLevel": "unknown", "# + fields), now: Self.now).json["master"] as? [String: Any]
        }
        let alone = try #require(try sent(#""masterLoudness": -16.25"#))
        #expect(alone.count == 1)
        #expect(alone["loudness"] as? Double == -16.25)
        let withThePeak = try #require(try sent(#""masterLoudness": -16.25, "masterTruePeak": -1.125"#))
        #expect(Set(withThePeak.keys) == ["loudness", "truePeak"])
        let withThePassage = try #require(try sent(#""masterLoudness": -16.25, "masterLoudestPassage": -11.5"#))
        #expect(Set(withThePassage.keys) == ["loudness", "loudestPassage"])
        // The two are measured against the loudness of the whole track, and say nothing without it.
        #expect(try sent(#""masterLoudestPassage": -11.5, "masterTruePeak": -1.125"#) == nil)
    }

    /// Music can give the next track the level of the last one, with nothing else to tell the two apart.
    @Test func aChangeOfTheMasterAloneIsAChangeOfTheState() throws {
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)
        func state(_ fields: String) throws -> RemoteState {
            StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(#""certaintyLevel": "unknown""# + fields), now: Self.now)
        }
        let loud = try state(#", "masterLoudness": -6, "masterLoudestPassage": -2.5, "masterTruePeak": 0.84375"#)
        #expect(loud.looksTheSame(as: try state(#", "masterLoudness": -6.0, "masterLoudestPassage": -2.5, "masterTruePeak": 0.84375"#)))
        for other in [
            #", "masterLoudness": -6.25, "masterLoudestPassage": -2.5, "masterTruePeak": 0.84375"#,
            #", "masterLoudness": -6, "masterLoudestPassage": -2.25, "masterTruePeak": 0.84375"#,
            #", "masterLoudness": -6, "masterLoudestPassage": -2.5, "masterTruePeak": 0.8125"#,
            ""
        ] {
            #expect(!loud.looksTheSame(as: try state(other)))
        }
    }

    /// Whether the DAC has the track's own format is RateCue's to say, in its own words.
    @Test(arguments: [
        ("matches", "Device matches the track format"),
        ("differs", "Device is at 44.1 kHz / 24-bit; track is 44.1 kHz / 16-bit"),
        ("onPurpose", "Device was left at 96 kHz / 24-bit; Music dropped the track to 44.1 kHz / lossy"),
        ("aWordOfALaterVersion", "Some sentence")
    ])
    func whetherTheDeviceMatchesIsPassedOnAsRateCueSaysIt(_ match: String, _ text: String) throws {
        let playing = NowPlaying(state: .playing, position: 12, track: Self.track, volume: 100)
        // The two formats are the same here, and nothing is made of it.
        let device = #""certaintyLevel": "decoderConfirmed", "displayRateHz": 44100, "displayBitDepth": 24, "deviceRateHz": 44100, "deviceBitDepth": 24"#
        let status = try Self.rateCue("\(device), \"deviceMatch\": \"\(match)\", \"deviceMatchText\": \"\(text)\"")
        let said = StateBuilder.make(music: .success(playing), rateCue: status, now: Self.now)
        #expect((said.json["device"] as? [String: Any])?["match"] as? String == match)
        #expect((said.json["device"] as? [String: Any])?["matchText"] as? String == text)
        // The apps there are say of a notice they do not know that it needs a newer app.
        #expect(said.notices.isEmpty)

        // An older RateCue does not say, and a sentence without its word is worth nothing.
        for silent in [device, "\(device), \"deviceMatchText\": \"\(text)\"", "\(device), \"deviceMatch\": 1, \"deviceMatchText\": \"\(text)\""] {
            let without = StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue(silent), now: Self.now)
            #expect(Set(try #require(without.json["device"] as? [String: Any]).keys) == ["rateHz", "bitDepth", "switching"])
            // A change of it alone is a change of the state.
            #expect(!said.looksTheSame(as: without))
        }
        let alone = StateBuilder.make(music: .success(playing), rateCue: try Self.rateCue("\(device), \"deviceMatch\": \"\(match)\""), now: Self.now)
        #expect((alone.json["device"] as? [String: Any])?["match"] as? String == match)
        #expect((alone.json["device"] as? [String: Any])?["matchText"] == nil)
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

    /// A place comes with no track of its own. It is for the one that the state last named, and in another nobody has asked for it.
    @Test func aMoveMeantForTheTrackBeforeMovesNothing() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        let playing = try #require(try music.nowPlaying().track?.databaseID)
        try service.transport(.seek(60), inTrack: playing)
        let moved = RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was moved.")
        #expect(error { try service.transport(.seek(200), inTrack: playing - 1) } == moved)
        #expect(music.sent == ["seek 60.0"])
        // With none named it is for whatever plays. Another command is for Music, whatever plays.
        try service.transport(.seek(30))
        try service.transport(.pause, inTrack: playing - 1)
        #expect(music.sent == ["seek 60.0", "seek 30.0", "pause"])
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

    @Test func aMusicThatShowsAnAlertIsSentNothingThatPlays() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        music.showsAnAlert = true
        let service = MusicService(music: music, pacing: music)
        let refused = RemoteError(
            .playFailed, "Music is showing a message on the Mac's screen, and plays nothing until it is answered there. Nothing was sent to Music."
        )
        let track = ItemReference.catalog(albumID: 193085545, trackID: 3)
        #expect(error { _ = try service.play(track, album: Self.album, country: "us") } == refused)
        #expect(error { _ = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us") } == refused)
        #expect(error { try service.playNext(track, album: Self.album, country: "us") } == refused)
        // A tap on play or on next would wait behind the alert and be acted on when it closes.
        #expect(error { try service.transport(.play) } == refused)
        #expect(error { try service.transport(.next) } == refused)
        #expect(music.sent.isEmpty)
        #expect(music.linedUpNext.isEmpty)
        // With the alert answered at the Mac, the same choice plays.
        music.showsAnAlert = false
        #expect(try service.play(track, album: Self.album, country: "us").error == nil)
    }

    @Test func anAlertThatComesWithTheFirstPlayEndsTheChoiceWithNoPlayAfterIt() throws {
        // As on the Hi-Fi Mac on Dec 24, 2026: Music put up an alert 0.2 seconds after the first play
        // of a chosen track, and the plays sent after it all ran when the alert was closed.
        let music = music()
        music.alertComesAtPlay = 1
        let service = MusicService(music: music, pacing: music)
        var stages: [PlayStage] = []
        let result = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us", report: { stages.append($0) })
        #expect(result.outcome.failure == .musicShowsAnAlert)
        #expect(!result.outcome.played)
        #expect(result.error == RemoteError(
            .playFailed, "Music is showing a message on the Mac's screen, and plays nothing until it is answered there. Nothing more was sent to Music."
        ))
        #expect(music.sent.filter { $0 == "play" }.count == 1)
        #expect(stages.last == .failed(.musicShowsAnAlert))
    }

    @Test func theStarMarksThePlayingTrackAndNoOther() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        let playing = try #require(try music.nowPlaying().track)
        #expect(playing.favorite == false)
        try service.setFavorite(true, ofTrack: playing.databaseID)
        #expect(try music.nowPlaying().track?.favorite == true)
        #expect(music.sent == ["favourite on \(playing.databaseID)"])
        try service.setFavorite(false, ofTrack: playing.databaseID)
        #expect(try music.nowPlaying().track?.favorite == false)
        // A tap that arrives after Music has gone on to another track marks nothing, and Music is
        // not told to mark anything.
        let moved = RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was marked.")
        #expect(error { try service.setFavorite(true, ofTrack: playing.databaseID + 1) } == moved)
        #expect(music.favorites.isEmpty)
        #expect(music.sent.count == 2)
        // What plays is untouched by any of it.
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.databaseID == playing.databaseID)
        // A Music that shows an alert keeps what it is sent until the alert is closed. So it is
        // sent no mark.
        music.showsAnAlert = true
        let alert = RemoteError(.playFailed, MusicFitness.alertWords + " Nothing was sent to Music.")
        #expect(error { try service.setFavorite(true, ofTrack: playing.databaseID) } == alert)
        #expect(music.favorites.isEmpty)
        #expect(music.sent.count == 2)
    }

    @Test func thePlayingTrackIsAddedToAPlaylistOnceAndToNoneThatTakesNoTrack() throws {
        let music = music()
        music.playlists = [
            LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 0, takesTracks: true),
            LibraryEntry(persistentID: "00000000000000AC", title: "Recently Played", trackCount: 9)
        ]
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        let playing = try #require(try music.nowPlaying().track)
        // The list says which playlist takes a track.
        #expect(try service.playlists().map(\.takesTracks) == [true, false])
        try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB")
        // It goes after the two the playlist had, and Music was told to add the one track.
        #expect(music.playlistContents["00000000000000AB"]?.map(\.title) == ["So What", "Blue in Green", playing.title])
        #expect(music.sent.filter { $0.hasPrefix("add ") } == ["add \(playing.databaseID) to 00000000000000AB"])
        // A second tap adds no second copy: a handset has nobody to ask whether it is wanted twice.
        let already = RemoteError(.notAdded, "The track is in that playlist already. Nothing was added.")
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") } == already)
        #expect(music.playlistContents["00000000000000AB"]?.count == 3)
        // A playlist Music fills by a rule takes no track, and one Music no longer has takes none.
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AC") }?.code == .notAdded)
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000FF") }
            == RemoteError(.notAdded, "Music no longer has that playlist. Nothing was added."))
        // A tap that arrives after Music has gone on to another track adds nothing, and Music is
        // not told to add anything.
        let sent = music.sent.count
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID + 1, playlist: "00000000000000AB") }
            == RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was added."))
        #expect(music.sent.count == sent)
        // What plays is untouched by any of it.
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.databaseID == playing.databaseID)
    }

    @Test func aTrackFromOutsideTheLibraryIsAskedIntoItAndAddedWhenItIsThere() throws {
        let music = music()
        music.playlists = [LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 0, takesTracks: true)]
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        // A track of Apple Music that is not in the library: Music adds it to no playlist as it is.
        music.playsFromOutsideTheLibrary = true
        let service = MusicService(music: music, pacing: music)
        let playing = try #require(try music.nowPlaying().track)
        let began = music.now()
        // It is asked into the library once, waited for, and added when Music has it there. The
        // answer says that it went into the library.
        #expect(try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB"))
        #expect(music.sent.filter { $0.hasPrefix("library ") } == ["library \(playing.databaseID)"])
        #expect(music.playlistContents["00000000000000AB"]?.map(\.title) == ["So What", "Blue in Green", playing.title])
        #expect(music.now() - began >= music.takesIntoTheLibraryIn)
        #expect(music.now() - began < MusicService.libraryWait)
        // A second tap finds it in the library, asks nothing into it, and adds no second copy.
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") }
            == RemoteError(.notAdded, "The track is in that playlist already. Nothing was added."))
        #expect(music.sent.filter { $0.hasPrefix("library ") }.count == 1)
        #expect(music.playlistContents["00000000000000AB"]?.count == 3)
        // What plays is untouched by any of it.
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.databaseID == playing.databaseID)
    }

    @Test func aTrackTheLibraryDoesNotHaveInTimeOrDoesNotTakeIsSaidInWords() throws {
        let playlist = LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 0, takesTracks: true)
        // A library that is slow to have the track: it is waited for so long and no longer, and
        // the words say where the track is.
        let slow = music()
        slow.playlists = [playlist]
        slow.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        slow.playsFromOutsideTheLibrary = true
        slow.takesIntoTheLibraryIn = 60
        var service = MusicService(music: slow, pacing: slow)
        var playing = try #require(try slow.nowPlaying().track)
        let began = slow.now()
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") } == RemoteError(
            .notAdded,
            "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. Asking again adds it once Music has it."
        ))
        #expect(slow.now() - began >= MusicService.libraryWait)
        #expect(slow.now() - began <= MusicService.libraryWait + MusicService.libraryLookEvery)
        #expect(slow.playlistContents["00000000000000AB"]?.count == 2)
        // Asked again when Music has it, it is added, and the library is not asked a second time
        // to take what it has.
        slow.sleep(60)
        #expect(try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") == false)
        #expect(slow.playlistContents["00000000000000AB"]?.count == 3)
        #expect(slow.sent.filter { $0.hasPrefix("library ") }.count == 1)

        // A Music that does not take the track into the library: nothing is waited for.
        let unwilling = music()
        unwilling.playlists = [playlist]
        unwilling.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        unwilling.playsFromOutsideTheLibrary = true
        unwilling.refusesTheLibraryWith = -10006
        service = MusicService(music: unwilling, pacing: unwilling)
        playing = try #require(try unwilling.nowPlaying().track)
        let asked = unwilling.now()
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") } == RemoteError(
            .notAdded, "Music did not take the track into the library, and it adds to a playlist only what is there. It gave its error -10006."
        ))
        #expect(unwilling.now() == asked)
        #expect(unwilling.playlistContents["00000000000000AB"]?.count == 2)
    }

    private static let evening = "00000000000000AB", morning = "00000000000000AD"
    /// As long as the track that plays in the tests below, and an edition that is not.
    private static let itself = LibraryTwin(persistentID: "00000000000000E1", duration: 328.887)
    private static let otherEdition = LibraryTwin(persistentID: "00000000000000C1", duration: 328.839)

    /// A Music that plays a track of Apple Music from outside a library that has `editions` under the same words.
    private func outside(_ editions: [LibraryTwin], length: Double? = 328.887) throws -> (music: FakeMusic, service: MusicService, databaseID: Int) {
        let music = music()
        music.playlists = [
            LibraryEntry(persistentID: Self.evening, title: "Evening", trackCount: 0, takesTracks: true),
            LibraryEntry(persistentID: Self.morning, title: "Morning", trackCount: 0, takesTracks: true),
            LibraryEntry(persistentID: "00000000000000AC", title: "Recently Played", trackCount: 9)
        ]
        music.begin(FakeMusic.Album(title: "Time Out", tracks: ["Take Five"]), at: 60, length: length, moving: false)
        music.playsFromOutsideTheLibrary = true
        music.otherEditions = editions
        return (music, MusicService(music: music, pacing: music), try #require(try music.nowPlaying().track).databaseID)
    }

    @Test(arguments: [[itself, otherEdition], [otherEdition, itself]]) func ofTwoEditionsInTheLibraryTheOneThatPlaysIsAdded(editions: [LibraryTwin]) throws {
        let (music, service, databaseID) = try outside(editions)
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) == false)
        #expect(music.sent == ["add 00000000000000E1 to 00000000000000AB"])
        #expect(music.playlistContents[Self.evening]?.map(\.persistentID).last == "00000000000000E1")
        // It is there now, and not added again.
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
            == RemoteError(.notAdded, "The track is in that playlist already. Nothing was added."))
        #expect(music.sent.count == 1)
    }

    /// Whether the library lists the new one first or last.
    @Test(arguments: [true, false]) func anotherEditionInTheLibraryIsLeftAloneAndTheOneThatPlaysGoesIn(otherFirst: Bool) throws {
        // A length in whole seconds is no hindrance here: the one that was not there before is the one asked for.
        for length in [328.887, 330] {
            let (music, service, databaseID) = try outside([Self.otherEdition], length: length)
            music.listsOtherEditionsFirst = otherFirst
            #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening))
            #expect(music.sent.first == "library \(databaseID)")
            #expect(music.sent.count == 2)
            let added = try #require(music.playlistContents[Self.evening]?.last)
            #expect(added.title == "Take Five")
            #expect(added.persistentID != Self.otherEdition.persistentID)
        }
        // A library that never has it: the words say what it has.
        let (music, service, databaseID) = try outside([Self.otherEdition])
        music.takesIntoTheLibraryIn = 60
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }?.message
            == "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist. The library has another edition of it, which was left alone. Asking again adds it once Music has it.")
        #expect(music.playlistContents[Self.evening]?.count == 2)
    }

    /// A length in whole seconds, or none, does not tell the library's copy from another edition. What was asked for does.
    @Test(arguments: [328.887, 330, nil] as [Double?]) func aTrackThatWasAskedIntoTheLibraryIsKnownAgain(length: Double?) throws {
        // An edition that could be it as well, once there is something to compare.
        let (music, service, databaseID) = try outside([], length: length)
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening))
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
            == RemoteError(.notAdded, "The track is in that playlist already. Nothing was added."))
        // For a second playlist, and not asked into the library again.
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.morning) == false)
        #expect(music.sent.filter { $0.hasPrefix("library ") }.count == 1)
        #expect(music.playlistContents[Self.morning]?.map(\.persistentID) == [try #require(music.playlistContents[Self.evening]?.last).persistentID])
        // Where another edition has come into the library since, there are two that were not there before. Two exact
        // lengths tell them apart, and the one that plays is known still: it is in that playlist already.
        music.otherEditions = [Self.otherEdition]
        let said = error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.morning) }?.message
        if length == 328.887 {
            #expect(said == "The track is in that playlist already. Nothing was added.")
        } else {
            #expect(said?.hasPrefix("The library has 2 tracks ") == true, "\(said ?? "no error")")
        }
    }

    @Test func whatWasAskedIntoTheLibraryIsKnownOfThatTrackAlone() throws {
        let (music, service, databaseID) = try outside([], length: 330)
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening))
        // Another track under the same number, which was not asked into the library. The library has one edition under
        // its words, and a length in whole seconds does not say whether that is the one that plays.
        music.begin(FakeMusic.Album(title: "Time Out", tracks: ["Blue Rondo"]), at: 60, length: 330, moving: false)
        let next = try #require(try music.nowPlaying().track)
        #expect(next.databaseID == databaseID)
        music.otherEditions = [LibraryTwin(persistentID: "00000000000000C2", duration: 330)]
        let sent = music.sent
        // Held against what the library had before the first track was asked in, that edition would be taken for a
        // copy that has come since, and it would be added.
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: next.databaseID, playlist: Self.evening) } == RemoteError(
            .notAdded,
            "The library has a track with this title, artist and album, and Music does not say whether that is the one that plays. Nothing was added. It can be added at the Mac."
        ))
        #expect(music.sent == sent)
        #expect(music.playlistContents[Self.evening]?.map(\.title) == ["So What", "Blue in Green", "Take Five"])
    }

    /// Music said that it took nothing. An edition that comes into the library by another way is then no copy of the track.
    @Test func whatMusicDidNotTakeIsNotRememberedAsAskedIn() throws {
        let (music, service, databaseID) = try outside([], length: 330)
        music.refusesTheLibraryWith = -10006
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }?.message
            .hasPrefix("Music did not take the track into the library") == true)
        // An edition comes into the library by another way, and its length in whole seconds says nothing.
        music.refusesTheLibraryWith = nil
        music.otherEditions = [LibraryTwin(persistentID: "00000000000000C2", duration: 330)]
        let sent = music.sent
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(
            .notAdded,
            "The library has a track with this title, artist and album, and Music does not say whether that is the one that plays. Nothing was added. It can be added at the Mac."
        ))
        #expect(music.sent == sent)
        #expect(music.playlistContents[Self.evening]?.count == 2)
    }

    /// On the way by what was there before, too: a track that has come with another edition's length is not the one that was asked in.
    @Test func whatCameWithAnotherEditionsLengthIsNotTheOneThatWasAskedIn() throws {
        let (music, service, databaseID) = try outside([])
        music.takesIntoTheLibraryIn = 60
        let notThere = "Music was asked to put the track in the library, and it was not there after 12 seconds. Nothing was added to the playlist."
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }?.message
            == notThere + " Asking again adds it once Music has it.")
        // Another edition comes into the library by another way, before the one that was asked for.
        music.otherEditions = [Self.otherEdition]
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }?.message
            == notThere + " The library has another edition of it, which was left alone. Asking again adds it once Music has it.")
        #expect(!music.sent.contains { $0.hasPrefix("add ") })
        #expect(music.playlistContents[Self.evening]?.count == 2)
        // Once Music has the one that was asked for, that one goes in.
        music.sleep(60)
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) == false)
        let added = try #require(music.playlistContents[Self.evening]?.last)
        #expect(added.title == "Take Five")
        #expect(added.persistentID != Self.otherEdition.persistentID)
        #expect(music.sent.filter { $0.hasPrefix("library ") }.count == 2)
    }

    /// An error of Music's says that something went wrong, and not always that nothing was added.
    @Test func anErrorToTheAddIsHeldAgainstThePlaylist() throws {
        // It added the track all the same, and the playlist shows it.
        var (music, service, databaseID) = try outside([Self.itself])
        music.addsAndGivesTheError = -609
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) == false)
        #expect(music.playlistContents[Self.evening]?.count == 3)
        #expect(music.sent == ["add 00000000000000E1 to 00000000000000AB"])
        // It added nothing: the playlist does not show the track, and the words have what Music gave.
        (music, service, databaseID) = try outside([Self.itself])
        music.refusesToAddWith = -10006
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
            == RemoteError(.notAdded, "Music did not add the track to the playlist. It gave its error -10006."))
        #expect(music.playlistContents[Self.evening]?.count == 2)
        // It does not say what the playlist has after it, so nobody knows.
        (music, service, databaseID) = try outside([Self.itself])
        music.addsAndGivesTheError = -609
        music.playlistLookFailsWith = (-1700, 1)
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(
            .notConfirmed,
            "Music gave its error -609 when it was told to add the track, and then did not say whether the playlist has it. Look there before adding it again."
        ))
        #expect(music.sent == ["add 00000000000000E1 to 00000000000000AB"])
    }

    @Test func editionsThatCannotBeToldApartAreRefused() throws {
        let twice = LibraryTwin(persistentID: "00000000000000E2", duration: 328.887)
        let (music, service, databaseID) = try outside([Self.itself, twice, Self.otherEdition])
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(
            .notAdded, "The library has 2 tracks with this title, artist and album, and Music does not say which of them plays. Nothing was added. It can be added at the Mac."
        ))
        #expect(music.sent.isEmpty)
        // Music gives the length in whole seconds, or not at all.
        for length in [328, nil] as [Double?] {
            let (music, service, databaseID) = try outside([Self.otherEdition], length: length)
            #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(
                .notAdded,
                "The library has a track with this title, artist and album, and Music does not say whether that is the one that plays. Nothing was added. It can be added at the Mac."
            ))
            #expect(music.sent.isEmpty)
        }
    }

    @Test func aQuestionMusicDoesNotAnswerIsNotTakenForANo() throws {
        // Whether the library has the track.
        var (music, service, databaseID) = try outside([Self.itself])
        music.libraryLookFailsWith = -1700
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
            == RemoteError(.notAdded, "Music did not say whether its library has the track, and gave its error -1700. Nothing was added."))
        #expect(music.sent.isEmpty)
        // Whether the playlist has it.
        (music, service, databaseID) = try outside([Self.itself])
        music.playlistLookFailsWith = (-1700, 0)
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
            == RemoteError(.notAdded, "Music did not say whether that playlist has the track already, and gave its error -1700. Nothing was added."))
        #expect(music.sent.isEmpty)
        // The same, for a track that went into the library for it.
        (music, service, databaseID) = try outside([])
        music.playlistLookFailsWith = (-1700, 0)
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }?.message.hasSuffix(
            "Nothing was added. Music was asked to put the track in the library, and that was not undone."
        ) == true)
        #expect(music.sent == ["library \(databaseID)"])
        #expect(music.playlistContents[Self.evening]?.count == 2)
    }

    /// A question that was not answered has added nothing. A command may have been carried out all the same.
    @Test(arguments: FakeMusic.Silence.allCases) func aMusicThatDoesNotAnswerInTimeIsToldByWhatThatLeavesOpen(silence: FakeMusic.Silence) throws {
        let (music, service, databaseID) = try outside(silence == .intoTheLibrary ? [] : [Self.itself])
        music.isSilentAt = silence
        let (words, sent) = switch silence {
        case .libraryLook, .playlistLook: ("Music did not answer in time. Nothing was added.", [String]())
        case .intoTheLibrary:
            ("Music was asked to put the track in the library, and did not answer in time. Nothing was added to the playlist.", ["library \(databaseID)"])
        case .add:
            ("Music was told to add the track, and did not answer in time. Look in the playlist before adding it again.", ["add 00000000000000E1 to 00000000000000AB"])
        }
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(silence == .add ? .notConfirmed : .musicTimeout, words))
        #expect(music.sent == sent)
        // Asked again once Music answers, the track is there once.
        music.isSilentAt = nil
        music.sleep(10)
        let again = error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) }
        #expect(again == (silence == .add ? RemoteError(.notAdded, "The track is in that playlist already. Nothing was added.") : nil))
        #expect(music.playlistContents[Self.evening]?.count == 3)
    }

    @Test func aPlaylistThatTakesNoTrackHasNothingAskedIntoTheLibrary() throws {
        let (music, service, databaseID) = try outside([])
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: "00000000000000AC") }?.message.contains("by a rule of its own") == true)
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: "00000000000000FF") }
            == RemoteError(.notAdded, "Music no longer has that playlist. Nothing was added."))
        #expect(music.sent.isEmpty)
    }

    /// Music gives no error for some things it does not do.
    @Test func whatThePlaylistDoesNotShowIsNotSaidToBeAdded() throws {
        for addsNothing in [true, false] {
            let what = addsNothing ? "the playlist does not show it" : "then did not say whether the playlist has it"
            let words = "Music was told to add the track and gave no error, and \(what). Look there before adding it again."
            let (music, service, databaseID) = try outside([Self.itself])
            // It adds nothing, or it no longer answers what the playlist has.
            music.addsNothing = addsNothing
            if !addsNothing { music.playlistLookFailsWith = (-1700, 1) }
            let began = music.now()
            #expect(error { try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) } == RemoteError(.notConfirmed, words))
            // It was told once, and looked at for a while.
            #expect(music.sent == ["add 00000000000000E1 to 00000000000000AB"])
            #expect(music.now() - began >= MusicService.playlistWait)
            #expect(music.now() - began <= MusicService.playlistWait + MusicService.libraryLookEvery)
        }
        // One that is slow to show it.
        let (music, service, databaseID) = try outside([Self.itself])
        music.showsWhatItAddedAfter = 1.2
        #expect(try service.addToPlaylist(trackWithDatabaseID: databaseID, playlist: Self.evening) == false)
        #expect(music.sent.count == 1)
    }

    @Test func aTrackMusicWillNotAddAndAMusicInAnAlertAreSaidInWords() throws {
        let music = music()
        music.playlists = [LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 0, takesTracks: true)]
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        let service = MusicService(music: music, pacing: music)
        let playing = try #require(try music.nowPlaying().track)
        music.refusesToAddWith = -1731
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") }
            == RemoteError(.notAdded, "Music did not add the track to the playlist. It gave its error -1731."))
        #expect(music.playlistContents["00000000000000AB"]?.count == 2)
        // A Music that shows an alert keeps what it is sent until the alert is closed. It is sent nothing.
        music.refusesToAddWith = nil
        music.showsAnAlert = true
        let sent = music.sent.count
        #expect(error { try service.addToPlaylist(trackWithDatabaseID: playing.databaseID, playlist: "00000000000000AB") }
            == RemoteError(.playFailed, MusicFitness.alertWords + " Nothing was sent to Music."))
        #expect(music.sent.count == sent)
    }

    @Test func theStateSaysWhetherTheTrackIsAFavouriteWhenMusicSays() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        func star() throws -> Any? {
            (StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date()).json["track"] as? [String: Any])?["favorite"]
        }
        #expect(try star() as? Bool == false)
        music.favorites = [try #require(try music.nowPlaying().track).databaseID]
        #expect(try star() as? Bool == true)
        // A Music that does not say gives no field, and a handset then shows no star.
        music.saysFavorites = false
        #expect(try star() == nil)
    }

    @Test func aMusicThatShowsAnAlertIsSaidInTheState() throws {
        let music = music()
        let now = try music.nowPlaying()
        let shown = StateBuilder.make(music: .success(now), rateCue: nil, now: Date(), showsAnAlert: true)
        #expect(shown.notices.contains("musicShowsAlert"))
        let none = StateBuilder.make(music: .success(now), rateCue: nil, now: Date())
        #expect(!none.notices.contains("musicShowsAlert"))
    }

    @Test func aTrackMusicHasNoFileForIsRefusedWithNothingSent() throws {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Time Out", tracks: Self.album.tracks.map(\.title)))
        music.tracksWithNoFile = ["D1713CFD2CF13A31"]
        let service = MusicService(music: music, pacing: music)
        let refused = RemoteError(.playFailed, "Music has no file for that track, and does not play it. Nothing was sent to Music.")
        let inTheLibrary = ItemReference.library(persistentID: "D1713CFD2CF13A31")
        let inAPlaylist = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
        // Chosen to play: Music is not stopped for a track it has nothing to play of.
        #expect(error { _ = try service.play(inTheLibrary, album: nil, country: "us") } == refused)
        #expect(error { _ = try service.play(inAPlaylist, album: nil, country: "us") } == refused)
        // Chosen to play next: Music's window is not changed for it. On Dec 23, 2026 the Hi-Fi
        // Mac's Music took Play Next for such a track and put nothing next.
        #expect(error { try service.playNext(inTheLibrary, album: nil, country: "us") } == refused)
        #expect(error { try service.playNext(inAPlaylist, album: nil, country: "us") } == refused)
        #expect(music.sent.count == 4)
        #expect(music.sent.allSatisfy { $0.hasPrefix("look for ") })
        #expect(music.linedUpNext.isEmpty)
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.album == "Time Out")
        // The playlist itself is played all the same: Music passes the track over.
        #expect(try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us").error == nil)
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
        // Music's command for a track of a playlist, which plays that track and nothing after it.
        #expect(music.sent == [
            "playlist tracks 00000000000000AB", "look for playlist 00000000000000AB track D1713CFD2CF13A31", "stop",
            "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"
        ])
        #expect(result.outcome.playsOn == false)
        #expect(result.outcome.playCommands == 1)
    }

    /// The stand-in with a third track in its playlist, so that there is something to go on to.
    func musicWithThreeInThePlaylist() -> FakeMusic {
        let music = music()
        music.playlistContents["00000000000000AB"]?.append(
            LibraryEntry(persistentID: "00000000000000A5", title: "Flamenco Sketches", artist: "Miles Davis", album: "Kind of Blue")
        )
        return music
    }

    /// Sends this Music a skip and gives it time to act, and says what it is on then.
    func titleAfterASkip(_ music: FakeMusic) throws -> String? {
        try music.nextTrack()
        music.sleep(1)
        return try music.nowPlaying().track?.title
    }

    @Test func aPlaylistChosenAtItsFirstTrackIsPlayedWholeAndGoesOn() throws {
        let music = musicWithThreeInThePlaylist()
        let service = MusicService(music: music, pacing: music)
        let first = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1)
        let result = try service.play(first, album: nil, country: "us")
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "So What")
        // The playlist, and not the one track of it: on Dec 23, 2026 the owner's playlist chosen
        // at its first place played that track and stopped.
        #expect(music.sent == ["look for playlist 00000000000000AB track 00000000000000A1", "stop", "play playlist 00000000000000AB"])
        #expect(result.outcome.playsOn == true)
        #expect(!result.outcome.otherTrackBegun)
        #expect(try titleAfterASkip(music) == "Blue in Green")
    }

    @Test func aFirstTrackMusicPassesOverIsStoppedForAndPlayedByItself() throws {
        let music = musicWithThreeInThePlaylist()
        music.tracksNotTicked = ["00000000000000A1"]
        let service = MusicService(music: music, pacing: music)
        let first = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1)
        let result = try service.play(first, album: nil, country: "us")
        #expect(result.error == nil)
        #expect(result.outcome.played)
        // Music began the playlist at its second place. That was stopped, and the track chosen played.
        #expect(result.outcome.leftOn?.title == "So What")
        #expect(music.sent == [
            "look for playlist 00000000000000AB track 00000000000000A1", "stop", "play playlist 00000000000000AB", "stop",
            "play playlist 00000000000000AB from 00000000000000A1 at 1"
        ])
        #expect(result.outcome.otherTrackBegun)
        #expect(result.outcome.playsOn == false)
        // Nothing of the other track was heard: it was stopped before its position had moved.
        #expect(try titleAfterASkip(music) == "So What")
    }

    /// The playlist's second track, and what Music is sent for it where there is a way straight to it.
    static let secondOfThree = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
    static let begunForTheSecond = [
        "look for playlist 00000000000000AB track D1713CFD2CF13A31", "playlist tracks 00000000000000AB", "stop",
        "play playlist 00000000000000AB"
    ]
    static let secondByItself = "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"

    @Test func aPlaylistGoesOnFromATrackFurtherDown() throws {
        let music = musicWithThreeInThePlaylist()
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        var stages: [PlayStage] = []
        let result = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false, report: { stages.append($0) })
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        // The list is read before the stop, so that what plays goes on meanwhile.
        #expect(music.sent == Self.begunForTheSecond + ["further on by 1"])
        #expect(result.outcome.straight == .reached)
        #expect(result.outcome.playsOn == true)
        #expect(!result.outcome.otherTrackBegun)
        // The playlist's first track was left before it was heard, and as soon as it was on: it is the
        // one the playlist begins with, so Music's word on its shuffle needs no second look.
        #expect(result.outcome.heardOnTheWay == 0)
        #expect(result.outcome.secondsTotal < 2)
        #expect(stages == [.starting, .playing])
        #expect(try titleAfterASkip(music) == "Flamenco Sketches")
    }

    @Test func theTracksMusicPassesOverAreNotCounted() throws {
        // On Dec 25, 2026 the seventh place of a playlist whose second and fourth are not ticked was
        // the fourth track after its first.
        let music = musicWithThreeInThePlaylist()
        music.playlistContents["00000000000000AB"]?.insert(
            LibraryEntry(persistentID: "00000000000000A7", title: "All Blues", artist: "Miles Davis", album: "Kind of Blue", passedOver: .noFile), at: 1
        )
        music.tracksWithNoFile = ["00000000000000A7"]
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let fourth = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A5", index: 4)
        let result = try service.play(fourth, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(music.sent.last == "further on by 2")

        // One with none but such tracks before it is the one the playlist begins with.
        music.playlistContents["00000000000000AB"]?.removeFirst()
        let second = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
        let first = try service.play(second, album: nil, country: "us", shuffle: false)
        #expect(first.outcome.leftOn?.title == "Blue in Green")
        #expect(first.outcome.playsOn == true)
        #expect(first.outcome.straight == nil)
        #expect(music.sent.last == "play playlist 00000000000000AB")

    }

    @Test func aTrackThatIsPassedOverItselfIsPlayedByItself() throws {
        // The playlist never comes to it, so the playlist is not begun for it.
        let music = musicWithThreeInThePlaylist()
        music.playlistContents["00000000000000AB"]?.insert(
            LibraryEntry(persistentID: "00000000000000A7", title: "All Blues", artist: "Miles Davis", album: "Kind of Blue", passedOver: .unticked), at: 1
        )
        music.tracksNotTicked = ["00000000000000A7"]
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let unticked = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A7", index: 2)
        let result = try service.play(unticked, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "All Blues")
        #expect(result.outcome.playsOn == false)
        #expect(!result.outcome.otherTrackBegun)
        #expect(music.sent.suffix(2) == ["stop", "play playlist 00000000000000AB from 00000000000000A7 at 2"])
    }

    @Test func aTrackFurtherDownIsPlayedByItselfWhereThereIsNoWayStraightToIt() throws {
        // A helper that Music has not let in among its remotes, and nothing is asked in vain.
        let music = musicWithThreeInThePlaylist()
        music.furtherOn = .doesNotKnowTheHelper
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let result = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        #expect(result.outcome.playsOn == false)
        #expect(!result.outcome.otherTrackBegun)
        #expect(music.sent == ["look for playlist 00000000000000AB track D1713CFD2CF13A31", "stop", Self.secondByItself])
    }

    @Test func aTrackThatThePlaylistBeginsWithAsWellIsPlayedByItself() throws {
        // Music says the same of the two places. So it would be told a second time where it had gone
        // there at once, and end up on another track.
        let music = musicWithThreeInThePlaylist()
        let first = try #require(music.playlistContents["00000000000000AB"]?.first)
        music.playlistContents["00000000000000AB"]?.append(first)
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let fourth = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 4)
        let result = try service.play(fourth, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "So What")
        #expect(result.outcome.playsOn == false)
        #expect(result.outcome.straight == nil)
        #expect(music.sent.suffix(2) == ["stop", "play playlist 00000000000000AB from 00000000000000A1 at 4"])
    }

    @Test func aPlaylistThatCannotBeReadHasItsTrackPlayedByItself() throws {
        for error in [MusicError.unreadableReply, .failed(number: -1719, message: "Invalid index.")] {
            let music = musicWithThreeInThePlaylist()
            music.playlistTracksFailWith = error
            var service = MusicService(music: music, pacing: music)
            service.straight = music
            let result = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
            #expect(result.error == nil)
            #expect(result.outcome.leftOn?.title == "Blue in Green")
            #expect(result.outcome.playsOn == false)
            #expect(music.sent == Self.begunForTheSecond.dropLast() + [Self.secondByItself])
        }
        // A Music that does not answer is sent nothing more, and what plays goes on.
        let silent = musicWithThreeInThePlaylist()
        silent.playlistTracksFailWith = .timedOut
        var service = MusicService(music: silent, pacing: silent)
        service.straight = silent
        #expect(throws: (any Error).self) { try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false) }
        #expect(!silent.sent.contains("stop"))
    }

    @Test func aTrackMusicDoesNotGoToIsPlayedByItself() throws {
        // Music stays on the playlist's first track, which is stopped once it was told twice.
        let stays = musicWithThreeInThePlaylist()
        stays.goesFurtherOn = false
        var service = MusicService(music: stays, pacing: stays)
        service.straight = stays
        let stayed = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
        #expect(stayed.error == nil)
        #expect(stayed.outcome.leftOn?.title == "Blue in Green")
        #expect(stayed.outcome.straight == .stayed)
        #expect(stayed.outcome.otherTrackBegun)
        #expect(stayed.outcome.playsOn == false)
        #expect(stays.sent == Self.begunForTheSecond + ["further on by 1", "further on by 1", "stop", Self.secondByItself])

        // One that says it does not take it is not waited for.
        let refuses = musicWithThreeInThePlaylist()
        refuses.furtherOn = .refusesIt
        service = MusicService(music: refuses, pacing: refuses)
        service.straight = refuses
        let refused = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
        #expect(refused.outcome.leftOn?.title == "Blue in Green")
        #expect(refuses.sent == Self.begunForTheSecond + ["further on by 1", "stop", Self.secondByItself])
        #expect(refused.outcome.secondsTotal < stayed.outcome.secondsTotal - 2)

        // And one that goes to another track is stopped there, before that one is heard.
        let elsewhere = musicWithThreeInThePlaylist()
        elsewhere.goesTooFarBy = 1
        service = MusicService(music: elsewhere, pacing: elsewhere)
        service.straight = elsewhere
        let went = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
        #expect(went.error == nil)
        #expect(went.outcome.leftOn?.title == "Blue in Green")
        #expect(went.outcome.straight == .elsewhere)
        #expect(elsewhere.sent == Self.begunForTheSecond + ["further on by 1", "stop", Self.secondByItself])
    }

    @Test func aPlaylistThatDoesNotBeginHasTheTrackPlayedByItself() throws {
        let music = musicWithThreeInThePlaylist()
        // By the list Music gives, it plays the first and the second. It passes over both, and the third.
        music.tracksNotTicked = ["00000000000000A1", "D1713CFD2CF13A31", "00000000000000A5"]
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let result = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: false)
        #expect(result.error == nil)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        // Nothing had begun, so there is nothing to go on from and nothing to stop.
        #expect(music.sent == Self.begunForTheSecond + [Self.secondByItself])
        #expect(!result.outcome.otherTrackBegun)
        #expect(result.outcome.playsOn == false)
    }

    @Test func aTrackChosenToBeShuffledIsStillPlayedByItself() throws {
        let music = musicWithThreeInThePlaylist()
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let result = try service.play(Self.secondOfThree, album: nil, country: "us", shuffle: true)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        #expect(result.outcome.playsOn == false)
        #expect(music.sent == ["look for playlist 00000000000000AB track D1713CFD2CF13A31", "shuffle on", "stop", Self.secondByItself])
    }

    @Test func aTrackFurtherDownBehindAStationIsReachedInThePlaylistsOrder() throws {
        // Music's shuffle is on behind the station. So the playlist begins shuffled, is begun again in
        // its order, and Music is told to go on from the track that then plays.
        let music = musicBehindAStation(shuffled: true)
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let third = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A5", index: 3)
        let result = try service.play(third, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(result.outcome.playsOn == true)
        #expect(result.outcome.begunAgainForShuffle)
        #expect(music.sent.dropFirst(2) == [
            "stop", "play playlist 00000000000000AB", "shuffle off", "stop", "play playlist 00000000000000AB", "further on by 2"
        ])
    }

    @Test func aMusicOnAnotherTrackThanThePlaylistsFirstIsNotSentFurtherOn() throws {
        // Counted from there the place would be another track's. Music says that its shuffle is on a
        // third of a second later, and the playlist is begun again.
        let second = Self.secondOfThree
        let late = musicBehindAStation(shuffled: true)
        late.saysItsShuffleAfter = 0.35
        var service = MusicService(music: late, pacing: late)
        service.straight = late
        let result = try service.play(second, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        #expect(result.outcome.playsOn == true)
        #expect(late.sent == Self.begunForTheSecond + ["shuffle off", "stop", "play playlist 00000000000000AB", "further on by 1"])

        // Said later than half a second, the chosen track is played by itself.
        let later = musicBehindAStation(shuffled: true)
        later.saysItsShuffleAfter = 0.9
        service = MusicService(music: later, pacing: later)
        service.straight = later
        let alone = try service.play(second, album: nil, country: "us", shuffle: false)
        #expect(alone.outcome.leftOn?.title == "Blue in Green")
        #expect(alone.outcome.playsOn == false)
        #expect(alone.outcome.straight == nil)
        #expect(later.sent == Self.begunForTheSecond + ["stop", Self.secondByItself, "shuffle off"])
    }

    @Test func aTrackOfAnAlbumIsGoneStraightToAsWell() throws {
        let music = music()
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let result = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us", shuffle: false)
        #expect(result.error == nil)
        #expect(result.outcome.leftOn?.title == "Take Five")
        #expect(result.outcome.straight == .reached)
        #expect(result.outcome.playsOn == nil)
        #expect(music.sent.last == "further on by 2")
    }

    @Test func aTrackIsFoundWhereItNowIsInThePlaylist() {
        func entry(_ id: String, _ passedOver: PassedOver? = nil) -> LibraryEntry {
            LibraryEntry(persistentID: id, title: id, artist: "", album: "", passedOver: passedOver)
        }
        let list = PlaylistContents(persistentID: "00000000000000AB", title: "", tracks: [
            entry("A1"), entry("A2", .unticked), entry("A3"), entry("A1"), entry("A4", .noFile), entry("A5")
        ])
        #expect(list.way(to: "A1", at: 1)?.before == 0)
        #expect(list.way(to: "A3", at: 3)?.before == 1)
        #expect(list.way(to: "A5", at: 6)?.before == 3)
        // It stands in the first place as well, and Music says the same of both.
        #expect(list.way(to: "A1", at: 4) == nil)
        // The same track stands in it twice, and the place says which is meant.
        let twice = PlaylistContents(persistentID: "00000000000000AB", title: "", tracks: [entry("A1"), entry("A3"), entry("A5"), entry("A3")])
        #expect(twice.way(to: "A3", at: 2)?.before == 1)
        #expect(twice.way(to: "A3", at: 4)?.before == 3)
        // It moved since it was listed, or the place is none: the first one there is.
        #expect(list.way(to: "A5", at: 2)?.before == 3)
        #expect(list.way(to: "A1", at: 9)?.before == 0)
        #expect(list.way(to: "A5", at: 0)?.before == 3)
        #expect(["A1", "A3", "A5"].map { list.way(to: $0, at: 1)?.first } == ["A1", "A1", "A1"])
        // Gone from it, or passed over by Music.
        #expect(list.way(to: "FF", at: 1) == nil)
        #expect(list.way(to: "A2", at: 2) == nil)
        #expect(list.way(to: "A4", at: 5) == nil)
        // What Music begins with is the first it does not go past.
        let after = PlaylistContents(persistentID: "00000000000000AB", title: "", tracks: [entry("A2", .unticked), entry("A3"), entry("A5")])
        #expect(after.way(to: "A5", at: 3) == .init(first: "A3", before: 1))
    }

    @Test func aChoiceThatIsNotATrackOfAPlaylistSaysNothingOfPlayingOn() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        #expect(try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us").outcome.playsOn == nil)
        #expect(try service.play(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us").outcome.playsOn == nil)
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

    // MARK: Play Next

    /// A Music with an album on, as the listener has when a track is put next.
    func musicWithAnAlbumOn() -> FakeMusic {
        let music = music()
        music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green"]))
        return music
    }

    @Test func aFoundTrackIsPutAfterTheOneThatPlaysAndTheListGoesOnAfterIt() throws {
        let music = musicWithAnAlbumOn()
        let service = MusicService(music: music, pacing: music)
        try service.playNext(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us")
        // The one thing Music is sent: no stop, no play and no skip.
        #expect(music.sent == ["play next music://music.apple.com/us/album/193085545?i=3"])
        #expect(music.linedUpNext == ["Take Five"])
        #expect(try music.nowPlaying().state == .playing)
        #expect(try music.nowPlaying().track?.title == "So What")
        // It plays when the track that was playing is over, and the album goes on after it.
        try music.nextTrack()
        music.sleep(1)
        #expect(try music.nowPlaying().track?.title == "Take Five")
        #expect(music.linedUpNext.isEmpty)
        try music.nextTrack()
        music.sleep(1)
        #expect(try music.nowPlaying().track?.title == "Freddie Freeloader")
    }

    /// Music lists the tracks of a classical work under its name, and the row of one has only what
    /// follows that. On Dec 26, 2026 the helper looked for the whole title there, and found none.
    @Test func aTrackOfAWorkIsPutNextByWhatItsRowHasOfIt() throws {
        let album = CatalogAlbum(albumID: 7, title: "Two Sonatas", artist: "", tracks: [
            CatalogTrack(trackID: 71, albumID: 7, title: "Sonata No. 1 in C Major: I. Allegro (Live)", artist: "", album: "Two Sonatas", trackNumber: 1, duration: 244.35),
            CatalogTrack(trackID: 72, albumID: 7, title: "Sonata No. 2 in F Major: I. Allegro (Live)", artist: "", album: "Two Sonatas", trackNumber: 2, duration: 301.2)
        ])
        let music = musicWithAnAlbumOn()
        let link = try #require(MusicLink.album(7, track: 72)).text
        music.albums[link] = FakeMusic.Album(title: album.title, tracks: album.tracks.map(\.title))
        let service = MusicService(music: music, pacing: music)
        // The row of the other sonata has the same words, and its own time.
        music.rows[link] = SelectedRow(texts: ["I. Allegro", "4:04"])
        #expect(error { try service.playNext(.catalog(albumID: 7, trackID: 72), album: album, country: "us") }
            == RemoteError(.playFailed, "The track did not come up in Music's window."))
        #expect(music.linedUpNext.isEmpty)
        music.rows[link] = SelectedRow(texts: ["I. Allegro", "5:01"])
        try service.playNext(.catalog(albumID: 7, trackID: 72), album: album, country: "us")
        #expect(music.linedUpNext == ["Sonata No. 2 in F Major: I. Allegro (Live)"])
    }

    /// On Dec 26, 2026 the helper refused a clean track seven times in seven minutes. The row Music had
    /// selected had texts of 7, 7, 4, 16, 4 and 4 characters, and the title has 14.
    @Test func aCleanTrackIsPutNextWithThePictureInItsRow() throws {
        let album = CatalogAlbum(albumID: 8, title: "Made Up", artist: "", tracks: [
            CatalogTrack(trackID: 81, albumID: 8, title: "It's a Made Up", artist: "", album: "Made Up", trackNumber: 1, duration: 304.3)
        ])
        let music = musicWithAnAlbumOn()
        let link = try #require(MusicLink.album(8, track: 81)).text
        music.albums[link] = FakeMusic.Album(title: album.title, tracks: album.tracks.map(\.title))
        let row = SelectedRow(texts: ["popular", "popular", "Play", "It's a Made Up \u{FFFC}", "5:04", "More"])
        #expect(row.texts.map(\.count) == [7, 7, 4, 16, 4, 4])
        music.rows[link] = row
        try MusicService(music: music, pacing: music).playNext(.catalog(albumID: 8, trackID: 81), album: album, country: "us")
        #expect(music.linedUpNext == ["It's a Made Up"])
    }

    @Test func aTrackOfTheLibraryAndOneOfAPlaylistArePutNextAsTheTrackAlone() throws {
        let music = musicWithAnAlbumOn()
        let service = MusicService(music: music, pacing: music)
        try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us")
        // Music is asked whether it has the track before its window is changed for it.
        #expect(music.sent == ["look for library D1713CFD2CF13A31", "play next library D1713CFD2CF13A31"])
        try service.playNext(.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1), album: nil, country: "us")
        #expect(music.sent.suffix(2) == ["look for playlist 00000000000000AB track 00000000000000A1", "play next playlist 00000000000000AB track 00000000000000A1"])
        // Of two put next, the later plays first.
        #expect(music.linedUpNext == ["So What", "Blue in Green"])
        // A Music that is paused on a track takes one as well.
        try music.pause()
        try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us")
        #expect(music.linedUpNext.count == 3)
        #expect(try music.nowPlaying().state == .paused)
    }

    @Test func withNothingPlayingNothingIsPutNextAndMusicIsSentNothing() {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let nothing = RemoteError(.playFailed, "Nothing is playing to put it after.")
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us") } == nothing)
        #expect(error { try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us") } == nothing)
        #expect(music.sent.isEmpty)
        #expect(music.linedUpNext.isEmpty)
    }

    @Test func whatCannotBePutNextIsRefusedBeforeMusicsWindowIsChanged() {
        let music = musicWithAnAlbumOn()
        let service = MusicService(music: music, pacing: music)
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: 4), album: Self.album, country: "us") }?.code == .notStreamable)
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: 99), album: Self.album, country: "us") }?.code == .badRequest)
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: 3), album: nil, country: "us") }?.code == .badRequest)
        // More than one track: an album, a playlist, a part of the library.
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: nil), album: Self.album, country: "us") }?.code == .badRequest)
        #expect(error { try service.playNext(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us") }?.code == .badRequest)
        #expect(error { try service.playNext(.librarySet(LibraryScope(album: "Kind of Blue")), album: nil, country: "us") }?.code == .badRequest)
        // A track that has left the library, and one that has left its playlist, since they were listed.
        let gone = RemoteError(.playFailed, "Music no longer has what was chosen.")
        #expect(error { try service.playNext(.library(persistentID: "00000000000000FF"), album: nil, country: "us") } == gone)
        #expect(error { try service.playNext(.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000FF", index: 2), album: nil, country: "us") } == gone)
        #expect(!music.sent.contains { $0.hasPrefix("play next") })
        #expect(music.linedUpNext.isEmpty)
        #expect((try? music.nowPlaying())?.track?.title == "So What")
    }

    @Test func aMacThatHasNotAllowedMusicsWindowIsSaidInWordsAndSoIsATrackThatDidNotComeUp() {
        let music = musicWithAnAlbumOn()
        let service = MusicService(music: music, pacing: music)
        music.windowAllowed = false
        let refused = error { try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us") }
        #expect(refused?.code == .musicRefused)
        #expect(refused?.message.contains("System & App Protection Override") == true)
        // Given and withheld, as macOS 27.3 does while its own question waits at the Mac.
        music.fails = .windowWithheld
        let withheld = error { try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us") }
        #expect(withheld?.code == .musicRefused)
        #expect(withheld?.message.contains("may be waiting on the Mac's screen") == true)
        music.fails = nil
        #expect(music.linedUpNext.isEmpty)
        // The window allowed, and the track not shown in it: Music's stand-in has no page for this link.
        music.windowAllowed = true
        #expect(error { try service.playNext(.catalog(albumID: 193085545, trackID: 1), album: Self.album, country: "us") }
            == RemoteError(.playFailed, "The track did not come up in Music's window."))
        // A Music that is not running is named as for any request.
        music.fails = .notRunning
        #expect(error { try service.playNext(.library(persistentID: "D1713CFD2CF13A31"), album: nil, country: "us") }?.code == .musicNotRunning)
        #expect(music.linedUpNext.isEmpty)
    }

    // MARK: Shuffle

    @Test func shuffleIsOneCommandAndAFailureOfMusicIsNamed() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        try service.setShuffle(true)
        #expect(music.shuffle)
        try service.setShuffle(false)
        #expect(!music.shuffle)
        #expect(music.sent == ["shuffle on", "shuffle off"])
        music.fails = .notRunning
        #expect(error { try service.setShuffle(true) }?.code == .musicNotRunning)
    }

    @Test func aSettingThatMusicLetsGoByIsSaidInWords() throws {
        // A station is on, and Music leaves its shuffle off whatever it is sent.
        let music = musicBehindAStation(shuffled: false)
        let service = MusicService(music: music, pacing: music)
        let sentAt = music.now()
        #expect(error { try service.setShuffle(true) } == RemoteError(.playFailed, "Music leaves its shuffle off while this plays."))
        #expect(music.sent == ["shuffle on"], "It is sent once.")
        #expect((1.0...1.2).contains(music.now() - sentAt), "The Mac's other commands wait meanwhile.")
        // Off is how it stands by what Music says, so there is nothing to say of that.
        try service.setShuffle(false)

        music.keepsItsRepeat = true
        #expect(error { try service.setRepeat(.one) } == RemoteError(.playFailed, "Music leaves its repeat as it is while this plays."))
        try service.setRepeat(.off)

        // The same after a stop, with nothing on.
        try music.stop()
        #expect(error { try service.setShuffle(true) } == RemoteError(.playFailed, "Music leaves its shuffle off while nothing plays."))

        let kept = self.music()
        kept.shuffle = true
        kept.keepsItsShuffle = true
        kept.startPlaying(Self.station)
        #expect(error { try MusicService(music: kept, pacing: kept).setShuffle(false) }?.message == "Music leaves its shuffle on while this plays.")
    }

    @Test func aSettingIsTakenAsDoneWhereMusicSaysSoAMomentLateOrNotAtAll() throws {
        let late = music()
        late.saysASettingAfter = 0.7
        try MusicService(music: late, pacing: late).setShuffle(true)
        #expect(late.shuffle)
        #expect(late.now() >= 0.7)

        let silent = musicBehindAStation(shuffled: false)
        silent.saysItsShuffle = false
        try MusicService(music: silent, pacing: silent).setShuffle(true)
        #expect(silent.now() == 0, "There is nothing to wait for.")
    }

    @Test func aSettingIsNotSentIntoAnAlert() throws {
        let music = music()
        music.showsAnAlert = true
        let service = MusicService(music: music, pacing: music)
        #expect(error { try service.setShuffle(true) }?.message.hasSuffix("Nothing was sent to Music.") == true)
        #expect(error { try service.setRepeat(.all) }?.message.hasSuffix("Nothing was sent to Music.") == true)
        #expect(music.sent.isEmpty)
    }

    @Test func aPlaylistChosenShuffledHasShuffleTurnedOnBeforeMusicIsStopped() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true)
        #expect(result.error == nil)
        #expect(result.outcome.played)
        // After the question that says there is something to play, and before the stop.
        #expect(music.sent == ["look for playlist 00000000000000AB", "shuffle on", "stop", "play playlist 00000000000000AB"])
        // The stand-in's shuffled playlist begins with its last track.
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        #expect(music.shuffle)
    }

    @Test func aPlaylistChosenInItsOwnOrderHasShuffleTurnedOff() throws {
        let music = music()
        music.shuffle = true
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: false)
        #expect(result.outcome.played)
        #expect(music.sent == ["look for playlist 00000000000000AB", "shuffle off", "stop", "play playlist 00000000000000AB"])
        #expect(result.outcome.leftOn?.title == "So What")
        #expect(!music.shuffle)
    }

    @Test func aChoiceThatSaysNothingOfShuffleLeavesItAndOneThatAsksForWhatMusicHasSendsNothing() throws {
        let music = music()
        music.shuffle = true
        let service = MusicService(music: music, pacing: music)
        _ = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us")
        _ = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true)
        #expect(!music.sent.contains { $0.hasPrefix("shuffle") })
        #expect(music.shuffle)
    }

    @Test func aPlaylistWithNoTracksChosenShuffledChangesNothing() throws {
        let music = music()
        music.playlists.append(LibraryEntry(persistentID: "00000000000000EE", title: "Nothing yet", trackCount: 0))
        music.playlistContents["00000000000000EE"] = []
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000EE"), album: nil, country: "us", shuffle: true)
        #expect(result.outcome.failure == .emptyPlaylist)
        // Nothing to play, so nothing is set either.
        #expect(music.sent == ["look for playlist 00000000000000EE"])
        #expect(!music.shuffle)
    }

    @Test func aPlaylistPlayedFromOneOfItsTracksShuffledStillBeginsWithThatTrack() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let second = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
        let result = try service.play(second, album: nil, country: "us", shuffle: true)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "Blue in Green")
        #expect(music.sent == [
            "look for playlist 00000000000000AB track D1713CFD2CF13A31", "shuffle on", "stop",
            "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"
        ])
        // And so does the first track: a shuffled Music begins a playlist where it likes, so the
        // playlist is not played whole for it.
        let shuffled = self.music()
        let first = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1)
        let begun = try MusicService(music: shuffled, pacing: shuffled).play(first, album: nil, country: "us", shuffle: true)
        #expect(begun.outcome.leftOn?.title == "So What")
        #expect(shuffled.sent.last == "play playlist 00000000000000AB from 00000000000000A1 at 1")
        #expect(begun.outcome.playsOn == false)
    }

    static let station = FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])

    /// The stand-in with a station on, as the Hi-Fi Mac's Music stood on Dec 25, 2026: it says its
    /// shuffle is off, and its setting for the library is `shuffled`. Its playlist has three tracks.
    func musicBehindAStation(shuffled: Bool) -> FakeMusic {
        let music = musicWithThreeInThePlaylist()
        music.shuffleIsTheLibrarysAlone = true
        music.shuffle = shuffled
        music.startPlaying(Self.station)
        return music
    }

    @Test func aPlaylistThatBeginsShuffledBehindAStationIsBegunAgainInItsOrder() throws {
        let music = musicBehindAStation(shuffled: true)
        let service = MusicService(music: music, pacing: music)
        #expect(try music.nowPlaying().shuffle == false)
        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let result = try service.play(evening, album: nil, country: "us", shuffle: false)
        #expect(result.error == nil)
        #expect(result.outcome.played)
        #expect(result.outcome.leftOn?.title == "So What")
        // By what Music said at first there was nothing to set. It said otherwise once it had begun.
        #expect(music.sent == [
            "look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB",
            "shuffle off", "stop", "play playlist 00000000000000AB"
        ])
        #expect(result.outcome.begunAgainForShuffle)
        #expect(result.outcome.playCommands == 2)
        // The track Music picked was stopped before it was heard, which takes the stand-in 1.2 seconds.
        #expect(result.outcome.secondsTotal < 2)
        #expect(!music.shuffle)
        #expect(try titleAfterASkip(music) == "Blue in Green")

        // Music keeps the setting, so the next choice behind a station begins right at once.
        music.startPlaying(Self.station)
        let before = music.sent.count
        let next = try service.play(evening, album: nil, country: "us", shuffle: false)
        #expect(next.outcome.leftOn?.title == "So What")
        #expect(music.sent.dropFirst(before) == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])
        #expect(!next.outcome.begunAgainForShuffle)
        #expect(next.outcome.playCommands == 1)
    }

    @Test func aPlaylistAskedForShuffledThatBeginsInItsOrderBehindAStationIsBegunAgainShuffled() throws {
        let music = musicBehindAStation(shuffled: false)
        let service = MusicService(music: music, pacing: music)
        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let result = try service.play(evening, album: nil, country: "us", shuffle: true)
        #expect(result.outcome.played)
        // The first "on" was sent while the station was on, and Music let it go by.
        #expect(music.sent == [
            "look for playlist 00000000000000AB", "shuffle on", "stop", "play playlist 00000000000000AB",
            "shuffle on", "stop", "play playlist 00000000000000AB"
        ])
        #expect(result.outcome.begunAgainForShuffle)
        // The stand-in's shuffled playlist begins with its last track.
        #expect(result.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(music.shuffle)
        // The track that began the playlist's order was stopped before it was heard, 1.2 seconds in.
        #expect(result.outcome.secondsTotal < 2.3)

        // With the setting on already, though Music said "off", the playlist begins as asked.
        let on = musicBehindAStation(shuffled: true)
        let once = try MusicService(music: on, pacing: on).play(evening, album: nil, country: "us", shuffle: true)
        #expect(once.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(!once.outcome.begunAgainForShuffle)
        #expect(on.sent == ["look for playlist 00000000000000AB", "shuffle on", "stop", "play playlist 00000000000000AB"])
    }

    @Test func aPlaylistChosenAtItsFirstTrackBehindAStationGoesOnInItsOrder() throws {
        let music = musicBehindAStation(shuffled: true)
        let service = MusicService(music: music, pacing: music)
        let first = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1)
        let result = try service.play(first, album: nil, country: "us", shuffle: false)
        #expect(result.error == nil)
        #expect(result.outcome.leftOn?.title == "So What")
        // Begun again as the playlist, and not played as the track by itself, after which Music stops.
        #expect(music.sent == [
            "look for playlist 00000000000000AB track 00000000000000A1", "stop", "play playlist 00000000000000AB",
            "shuffle off", "stop", "play playlist 00000000000000AB"
        ])
        #expect(result.outcome.playsOn == true)
        #expect(!result.outcome.otherTrackBegun)
        #expect(try titleAfterASkip(music) == "Blue in Green")
    }

    @Test func aTrackByItselfBehindAStationIsPlayedOnceAndTheSettingIsMadeWhatWasAsked() throws {
        let choices: [(ItemReference, sent: [String])] = [
            (.library(persistentID: "D1713CFD2CF13A31"), ["look for library D1713CFD2CF13A31", "stop", "play library D1713CFD2CF13A31"]),
            (.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2), [
                "look for playlist 00000000000000AB track D1713CFD2CF13A31", "stop", "play playlist 00000000000000AB from D1713CFD2CF13A31 at 2"
            ])
        ]
        for (reference, sent) in choices {
            let music = musicBehindAStation(shuffled: true)
            let result = try MusicService(music: music, pacing: music).play(reference, album: nil, country: "us", shuffle: false)
            #expect(result.outcome.played, "\(reference)")
            #expect(result.outcome.leftOn?.title == "Blue in Green", "\(reference)")
            // Without the last, the state would say that Music is shuffled, and nobody asked for that.
            #expect(music.sent == sent + ["shuffle off"], "\(reference)")
            #expect(try music.nowPlaying().shuffle == false, "\(reference)")
            #expect(!result.outcome.begunAgainForShuffle, "\(reference)")
        }
    }

    @Test func aChoiceBehindAStationThatAsksNothingOfShuffleLeavesItAsItTurnsOut() throws {
        let music = musicBehindAStation(shuffled: true)
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us")
        #expect(result.outcome.played)
        #expect(music.sent == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])
        #expect(result.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(music.shuffle)
    }

    @Test func aPlaylistIsBegunNoMoreThanTwiceAndOnceWhereMusicDoesNotSayHowItsShuffleStands() throws {
        // A Music that lets every setting go by plays the playlist as it will. The rest is asked
        // for in order once more, and the playlist is not begun a third time.
        let unmoved = musicBehindAStation(shuffled: true)
        unmoved.keepsItsShuffle = true
        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let twice = try MusicService(music: unmoved, pacing: unmoved).play(evening, album: nil, country: "us", shuffle: false)
        #expect(twice.outcome.played)
        #expect(unmoved.sent.filter { $0.hasPrefix("play playlist") }.count == 2)
        #expect(unmoved.sent.last == "shuffle off")

        let silent = musicBehindAStation(shuffled: true)
        silent.saysItsShuffle = false
        let once = try MusicService(music: silent, pacing: silent).play(evening, album: nil, country: "us", shuffle: false)
        #expect(once.outcome.played)
        #expect(silent.sent == ["look for playlist 00000000000000AB", "shuffle off", "stop", "play playlist 00000000000000AB"])
    }

    /// Music may be playing a moment before it says how its shuffle stands, and "off" is what it said
    /// behind the station. The last of these is said shortly before the stand-in's track is heard.
    @Test(arguments: [0.05, 0.25, 0.45, 1.05])
    func anOffThatMusicTakesBackBeforeTheTrackIsHeardIsNotBelieved(late: Double) throws {
        let music = musicBehindAStation(shuffled: true)
        music.saysItsShuffleAfter = late
        let result = try MusicService(music: music, pacing: music)
            .play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: false)
        #expect(result.error == nil)
        #expect(result.outcome.leftOn?.title == "So What")
        #expect(result.outcome.begunAgainForShuffle)
        #expect(music.sent == [
            "look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB",
            "shuffle off", "stop", "play playlist 00000000000000AB"
        ])
    }

    @Test func aPlaylistAskedForShuffledIsNotBegunAgainForWhatMusicHasNotSaidYet() throws {
        let music = musicBehindAStation(shuffled: true)
        music.saysItsShuffleAfter = 0.35
        let result = try MusicService(music: music, pacing: music)
            .play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true)
        #expect(result.outcome.leftOn?.title == "Flamenco Sketches")
        #expect(!result.outcome.begunAgainForShuffle)
        #expect(music.sent == ["look for playlist 00000000000000AB", "shuffle on", "stop", "play playlist 00000000000000AB"])
    }

    @Test func aPlaylistsFirstTrackIsNotWaitedForUntilItIsHeard() throws {
        let first = ItemReference.playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 1)
        // Said within half a second, it has the playlist begun again in its order.
        let music = musicBehindAStation(shuffled: true)
        music.saysItsShuffleAfter = 0.35
        let result = try MusicService(music: music, pacing: music).play(first, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.leftOn?.title == "So What")
        #expect(result.outcome.playsOn == true)
        #expect(!result.outcome.otherTrackBegun)

        // Said later than that, the track Music picked is not left to be heard meanwhile. It is
        // stopped, and the chosen one is played by itself, with the setting made what was asked.
        let late = musicBehindAStation(shuffled: true)
        late.saysItsShuffleAfter = 0.9
        let alone = try MusicService(music: late, pacing: late).play(first, album: nil, country: "us", shuffle: false)
        #expect(alone.outcome.leftOn?.title == "So What")
        #expect(alone.outcome.otherTrackBegun)
        #expect(alone.outcome.playsOn == false)
        #expect(late.sent.dropFirst() == [
            "stop", "play playlist 00000000000000AB", "stop", "play playlist 00000000000000AB from 00000000000000A1 at 1", "shuffle off"
        ])
        #expect(!late.shuffle)
    }

    @Test func aPlaylistInItsOrderIsAnsweredNoLaterThanItIsHeard() throws {
        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let quick = musicBehindAStation(shuffled: false)
        quick.buffering = 0
        let result = try MusicService(music: quick, pacing: quick).play(evening, album: nil, country: "us", shuffle: false)
        #expect(result.outcome.played)
        #expect(result.outcome.secondsTotal < 0.5)

        // One that is long in coming to be heard has its time for that as well as for beginning.
        let slow = musicBehindAStation(shuffled: false)
        slow.buffering = 14
        let after = try MusicService(music: slow, pacing: slow).play(evening, album: nil, country: "us", shuffle: false)
        #expect(after.error == nil)
        #expect(after.outcome.played)
        #expect(!after.outcome.begunAgainForShuffle)
    }

    @Test func aPlaylistIsNotBegunAgainForAChoiceThatIsOverOrIntoAnAlert() throws {
        let evening = ItemReference.playlist(persistentID: "00000000000000AB")
        let begun = ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"]
        // The sequence asks whether it is over before each question to Music about what is playing, and
        // once more when Music has said how its shuffle stands: the second time at one and the same moment.
        func onceMusicHasSaid(_ music: FakeMusic, _ then: @escaping () -> Bool) -> () -> Bool {
            var askedAt = -1.0
            return {
                guard music.sent.contains("play playlist 00000000000000AB") else { return false }
                defer { askedAt = music.now() }
                return music.now() == askedAt ? then() : false
            }
        }
        let music = musicBehindAStation(shuffled: true)
        let over = try MusicService(music: music, pacing: music)
            .play(evening, album: nil, country: "us", shuffle: false, isCancelled: onceMusicHasSaid(music) { true })
        #expect(over.outcome.failure == .replaced)
        #expect(music.sent == begun)

        let alerted = musicBehindAStation(shuffled: true)
        let shown = try MusicService(music: alerted, pacing: alerted)
            .play(evening, album: nil, country: "us", shuffle: false, isCancelled: onceMusicHasSaid(alerted) {
                alerted.showsAnAlert = true
                return false
            })
        #expect(shown.outcome.failure == .musicShowsAnAlert)
        #expect(alerted.sent == begun)
    }

    /// Music can take seconds over the question whether it has what was chosen, and somebody can choose
    /// something else meanwhile, or pause, or have Music put up an alert.
    @Test(arguments: [
        ItemReference.library(persistentID: "D1713CFD2CF13A31"), .playlist(persistentID: "00000000000000AB"),
        .playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2)
    ], ["over", "alert"])
    func whatHappensWhileMusicIsAskedForAChoiceOfTheLibraryEndsItWithNothingSent(reference: ItemReference, what: String) throws {
        let music = musicWithThreeInThePlaylist()
        let on = FakeMusic.Album(title: "Night Shift", tracks: ["Naima", "Spain"])
        music.startPlaying(on)
        music.repeats = .one
        var isOver = false
        music.whileItCounts = { if what == "over" { isOver = true } else { music.showsAnAlert = true } }
        var stages: [PlayStage] = []
        var service = MusicService(music: music, pacing: music)
        service.straight = music
        let result = try service.play(
            reference, album: nil, country: "us", shuffle: true, isCancelled: { isOver }, report: { stages.append($0) }
        )
        let failure = what == "over" ? PlayFailure.replaced : .musicShowsAnAlert
        #expect(result.outcome.failure == failure)
        #expect(stages == [.failed(failure)])
        // Questions alone: Music's repeat and shuffle stay as they were, and what plays goes on.
        #expect(music.sent.allSatisfy { $0.hasPrefix("look for ") || $0.hasPrefix("playlist tracks ") }, "\(music.sent)")
        #expect(try music.nowPlaying().track?.title == "Naima")
        #expect(music.state == .playing)
    }

    @Test func aPlaylistThatDoesNotStartIsWaitedForOnce() throws {
        let music = musicBehindAStation(shuffled: true)
        // Music has the playlist and passes over all of it, so nothing begins.
        music.tracksNotTicked = ["00000000000000A1", "D1713CFD2CF13A31", "00000000000000A5"]
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: false)
        #expect(result.outcome.failure == .musicDidNotStart)
        #expect(music.sent == ["look for playlist 00000000000000AB", "stop", "play playlist 00000000000000AB"])
        #expect(result.outcome.secondsTotal < 11)
    }

    @Test func aCatalogTrackChosenWhileMusicIsShuffledIsReachedAndShuffleIsOnAgainAfter() throws {
        let music = music()
        music.shuffle = true
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.catalog(albumID: 193085545, trackID: 3), album: Self.album, country: "us")
        #expect(result.error == nil)
        #expect(result.outcome.leftOn?.title == "Take Five")
        #expect(music.sent.first == "shuffle off")
        #expect(music.sent.last == "shuffle on")
        #expect(music.shuffle)
    }

    @Test func aCatalogAlbumChosenShuffledBeginsWhereMusicPicksAndOneInOrderAtItsTop() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        let shuffled = try service.play(.catalog(albumID: 193085545, trackID: nil), album: Self.album, country: "us", shuffle: true)
        #expect(shuffled.error == nil)
        #expect(shuffled.outcome.leftOn?.title == "Not To Be Streamed")
        #expect(music.shuffle)
        let inOrder = try service.play(.catalog(albumID: 193085545, trackID: nil), album: Self.album, country: "us", shuffle: false)
        #expect(inOrder.error == nil)
        #expect(inOrder.outcome.leftOn?.title == "Blue Rondo À la Turk")
        #expect(!music.shuffle)
    }

    @Test func theStateSaysHowMusicsShuffleStands() throws {
        let music = music()
        #expect(StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date()).music.shuffle == false)
        music.shuffle = true
        let state = StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date())
        #expect(state.music.shuffle == true)
        #expect((state.json["music"] as? [String: Any])?["shuffle"] as? Bool == true)
        // A Music that was not read has no shuffle to tell, and one read by an older reading has none either.
        let unread = StateBuilder.make(music: .failure(.timedOut), rateCue: nil, now: Date())
        #expect((unread.json["music"] as? [String: Any])?["shuffle"] == nil)
        let without = StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100)), rateCue: nil, now: Date())
        #expect((without.json["music"] as? [String: Any])?["shuffle"] == nil)
        // A change of shuffle alone is a change of the state, and so is sent.
        #expect(!state.looksTheSame(as: StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100, shuffle: false)), rateCue: nil, now: Date())))
    }

    // MARK: Repeat

    @Test func repeatIsOneCommandAndAFailureOfMusicIsNamed() throws {
        let music = music()
        let service = MusicService(music: music, pacing: music)
        try service.setRepeat(.one)
        #expect(music.repeats == .one)
        try service.setRepeat(.all)
        try service.setRepeat(.off)
        #expect(music.repeats == .off)
        #expect(music.sent == ["repeat one", "repeat all", "repeat off"])
        music.fails = .notRunning
        #expect(error { try service.setRepeat(.off) }?.code == .musicNotRunning)
    }

    @Test func aPlaylistChosenShuffledEndsARepeatOfOneTrackBeforeMusicIsStopped() throws {
        // As the Hi-Fi Mac stood on Dec 22, 2026: Music's repeat at One, and a playlist shuffled
        // from the phone, of which each track then began again at its end.
        let music = music()
        music.repeats = .one
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true)
        #expect(result.error == nil)
        #expect(result.outcome.played)
        // After the question that says there is something to play, and before the stop.
        #expect(music.sent == ["look for playlist 00000000000000AB", "repeat off", "shuffle on", "stop", "play playlist 00000000000000AB"])
        #expect(music.repeats == .off)
    }

    @Test func everyKindOfChoiceEndsARepeatOfOneTrack() throws {
        let choices: [(ItemReference, CatalogAlbum?)] = [
            (.playlist(persistentID: "00000000000000AB"), nil),
            (.playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31", index: 2), nil),
            (.library(persistentID: "D1713CFD2CF13A31"), nil),
            (.catalog(albumID: 193085545, trackID: nil), Self.album),
            (.catalog(albumID: 193085545, trackID: 3), Self.album)
        ]
        for (reference, album) in choices {
            let music = music()
            music.repeats = .one
            let service = MusicService(music: music, pacing: music)
            let result = try service.play(reference, album: album, country: "us")
            #expect(result.error == nil, "\(reference)")
            #expect(music.sent.filter { $0.hasPrefix("repeat") } == ["repeat off"], "\(reference)")
            #expect(music.repeats == .off, "\(reference)")
            // Before Music is told to stop or to open anything.
            let ended = try #require(music.sent.firstIndex(of: "repeat off"))
            let begun = music.sent.firstIndex { $0 == "stop" || $0.hasPrefix("open ") } ?? music.sent.count
            #expect(ended < begun, "\(reference): \(music.sent)")
        }
    }

    @Test func aRepeatOfEverythingAndNoRepeatAreLeftAsTheListenerHasThem() throws {
        for mode in [SongRepeat.all, .off] {
            let music = music()
            music.repeats = mode
            let service = MusicService(music: music, pacing: music)
            let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true)
            #expect(result.outcome.played)
            #expect(!music.sent.contains { $0.hasPrefix("repeat") }, "\(mode)")
            #expect(music.repeats == mode)
        }
    }

    @Test func aHelperSetToLeaveMusicsRepeatAloneSendsNothingForIt() throws {
        let music = music()
        music.repeats = .one
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000AB"), album: nil, country: "us", shuffle: true, endsRepeatOfOne: false)
        #expect(result.outcome.played)
        #expect(!music.sent.contains { $0.hasPrefix("repeat") })
        #expect(music.repeats == .one)
    }

    @Test func aPlaylistWithNoTracksLeavesARepeatOfOneAsItWas() throws {
        let music = music()
        music.repeats = .one
        music.playlists.append(LibraryEntry(persistentID: "00000000000000EE", title: "Nothing yet", trackCount: 0))
        music.playlistContents["00000000000000EE"] = []
        let service = MusicService(music: music, pacing: music)
        let result = try service.play(.playlist(persistentID: "00000000000000EE"), album: nil, country: "us", shuffle: true)
        #expect(result.outcome.failure == .emptyPlaylist)
        // Nothing to play, so nothing of Music's is changed for it.
        #expect(music.sent == ["look for playlist 00000000000000EE"])
        #expect(music.repeats == .one)
    }

    @Test func theStateSaysHowMusicsRepeatStands() throws {
        let music = music()
        let off = StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date())
        #expect(off.music.repeats == .off)
        #expect((off.json["music"] as? [String: Any])?["repeat"] as? String == "off")
        music.repeats = .one
        let one = StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date())
        #expect((one.json["music"] as? [String: Any])?["repeat"] as? String == "one")
        music.repeats = .all
        #expect((StateBuilder.make(music: .success(try music.nowPlaying()), rateCue: nil, now: Date()).json["music"] as? [String: Any])?["repeat"] as? String == "all")
        // A Music that was not read has no repeat to tell, and one read by an older reading has none either.
        let unread = StateBuilder.make(music: .failure(.timedOut), rateCue: nil, now: Date())
        #expect((unread.json["music"] as? [String: Any])?["repeat"] == nil)
        let without = StateBuilder.make(music: .success(NowPlaying(state: .stopped, volume: 100, shuffle: false)), rateCue: nil, now: Date())
        #expect((without.json["music"] as? [String: Any])?["repeat"] == nil)
        // A change of repeat alone is a change of the state, and so is sent.
        #expect(!one.looksTheSame(as: off))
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
        for failure in [PlayFailure.musicDidNotStart, .wrongAlbum, .skipNotActedOn, .wrongTrack, .noSound, .replaced, .musicWentOnAsItWas] {
            var outcome = PlayOutcome()
            outcome.failure = failure
            outcome.leftOn = TrackInfo(title: "So What", artist: "", album: "Kind of Blue", databaseID: 1)
            let error = MusicService.error(for: outcome)
            #expect(error != nil)
            #expect(!(error?.message.isEmpty ?? true))
        }
        #expect(MusicService.error(for: PlayOutcome()) == nil)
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

    @Test func aSearchThatCanBeDoneWithoutLeavesRoomForTheOthers() {
        var limiter = SearchLimiter()
        for second in 0..<12 { #expect(limiter.admit(at: Double(second), leaving: 8) == nil) }
        // Twelve have gone out. One more of that kind waits for the first to be a minute old, and
        // the eight that were left go out.
        #expect(limiter.admit(at: 12, leaving: 8) == 48)
        for second in 12..<20 { #expect(limiter.admit(at: Double(second)) == nil) }
        #expect(limiter.admit(at: 20) == 40)
        // With all twenty gone it waits until eleven are left, which is when the ninth is that old.
        #expect(limiter.admit(at: 20, leaving: 8) == 48)
        #expect(limiter.admit(at: 67.9, leaving: 8) == 1)
        #expect(limiter.admit(at: 68, leaving: 8) == nil)
    }

    @Test func howLongUntilSeveralSearchesMayGoIsSaidAndCountsNone() {
        var limiter = SearchLimiter()
        #expect(limiter.wait(for: 2, at: 0, leaving: 8) == nil)
        for second in 0..<11 { #expect(limiter.admit(at: Double(second), leaving: 8) == nil) }
        // One more may go out now, and two only once the first is a minute old.
        #expect(limiter.wait(for: 1, at: 11, leaving: 8) == nil)
        #expect(limiter.wait(for: 2, at: 11, leaving: 8) == 49)
        #expect(limiter.admit(at: 11, leaving: 8) == nil)
        // With twelve gone, two may once the second is that old.
        #expect(limiter.wait(for: 2, at: 12, leaving: 8) == 49)
        #expect(limiter.wait(for: 2, at: 61, leaving: 8) == nil)
        #expect(limiter.admit(at: 61, leaving: 8) == nil)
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
