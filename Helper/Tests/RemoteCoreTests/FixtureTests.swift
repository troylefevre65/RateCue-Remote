// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The example messages in `Protocol/fixtures`, which the handset app's tests read too. The requests
/// there must be read by this helper, and the replies and events there must be exactly what this
/// helper writes, so that the two sides cannot drift apart unnoticed.
///
/// To write the replies and events afresh after a deliberate change of the protocol:
/// `RATECUE_REMOTE_WRITE_FIXTURES=1 swift test --filter FixtureTests`.
@Suite struct FixtureTests {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Protocol/fixtures")

    static func read(_ name: String) throws -> Any {
        try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent(name)))
    }

    static func fields(_ text: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] ?? [:]
    }

    // The values the examples are made from.
    static let at = Date(timeIntervalSince1970: 1_797_871_325.12)
    /// The address of a cover as the search service gives it. It is made up, in the form its addresses have.
    static let cover = "https://is1-ssl.mzstatic.com/image/thumb/Music/aa/bb/cc/cover.jpg/100x100bb.jpg"
    static let takeFive = CatalogTrack(
        trackID: 193085790, albumID: 193085545, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 3,
        duration: 328.832, artworkURL: cover
    )
    static let playing = NowPlaying(
        state: .playing, position: 12.5,
        track: TrackInfo(
            title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 328.832, databaseID: 13976,
            persistentID: "D1713CFD2CF13A31", favorite: false
        ),
        volume: 100, shuffle: false, repeats: .off
    )

    /// A small library: two albums, one of them under an artist Music has sort words for, and a
    /// track that Music has no artist and no album for.
    static let library = LibraryIndex(tracks: [
        LibraryTrack(
            persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", genre: "Jazz",
            composer: "Miles Davis & Bill Evans", trackNumber: 3, discNumber: 1, year: 1959, duration: 337
        ),
        LibraryTrack(
            persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", genre: "Jazz",
            composer: "Miles Davis", trackNumber: 1, discNumber: 1, year: 1959, duration: 562
        ),
        LibraryTrack(
            persistentID: "00000000000000C3", title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", genre: "Jazz",
            composer: "Paul Desmond", trackNumber: 3, discNumber: 1, year: 1959, duration: 324, sortArtist: "Dave Brubeck Quartet"
        ),
        LibraryTrack(persistentID: "00000000000000E1", title: "Untitled Recording", duration: 61)
    ])
    static let evening = PlaylistContents(persistentID: "00000000000000AB", title: "Evening", tracks: [
        LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562),
        LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", duration: 337)
    ])

    /// A song of a made-up artist, on an album that comes in both editions.
    static func plainSpoken(_ number: Int, _ edition: Edition) -> CatalogTrack {
        CatalogTrack(
            trackID: 100_100 + number, albumID: 1_000 + number, title: "Say It Plain", artist: "The Tin Lanterns", album: "Plain Spoken",
            trackNumber: 4, duration: 214.5, artworkURL: cover, edition: edition
        )
    }

    /// Apple Music's Home as the plan's example has it. The names are made up, and so are the
    /// numbers: the second album's is one that Apple Music would give for an album of the catalog,
    /// and the third's is of the kind it gives for an album of the listener's own library.
    static let picked = [
        HomeRecommendation(title: "Picked for You", picks: [
            HomePick(kind: .album, id: "268443092", title: "Kind of Blue", artist: "Miles Davis", trackCount: 5),
            HomePick(kind: .playlist, id: "pl.0123456789abcdef", title: "Late Night Standards", artist: "The Stand-in's Editors"),
            HomePick(kind: .station, id: "ra.978194965", title: "Brubeck and Others")
        ]),
        HomeRecommendation(title: "More Like Kind of Blue", reason: "Because you played Kind of Blue", picks: [
            HomePick(kind: .album, id: "724349101", title: "Blue Train", artist: "John Coltrane", trackCount: 5),
            HomePick(kind: .album, id: "l.AbCdEfG", title: "Somethin' Else", artist: "Cannonball Adderley", trackCount: 5)
        ])
    ]

    /// Two stations kept at the Mac, one with the name Apple Music would give a listener's own. Both
    /// are made up.
    static let stations = [
        KeptStation(id: "ra.u-0123456789abcdef0123456789abcdef", title: "Somebody's Station")!,
        KeptStation(id: "ra.978194965", title: "Brubeck and Others")!
    ]

    static func rateCue() throws -> RateCueStatus {
        try RateCueStatus.parse(Data("""
            {"schemaVersion": 2, "snapshotAt": "2026-12-21T16:47:13Z", "processIdentifier": 70548, "playbackState": "playing",
             "displayRateHz": 96000, "displayBitDepth": 24, "displayLossy": false, "certaintyLevel": "decoderConfirmed",
             "certainty": "Confirmed by Music's decoder", "deviceRateHz": 96000, "deviceBitDepth": 24, "switchesDevice": true,
             "deviceMatch": "matches", "deviceMatchText": "Device matches the track format",
             "musicVolume": 100, "soundCheckLevel": 58, "masterLoudness": -11.25, "masterLoudestPassage": -8.5, "masterTruePeak": 0.25,
             "upcoming": {"stage": "prebuffered", "rateHz": 44100, "bitDepth": 16}}
            """.utf8))
    }

    static func replies() throws -> [String: [String: Any]] {
        let state = StateBuilder.make(music: .success(playing), rateCue: try rateCue(), now: at)
        return [
            "hello": fields(Messages.reply(id: 1, ["helper": "0.1.0", "protocols": [Wire.version], "state": state.json])),
            "state": fields(Messages.reply(id: 2, ["state": state.json])),
            "accepted": fields(Messages.reply(id: 3)),
            "paired": fields(Messages.reply(id: 1, [
                "token": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", "helper": "Hi-Fi Mac", "handset": "5a1b2c3d"
            ])),
            "refusedPairing": fields(Messages.failure(id: 1, RemoteError(.unauthorized, "No pairing is open for this."))),
            "searchSongs": fields(Messages.reply(id: 4, ["results": [ResultItem(track: takeFive).json], "originals": true])),
            // An original with explicit words, its clean edition, and a song that is neither.
            "searchSongsOfBothEditions": fields(Messages.reply(id: 50, [
                "results": [plainSpoken(1, .explicit), plainSpoken(2, .clean), takeFive].map { ResultItem(track: $0).json }, "originals": true
            ])),
            // The clean edition alone: the originals were not looked for, and may be in so many seconds.
            "searchSongsBeforeTheOriginals": fields(Messages.reply(id: 52, ["results": [ResultItem(track: plainSpoken(2, .clean)).json], "retryAfter": 12])),
            "searchAlbums": fields(Messages.reply(id: 5, ["results": [
                ResultItem(album: CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7, artworkURL: cover)).json
            ], "originals": true])),
            "searchLibrary": fields(Messages.reply(id: 6, ["results": [
                ResultItem(libraryTrack: LibraryEntry(persistentID: "D1713CFD2CF13A31", title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", duration: 337)).json
            ]])),
            "searchArtists": fields(Messages.reply(id: 35, ["results": [
                ResultItem(artist: CatalogArtistSummary(artistID: 20425617, name: "The Dave Brubeck Quartet", genre: "Jazz")).json
            ]])),
            "artist": fields(Messages.reply(id: 36, ["artist": [
                "title": "The Dave Brubeck Quartet", "item": ItemReference.catalogArtist(artistID: 20425617).json,
                "albums": [ResultItem(album: CatalogAlbumSummary(albumID: 193085545, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7, artworkURL: cover)).json]
            ] as [String: Any]])),
            "searchLibraryAlbums": fields(Messages.reply(id: 37, ["results": library.search(.albums, matching: "blue", limit: 25).map(\.json)])),
            "searchLibraryArtists": fields(Messages.reply(id: 38, ["results": library.search(.artists, matching: "miles", limit: 25).map(\.json)])),
            "album": fields(Messages.reply(id: 7, ["album": [
                "title": "Time Out", "artist": "The Dave Brubeck Quartet",
                "item": ItemReference.catalog(albumID: 193085545, trackID: nil).json, "artwork": CoverName.name(albumID: 193085545),
                "tracks": [ResultItem(track: takeFive).json]
            ] as [String: Any]])),
            "albumOfTheCleanEdition": fields(Messages.reply(id: 51, ["album": [
                "title": "Plain Spoken", "artist": "The Tin Lanterns", "edition": Edition.clean.rawValue,
                "item": ItemReference.catalog(albumID: 1002, trackID: nil).json, "artwork": CoverName.name(albumID: 1002),
                "tracks": [ResultItem(track: plainSpoken(2, .clean)).json]
            ] as [String: Any]])),
            "playlists": fields(Messages.reply(id: 8, ["playlists": [
                ResultItem(playlist: LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 12)).json
            ]])),
            "libraryArtists": fields(Messages.reply(id: 22, ["library": library.page(.artists).json])),
            "libraryAlbumsOfAnArtist": fields(Messages.reply(id: 23, [
                "library": library.page(.albums, within: LibraryScope(artist: "Miles Davis")).json
            ])),
            "librarySongsOfAnAlbum": fields(Messages.reply(id: 24, [
                "library": library.page(.songs, within: LibraryScope(artist: "Miles Davis", album: "Kind of Blue")).json
            ])),
            "libraryGenres": fields(Messages.reply(id: 25, ["library": library.page(.genres).json])),
            "playlist": fields(Messages.reply(id: 26, ["playlist": evening.json(offset: 0, limit: 100)])),
            // A playlist with a track that is not ticked and a track Music has no file for.
            "playlistWithTracksPassedOver": fields(Messages.reply(id: 27, ["playlist": PlaylistContents(
                persistentID: "00000000000000AB", title: "Evening", tracks: [
                    LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562),
                    LibraryEntry(persistentID: "00000000000000A2", title: "Freddie Freeloader", artist: "Miles Davis", album: "Kind of Blue", duration: 586, passedOver: .unticked),
                    LibraryEntry(persistentID: "00000000000000A4", title: "All Blues", artist: "Miles Davis", album: "Kind of Blue", duration: 60, passedOver: .noFile)
                ]
            ).json(offset: 0, limit: 100)])),
            "refusedTrackHasNoFile": fields(Messages.failure(id: 28, RemoteError(MusicError.trackHasNoFile))),
            "artwork": fields(Messages.reply(id: 9, ["mime": "image/jpeg", "data": Data([0xFF, 0xD8, 0xFF, 0xD9]).base64EncodedString()])),
            "refusedSearchLimited": fields(Messages.failure(id: 10, RemoteError(.searchLimited, "Too many searches in a short time.", retryAfter: 12))),
            "refusedUnsupportedProtocol": fields(Messages.failure(id: 1, RemoteError(.unsupportedProtocol, "The helper speaks protocol 0."))),
            "refusedUnauthorized": fields(Messages.failure(id: 1, RemoteError(.unauthorized, "The helper does not know this remote."))),
            "refusedVolumeLocked": fields(Messages.failure(id: 11, RemoteError(.volumeLocked, "Music's volume is set to 100% only, unless the volume slider is turned on in the helper's settings."))),
            // Home as the helper gives it unless it is set otherwise: the lines it plays.
            "home": fields(Messages.reply(id: 34, ["home": HomeBuilder.listing(from: picked, onlyWhatPlays: true).json])),
            // The same with stations kept at the Mac, which come first and say that they are kept.
            "homeWithKeptStations": fields(Messages.reply(id: 34, ["home": HomeListing(
                sections: [HomeBuilder.own(stations)!] + HomeBuilder.listing(from: picked, onlyWhatPlays: true).sections
            ).json])),
            // And while Apple gives nothing: what is kept at the Mac alone, with why in `note`.
            "homeWithKeptStationsAlone": fields(Messages.reply(id: 34, ["home": HomeListing(
                sections: [HomeBuilder.own(stations)!], note: HomeFailure.developerNotKnown.note
            ).json])),
            // And from a helper set to name what it does not play as well. Those lines have no `item`.
            "homeWithWhatIsNotPlayed": fields(Messages.reply(id: 34, ["home": HomeBuilder.listing(from: picked, onlyWhatPlays: false).json])),
            "refusedHomeNotAllowed": fields(Messages.failure(id: 34, RemoteError(HomeFailure.turnedOff))),
            // The list of playlists from a helper that adds to them: the one the listener fills by
            // hand takes a track, and the one Music fills by a rule does not say so.
            "playlistsThatTakeATrack": fields(Messages.reply(id: 41, ["playlists": [
                ResultItem(playlist: LibraryEntry(persistentID: "00000000000000AB", title: "Evening", trackCount: 12, takesTracks: true)).json,
                ResultItem(playlist: LibraryEntry(persistentID: "00000000000000AC", title: "Recently Played", trackCount: 25)).json
            ]])),
            // The answer to an Add to playlist for a track of Apple Music that was not in the
            // library: Music has put it there as well. For a track of the library it is `ok` alone.
            "addedToAPlaylistAndTheLibrary": fields(Messages.reply(id: 42, ["addedToLibrary": true])),
            "refusedNotAdded": fields(Messages.failure(id: 42, RemoteError(.notAdded, "The track is in that playlist already. Nothing was added."))),
            "refusedAddedToNoTrack": fields(Messages.failure(id: 42, RemoteError(.wrongTrack, "Music has gone on to another track. Nothing was added."))),
            // The check for updates. With a newer helper released, and an app released as well.
            "updates": fields(Messages.reply(id: 43, ["updates": UpdatesAnswer(
                lookedAt: at, installed: InstalledHelper(version: "0.3.4", build: 220, commit: "bbbbbbb"),
                newestHelper: ReleasedBuild(version: "0.3.4", build: 220, commit: "bbbbbbb", published: at.addingTimeInterval(-86_400)), newestApp: nil
            ).json])),
            "updatesWithANewerHelperAndAnApp": fields(Messages.reply(id: 43, ["updates": UpdatesAnswer(
                lookedAt: at, installed: InstalledHelper(version: "0.3.3", build: 210, commit: "34e1f07"),
                newestHelper: ReleasedBuild(version: "0.3.4", build: 220, commit: "bbbbbbb", published: at.addingTimeInterval(-86_400)),
                newestApp: ReleasedBuild(version: "0.2.0", build: 12, commit: "1234abc", published: at.addingTimeInterval(-3_600))
            ).json])),
            // What Music plays next: a track somebody put next, one of the album that was chosen, and
            // one Music picked itself. The second has no cover the helper knows.
            "upNext": fields(Messages.reply(id: 45, ["upNext": UpNext(lines: [
                UpNext.Line(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5, artwork: CoverName.name(albumID: 193085545), putNext: true),
                UpNext.Line(title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562),
                UpNext.Line(title: "Moanin'", artist: "Art Blakey", autoplay: true)
            ], more: true).json])),
            "upNextWithNothing": fields(Messages.reply(id: 45, ["upNext": UpNext(lines: []).json])),
            "refusedUpNextUnavailable": fields(Messages.failure(id: 45, RemoteError(UpNextFailure.noAnswer("Music answered 404 when asked for its queue")))),
            "refusedMusicNotPaired": fields(Messages.failure(id: 45, RemoteError(UpNextFailure.notPaired))),
            // The helper made one of Music's remotes: while it waits for somebody to type the
            // passcode at the Mac, and once somebody has.
            "musicPairing": fields(Messages.reply(id: 47, ["musicPairing": [
                "open": true, "added": false, "passcode": "4821", "name": "RateCue Remote", "seconds": 300,
                "how": MusicPairingWords.how(name: "RateCue Remote", passcode: "4821")
            ] as [String: Any]])),
            "musicPairingAdded": fields(Messages.reply(id: 46, ["musicPairing": ["open": false, "added": true]])),
            "refusedMusicNotOpened": fields(Messages.failure(id: 49, .musicNotOpened)),
            // The words of the track that plays, all of them made up: with a time for each line, with none, of
            // a track that nobody is known to have words for, and of one in which nothing is sung.
            "lyrics": fields(Messages.reply(id: 53, ["lyrics": Lyrics(from: LRCLIBRecords.name, credit: LRCLIBRecords.credit, lines: [
                Lyrics.Line(at: 12.4, text: "This line is made up"), Lyrics.Line(at: 17, text: ""), Lyrics.Line(at: 26.5, text: "And so is this one")
            ]).tidied.json])),
            "lyricsWithoutTimes": fields(Messages.reply(id: 53, ["lyrics": Lyrics(from: LRCLIBRecords.name, credit: LRCLIBRecords.credit, lines: [
                Lyrics.Line(text: "This line is made up"), Lyrics.Line(text: ""), Lyrics.Line(text: "And so is this one")
            ]).tidied.json])),
            "lyricsNoneKnown": fields(Messages.reply(id: 53, ["lyrics": Lyrics(from: LRCLIBRecords.name, lines: []).tidied.json])),
            "lyricsNothingSung": fields(Messages.reply(id: 53, [
                "lyrics": Lyrics(from: LRCLIBRecords.name, credit: LRCLIBRecords.credit, lines: [], isInstrumental: true).tidied.json
            ])),
            "refusedLyricsNotAllowed": fields(Messages.failure(id: 54, .lyricsNotAllowed)),
            "refusedLyricsUnavailable": fields(Messages.failure(id: 53, .lyricsUnavailable(retryAfter: 60))),
            "refusedLyricsOfAnotherTrack": fields(Messages.failure(id: 53, .lyricsOfAnotherTrack)),
            "refusedUpdatesOff": fields(Messages.failure(id: 43, RemoteError(UpdatesFailure.turnedOff))),
            "refusedUpdatesUnavailable": fields(Messages.failure(id: 43, RemoteError(UpdatesFailure.limited(retryAfter: 1_200)))),
            "refusedHomeUnavailable": fields(Messages.failure(id: 34, RemoteError(HomeFailure.noAnswer("no answer in 20 seconds"))))
        ]
    }

    static func events() throws -> [String: [String: Any]] {
        let state = StateBuilder.make(music: .success(playing), rateCue: try rateCue(), now: at)
        let paused = NowPlaying(state: .paused, position: 12.5, track: playing.track, volume: 70, shuffle: true, repeats: .one)
        let left = TrackInfo(title: "So What", artist: "Miles Davis", album: "Kind of Blue", databaseID: 1)
        // The track before has run out, and Music stands at the beginning of this one.
        let standing = NowPlaying(state: .paused, position: 0, track: playing.track, volume: 100, shuffle: false, repeats: .off)
        var standstill = Standstill()
        standstill.take(NowPlaying(state: .playing, position: 199, track: TrackInfo(title: "", artist: "", album: "", duration: 200, databaseID: 1)), at: 0)
        for second in 1...3 { standstill.take(standing, at: Double(second)) }
        return [
            "state": fields(Messages.event("state", state.json)),
            "stateWithoutRateCue": fields(Messages.event("state", StateBuilder.make(music: .success(paused), rateCue: nil, now: at).json)),
            // Music came to a track and does not play it. The words are for the screen as they stand.
            "stateMusicDoesNotPlayTheTrack": fields(Messages.event("state", StateBuilder.make(
                music: .success(standing), rateCue: nil, now: at, standstill: standstill.told(at: 3)
            ).json)),
            "stateMusicNotRunning": fields(Messages.event("state", StateBuilder.make(music: .failure(.notRunning), rateCue: nil, now: at).json)),
            // The same from a helper that opens Music when a remote asks.
            "stateMusicCanBeOpened": fields(Messages.event("state", StateBuilder.make(music: .failure(.notRunning), rateCue: nil, now: at, opensMusic: true).json)),
            // Music's process is there, and Music has yet to answer: also what comes first once it was opened.
            "stateMusicNotAnswering": fields(Messages.event("state", StateBuilder.make(music: .failure(.timedOut), rateCue: nil, now: at, opensMusic: true).json)),
            "stateMusicNotAllowed": fields(Messages.event("state", StateBuilder.make(music: .failure(.notAllowed), rateCue: nil, now: at).json)),
            "playOpening": fields(Messages.playEvent(request: 7, stage: .opening)),
            "playStarting": fields(Messages.playEvent(request: 7, stage: .starting)),
            "playSkipping": fields(Messages.playEvent(request: 7, stage: .skipping(track: 2, of: 3))),
            "playPlaying": fields(Messages.playEvent(request: 7, stage: .playing)),
            "playFailed": fields(Messages.playEvent(
                request: 7, stage: .failed(.wrongAlbum),
                reason: RemoteError(.wrongTrack, "Music started another album than the one chosen. Music is on \"So What\" from \"Kind of Blue\"."),
                leftOn: left
            )),
            "playFailedVolumeZero": fields(Messages.playEvent(
                request: 7, stage: .failed(.musicDidNotStart),
                reason: RemoteError(.musicVolumeZero, "Music's own volume is at 0, and Music does not start playing there. Set it to 100%.")
            )),
            // The station chosen is on already. Music goes on with it.
            "playFailedStationIsOn": fields(Messages.playEvent(
                request: 7, stage: .failed(.musicDidNotStart),
                reason: MusicService.error(for: { var outcome = PlayOutcome(); outcome.failure = .musicWentOnAsItWas; return outcome }()), leftOn: left
            )),
            "bye": fields(Messages.event("bye", ["reason": "stopping"])),
            "byeRemoved": fields(Messages.event("bye", ["reason": "removed"]))
        ]
    }

    static func check(_ made: [String: [String: Any]], against name: String) throws {
        let url = folder.appendingPathComponent(name)
        if ProcessInfo.processInfo.environment["RATECUE_REMOTE_WRITE_FIXTURES"] == "1" {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var data = try JSONSerialization.data(withJSONObject: made, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            data.append(0x0A)
            try data.write(to: url, options: .atomic)
            return
        }
        let kept = try #require(read(name) as? [String: [String: Any]])
        #expect(Set(kept.keys) == Set(made.keys))
        for (key, message) in made {
            #expect(NSDictionary(dictionary: message).isEqual(to: kept[key] ?? [:]), "\(name): \(key) is not what the helper writes")
        }
    }

    @Test func theRepliesAreWhatTheHelperWrites() throws {
        try Self.check(Self.replies(), against: "replies.json")
    }

    @Test func theEventsAreWhatTheHelperWrites() throws {
        try Self.check(Self.events(), against: "events.json")
    }

    @Test func everyExampleRequestIsRead() throws {
        let requests = try #require(Self.read("requests.json") as? [String: [String: Any]])
        #expect(requests.count >= 55)
        for (name, message) in requests {
            let text = Messages.text(message)
            if case let .failure(unreadable) = Messages.decode(text) {
                Issue.record("\(name) was refused: \(unreadable.error.message)")
            }
        }
    }

    @Test func everyExampleOfABadRequestIsRefused() throws {
        let requests = try #require(Self.read("refused-requests.json") as? [String: [String: Any]])
        #expect(requests.count >= 50)
        for (name, message) in requests {
            if case .success = Messages.decode(Messages.text(message)) {
                Issue.record("\(name) was read as a request.")
            }
        }
    }
}
