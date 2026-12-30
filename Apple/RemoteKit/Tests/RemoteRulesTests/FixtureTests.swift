// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

@Suite struct FixtureTests {
    @Test func theRequestsAreWhatIsWritten() throws {
        let album: JSONObject = ["source": "catalog", "albumId": 193085545]
        let track: JSONObject = ["source": "catalog", "albumId": 193085545, "trackId": 193085790]
        let song: JSONObject = ["source": "library", "libraryId": "D1713CFD2CF13A31"]
        let evening: JSONObject = ["source": "playlist", "playlistId": "00000000000000AB"]
        func inEvening(_ index: Int) -> JSONObject {
            ["source": "playlistTrack", "playlistId": "00000000000000AB", "libraryId": "D1713CFD2CF13A31", "index": .whole(index)]
        }
        let written: [String: (Request, Int)] = [
            "hello": (.hello(token: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", app: "0.1.0 (1)"), 1),
            "state": (.state, 2),
            "transportPlay": (.transport(.play), 3),
            "transportPause": (.transport(.pause), 4),
            "transportPlayPause": (.transport(.playpause), 5),
            "transportNext": (.transport(.next), 6),
            "transportBack": (.transport(.back), 7),
            "transportPrevious": (.transport(.previous), 8),
            "transportSeek": (.seek(61.5), 9),
            "searchCatalogSongs": (.search("take five", .catalog, .songs, limit: 25), 10),
            "searchCatalogAlbums": (.search("time out", .catalog, .albums, limit: 25), 11),
            "searchLibrary": (.search("blue", .library, .songs), 12),
            "album": (.album(reference(album)), 13),
            "playlists": (.playlists, 14),
            "playCatalogAlbum": (.play(reference(album)), 15),
            "playCatalogTrack": (.play(reference(track)), 16),
            "playLibraryTrack": (.play(reference(song)), 17),
            "playPlaylist": (.play(reference(evening)), 18),
            "artwork": (.artwork(ref: "track-13976", size: 600), 19),
            "musicVolume": (.musicVolume(100), 20),
            "libraryArtists": (.library(.artists), 22),
            "libraryAlbumsOfAnArtist": (.library(.albums, within: reference(["source": "librarySet", "artist": "Miles Davis"])), 23),
            "librarySongsOfAnAlbum": (
                .library(.songs, within: reference(["source": "librarySet", "artist": "Miles Davis", "album": "Kind of Blue"])), 24
            ),
            "libraryGenresFresh": (.library(.genres, fresh: true), 25),
            "playlist": (.playlist(reference(evening)), 26),
            "playPlaylistTrack": (.play(reference(inEvening(2))), 27),
            "shuffleOn": (.shuffle(true), 28),
            "shuffleOff": (.shuffle(false), 29),
            "playShuffled": (.playShuffled(reference(evening)), 30),
            "playNext": (.playNext(reference(track)), 31),
            "playNextLibraryTrack": (.playNext(reference(song)), 32),
            "playNextPlaylistTrack": (.playNext(reference(inEvening(3))), 33),
            "home": (.home, 34),
            "repeatOff": (.repeats(.off), 35),
            "searchCatalogArtists": (.search("brubeck", .catalog, .artists, limit: 25), 35),
            "artist": (.artist(reference(["source": "catalogArtist", "artistId": 20425617])), 36),
            "searchLibraryAlbums": (.search("blue", .library, .albums, limit: 25), 37),
            "searchLibraryArtists": (.search("miles", .library, .artists, limit: 25), 38),
            "artworkOfALine": (.artwork(ref: "cover-193085545", size: Wire.lineArtwork), 39),
            "favoriteOn": (.favorite(ref: "track-4102", on: true), 40),
            "favoriteOff": (.favorite(ref: "track-4102", on: false), 41),
            "addToPlaylist": (.addToPlaylist(ref: "track-4102", playlist: reference(evening)), 42),
            "updates": (.updates(), 43),
            "updatesFresh": (.updates(fresh: true), 44),
            "playStation": (.play(reference(["source": "station", "stationId": "ra.978194965"])), 45),
            "upNext": (.upNext, 45),
            "musicPairing": (.musicPairing(), 46),
            "musicPairingOpen": (.musicPairing(open: true), 47),
            "musicPairingClose": (.musicPairing(open: false), 48),
            "openMusic": (.openMusic, 49),
            "lyrics": (.lyrics(ref: "track-4102", ask: [LyricsWatch.lrclib]), 53),
            "lyricsWithNobodyToAsk": (.lyrics(ref: "track-4102"), 54),
            "pairBySecret": (.pair(.secret("0123456789abcdef0123456789abcdef"), name: "Living room remote"), 1),
            "pairByCode": (.pair(.code("123456"), name: "Living room remote"), 1)
        ]
        let kept = try Fixtures.read("requests.json")
        // This one is for the helper: a field of a later version, which it must ignore.
        #expect(Set(written.keys).union(["withAFieldOfALaterVersion"]) == Set(kept.keys))
        for (name, (request, id)) in written {
            let text = request.text(id: id)
            #expect(JSON(parsing: text)?.asObject == kept[name], "requests.json: \(name) is not what is written: \(text)")
            #expect(text.utf8.count <= Wire.longestRequest)
        }
    }

    /// The helper's answers to `lyrics`, and what the page makes of each. The lines in them are made up.
    @Test func theWordsOfATrackAreRead() throws {
        let replies = try Fixtures.read("replies.json")
        let timed = try #require(try Fixtures.reply("lyrics", in: replies).lyrics)
        #expect(timed == Lyrics(
            lines: [.init(at: 12.4, text: "This line is made up"), .init(at: 17, text: ""), .init(at: 26.5, text: "And so is this one")],
            credit: "Lyrics from LRCLIB", from: LyricsWatch.lrclib
        ))
        let sheet = try #require(LyricsSheet(timed))
        #expect(sheet.isTimed && sheet.credit == "Lyrics from LRCLIB")
        // The singing begins after 12 seconds, and the nine without any have a row of their own.
        #expect(sheet.rows.map(\.text) == ["", "This line is made up", "", "And so is this one"])

        let plain = try #require(try Fixtures.reply("lyricsWithoutTimes", in: replies).lyrics)
        #expect(plain.lines == [.init(text: "This line is made up"), .init(text: ""), .init(text: "And so is this one")])
        #expect(LyricsSheet(plain)?.isTimed == false)

        let none = try #require(try Fixtures.reply("lyricsNoneKnown", in: replies).lyrics)
        #expect(none == Lyrics(lines: [], from: LyricsWatch.lrclib) && LyricsSheet(none) == nil)
        let nothingSung = try #require(try Fixtures.reply("lyricsNothingSung", in: replies).lyrics)
        #expect(nothingSung == Lyrics(lines: [], credit: "Lyrics from LRCLIB", from: LyricsWatch.lrclib, isInstrumental: true))

        let notAllowed = try #require(try Fixtures.reply("refusedLyricsNotAllowed", in: replies).error)
        #expect(notAllowed.code == Errors.lyricsNotAllowed && notAllowed.retryAfter == nil && !notAllowed.isUnknownRequest)
        let unavailable = try #require(try Fixtures.reply("refusedLyricsUnavailable", in: replies).error)
        #expect(unavailable == RemoteError(code: Errors.lyricsUnavailable, message: "The lyrics could not be looked up just now.", retryAfter: 60))
        #expect(try Fixtures.reply("refusedLyricsOfAnotherTrack", in: replies).error?.code == Errors.wrongTrack)
    }

    @Test func pairingAndHelloAreRead() throws {
        let replies = try Fixtures.read("replies.json")
        let paired = try Fixtures.reply("paired", in: replies)
        #expect(paired.error == nil)
        #expect(paired.token == "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef")
        #expect(paired.helper == "Hi-Fi Mac")
        #expect(paired.handset == "5a1b2c3d")
        #expect(try Fixtures.reply("refusedPairing", in: replies).error == RemoteError(code: Errors.unauthorized, message: "No pairing is open for this."))

        let hello = try Fixtures.reply("hello", in: replies)
        #expect(hello.helper == "0.1.0")
        // The example is of a helper whose build does not say which commit it is from.
        #expect(hello.commit == nil)
        try checkThePlayingState(try #require(hello.state))
        try checkThePlayingState(try #require(try Fixtures.reply("state", in: replies).state))
        #expect(try Fixtures.reply("artwork", in: replies).artworkData == "/9j/2Q==")

        let limited = try #require(try Fixtures.reply("refusedSearchLimited", in: replies).error)
        #expect(limited == RemoteError(code: Errors.searchLimited, message: "Too many searches in a short time.", retryAfter: 12))
        #expect(try Fixtures.reply("refusedUnauthorized", in: replies).error?.code == Errors.unauthorized)
        #expect(try Fixtures.reply("refusedUnsupportedProtocol", in: replies).error?.protocols == [0])
        #expect(try Fixtures.reply("refusedVolumeLocked", in: replies).error?.code == Errors.volumeLocked)
        let notOpened = try #require(try Fixtures.reply("refusedMusicNotOpened", in: replies).error)
        #expect(notOpened == RemoteError(code: Errors.musicNotOpened, message: "macOS did not open Music. It has to be opened at the Mac."))
    }

    private func checkThePlayingState(_ state: RemoteState) throws {
        #expect(state.atMillis == Stamp.millis("2026-12-21T16:42:05.120Z"))
        #expect(state.music == RemoteState.Music(running: true, player: .playing, volume: 100, soundCheckLevel: 58, shuffle: false, repeats: .off))
        let track = try #require(state.track)
        #expect([track.title, track.artist, track.album] == ["Take Five", "The Dave Brubeck Quartet", "Time Out"])
        #expect(track.duration == 328.832)
        #expect(track.position == 12.5)
        #expect(track.positionAtMillis != nil)
        #expect(track.fromCatalog)
        #expect(track.artwork != nil)
        #expect(track.favorite == false)
        #expect(state.format.available)
        #expect(state.format.text != nil)
        #expect(state.master == .init(loudness: -11.25, truePeak: 0.25, loudestPassage: -8.5))
    }

    private let timeOut = reference(["source": "catalog", "albumId": 193085545])
    private var takeFive: Entry {
        Entry(
            kind: .song, title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", trackNumber: 3, discNumber: 1, duration: 328.832,
            artwork: "cover-193085545", item: reference(["source": "catalog", "albumId": 193085545, "trackId": 193085790])
        )
    }
    private var timeOutListed: Entry {
        Entry(kind: .album, title: "Time Out", artist: "The Dave Brubeck Quartet", trackCount: 7, artwork: "cover-193085545", item: timeOut)
    }

    @Test func whatASearchFindsAndWhatIsOpenedIsRead() throws {
        let replies = try Fixtures.read("replies.json")
        #expect(try Fixtures.reply("searchSongs", in: replies).results == [takeFive])
        #expect(try Fixtures.reply("searchAlbums", in: replies).results == [timeOutListed])
        let blueInGreen = Entry(
            kind: .song, title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", duration: 337,
            item: reference(["source": "library", "libraryId": "D1713CFD2CF13A31"])
        )
        #expect(try Fixtures.reply("searchLibrary", in: replies).results == [blueInGreen])
        let album = try #require(try Fixtures.reply("album", in: replies).album)
        #expect(album.title == "Time Out")
        #expect(album.item == timeOut)
        #expect(album.tracks == [takeFive])
        // The album says its cover once more for itself, so that its screen asks for one picture.
        #expect(album.artwork == "cover-193085545")
        #expect(!album.discs)

        let brubeck = reference(["source": "catalogArtist", "artistId": 20425617])
        let found = Entry(kind: .artist, title: "The Dave Brubeck Quartet", genre: "Jazz", item: brubeck)
        #expect(try Fixtures.reply("searchArtists", in: replies).results == [found])
        #expect(found.opens)
        #expect(!found.canPlayNext)
        let artist = try #require(try Fixtures.reply("artist", in: replies).artist)
        #expect(artist.item == brubeck)
        // Each album is as a search for albums gives it, and so it opens as one does.
        #expect(artist.albums == [timeOutListed])

        // A reply to something else has none of these.
        let accepted = try Fixtures.reply("accepted", in: replies)
        #expect(accepted.id == 3)
        #expect(accepted.error == nil)
        #expect(accepted.results == nil && accepted.playlists == nil && accepted.album == nil && accepted.artist == nil)
        #expect(accepted.library == nil && accepted.playlist == nil && accepted.home == nil && accepted.upNext == nil)
        #expect(accepted.passcode == nil && accepted.releases == nil && !accepted.addedToLibrary)
        // A result of a search names its artist in a word, and that is not an artist's listing.
        #expect(try Fixtures.reply("searchSongs", in: replies).artist == nil)
    }

    @Test func whichOfTwoEditionsALineIsAndWhetherTheOriginalsWereLookedForIsRead() throws {
        let replies = try Fixtures.read("replies.json")
        let both = try Fixtures.reply("searchSongsOfBothEditions", in: replies)
        #expect(both.originals && both.retryAfter == nil)
        #expect(both.results?.map(\.edition) == [.explicit, .clean, nil])
        #expect(both.results?.map(Says.under) == [
            "The Tin Lanterns - Plain Spoken", "Clean version - The Tin Lanterns - Plain Spoken", "The Dave Brubeck Quartet - Time Out"
        ].map { $0.replacingOccurrences(of: " - ", with: " \u{2014} ") })

        // The helper had no time to look for them, and says when the same search has them.
        let before = try Fixtures.reply("searchSongsBeforeTheOriginals", in: replies)
        #expect(!before.originals && before.retryAfter == 12)
        #expect(before.error == nil)
        #expect(before.results?.map(\.edition) == [.clean])

        let clean = try #require(try Fixtures.reply("albumOfTheCleanEdition", in: replies).album)
        #expect(clean.edition == .clean)
        #expect(clean.tracks.map(\.edition) == [.clean])
        #expect(try Fixtures.reply("album", in: replies).album?.edition == nil)
    }

    @Test func theLibrarysListsAreRead() throws {
        let replies = try Fixtures.read("replies.json")
        for (name, list) in [("libraryArtists", LibraryList.artists), ("libraryAlbumsOfAnArtist", .albums), ("libraryGenres", .genres), ("librarySongsOfAnAlbum", .songs)] {
            let library = try #require(try Fixtures.reply(name, in: replies).library, "\(name)")
            #expect(library.list == list, "\(name)")
            #expect(!library.page.lines.isEmpty, "\(name)")
            #expect(library.page.count == library.page.lines.count, "\(name)")
            #expect(library.page.total >= library.page.count, "\(name)")
            #expect(library.page.revision != nil, "\(name)")
        }
        // What the library has is found as its lists give it: with the references that open it.
        let album = try #require(try Fixtures.reply("libraryAlbumsOfAnArtist", in: replies).library).page.lines
        #expect(try Fixtures.reply("searchLibraryAlbums", in: replies).results == album)
        let artists = try #require(try Fixtures.reply("libraryArtists", in: replies).library).page
        #expect(try Fixtures.reply("searchLibraryArtists", in: replies).results == [artists.lines[1]])
        #expect(!artists.letters.isEmpty)
        #expect(artists.letters.map(\.offset) == artists.letters.map(\.offset).sorted())

        // The tracks Music goes past are marked, each with its reason.
        let passed = try #require(try Fixtures.reply("playlistWithTracksPassedOver", in: replies).playlist).page
        #expect(passed.lines.map(\.passedOver) == [nil, .unticked, .noFile])
        #expect(passed.lines.map(\.playable) == [true, true, false])
        #expect(try Fixtures.reply("refusedTrackHasNoFile", in: replies).error?.code == Errors.playFailed)
        let evening = try #require(try Fixtures.reply("playlist", in: replies).playlist)
        #expect(evening.item == reference(["source": "playlist", "playlistId": "00000000000000AB"]))
        #expect(!evening.page.lines.isEmpty)

        // The playlist the listener fills by hand takes a track, and the one Music fills by a rule does not say so.
        let playlists = try #require(try Fixtures.reply("playlistsThatTakeATrack", in: replies).playlists)
        #expect(playlists.map(\.title) == ["Evening", "Recently Played"])
        #expect(playlists.map(\.takesTracks) == [true, false])
        #expect(playlists.map(\.trackCount) == [12, 25])
        #expect(try Fixtures.reply("playlists", in: replies).playlists?.map(\.takesTracks) == [false])
        #expect(try Fixtures.reply("addedToAPlaylistAndTheLibrary", in: replies).addedToLibrary)
        #expect(try Fixtures.reply("refusedNotAdded", in: replies).error?.code == Errors.notAdded)
        #expect(try Fixtures.reply("refusedAddedToNoTrack", in: replies).error?.code == Errors.wrongTrack)
    }

    @Test func homeIsReadWithWhatIsKeptAndWhatIsNotPlayed() throws {
        let replies = try Fixtures.read("replies.json")
        let kindOfBlue = HomeLine(kind: .album, title: "Kind of Blue", by: "Miles Davis", trackCount: 5, item: reference(["source": "catalog", "albumId": 268443092]))
        let blueTrain = HomeLine(kind: .album, title: "Blue Train", by: "John Coltrane", trackCount: 5, item: reference(["source": "catalog", "albumId": 724349101]))
        // A station is played at a tap, and has no tracks to list.
        let brubeck = HomeLine(kind: .station, title: "Brubeck and Others", item: reference(["source": "station", "stationId": "ra.978194965"]))
        #expect(brubeck.offered && !brubeck.opens && brubeck.album == nil)

        let home = try #require(try Fixtures.reply("home", in: replies).home)
        #expect(home.sections == [
            HomeSection(title: "Picked for You", lines: [kindOfBlue, brubeck]),
            HomeSection(title: "More Like Kind of Blue", reason: "Because you played Kind of Blue", lines: [blueTrain])
        ])
        #expect(home.note == nil)
        #expect(home.sections[0].lines[0].album == Entry(kind: .album, title: "Kind of Blue", artist: "Miles Davis", trackCount: 5, item: reference(["source": "catalog", "albumId": 268443092])))

        // A line with no reference is shown and not offered.
        let named = try #require(try Fixtures.reply("homeWithWhatIsNotPlayed", in: replies).home)
        #expect(named.lines == 5)
        #expect(named.offered == 3)
        #expect(!named.sections[1].lines[1].offered && named.sections[1].lines[1].album == nil)

        // The stations kept at the Mac come first, in a section of the helper's own.
        let kept = try #require(try Fixtures.reply("homeWithKeptStations", in: replies).home)
        #expect(kept.sections.map(\.title) == ["Your stations", "Picked for You", "More Like Kind of Blue"])
        #expect(kept.sections[0].lines.allSatisfy { $0.kind == .station && $0.offered && !$0.opens })
        // Alone, with why Apple's part is missing in a note.
        let alone = try #require(try Fixtures.reply("homeWithKeptStationsAlone", in: replies).home)
        #expect(alone.sections.map(\.title) == ["Your stations"])
        #expect(alone.note != nil)
        #expect(try Fixtures.reply("refusedHomeNotAllowed", in: replies).error?.code == Errors.homeNotAllowed)
        #expect(try Fixtures.reply("refusedHomeUnavailable", in: replies).error?.code == Errors.homeUnavailable)
    }

    @Test func upNextThePasscodeAndTheReleasesAreRead() throws {
        let replies = try Fixtures.read("replies.json")
        let listing = try #require(try Fixtures.reply("upNext", in: replies).upNext)
        #expect(listing == UpNextListing(lines: [
            UpNextLine(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5, artwork: "cover-193085545", part: .putNext),
            UpNextLine(title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562),
            UpNextLine(title: "Moanin'", artist: "Art Blakey", part: .autoplay)
        ], more: true))
        #expect(listing.place(of: "take  FIVE", by: "The Dave Brubeck Quartet") == 1)
        #expect(try Fixtures.reply("upNextWithNothing", in: replies).upNext == UpNextListing(lines: []))
        #expect(try Fixtures.reply("refusedUpNextUnavailable", in: replies).error?.code == Errors.upNextUnavailable)
        #expect(try Fixtures.reply("refusedMusicNotPaired", in: replies).error?.code == Errors.musicNotPaired)
        #expect(try Fixtures.reply("musicPairing", in: replies).passcode == Passcode(open: true, digits: "4821", name: "RateCue Remote", seconds: 300))
        #expect(try Fixtures.reply("musicPairingAdded", in: replies).passcode == Passcode(open: false, added: true))

        let newest = Releases.Release(version: "0.3.4", build: 220, commit: "bbbbbbb", published: "2026-12-20T16:42:05.120Z")
        #expect(try Fixtures.reply("updates", in: replies).releases == Releases(
            lookedAt: "2026-12-21T16:42:05.120Z", helper: .init(version: "0.3.4", build: 220, commit: "bbbbbbb"), newestHelper: newest
        ))
        #expect(try Fixtures.reply("updatesWithANewerHelperAndAnApp", in: replies).releases == Releases(
            lookedAt: "2026-12-21T16:42:05.120Z", helper: .init(version: "0.3.3", build: 210, commit: "34e1f07"), newestHelper: newest, helperNewer: true
        ))
        #expect(Releases.day(newest.published, in: .gmt) == "Dec 20, 2026")
        #expect(try Fixtures.reply("refusedUpdatesOff", in: replies).error?.code == Errors.updatesOff)
        #expect(try Fixtures.reply("refusedUpdatesUnavailable", in: replies).error?.retryAfter == 1_200)
    }

    @Test func everyExampleEventIsRead() throws {
        let events = try Fixtures.read("events.json").mapValues { Incoming(reading: JSON.object($0).written) }
        #expect(events["bye"] == .bye("stopping"))
        #expect(events["byeRemoved"] == .bye("removed"))
        for (name, stage) in [
            ("playOpening", PlayStage.opening), ("playStarting", .starting), ("playSkipping", .skipping), ("playPlaying", .playing),
            ("playFailed", .failed), ("playFailedVolumeZero", .failed), ("playFailedStationIsOn", .failed)
        ] {
            guard case let .play(event)? = events[name] else { Issue.record("\(name) is no play event"); continue }
            #expect(event.stage == stage, "\(name)")
            #expect(event.ends == (stage == .playing || stage == .failed), "\(name)")
            #expect((event.message != nil) == (stage == .failed), "\(name)")
        }
        guard case let .play(on)? = events["playFailedStationIsOn"] else { Issue.record("no such event"); return }
        #expect(on.reason == Errors.musicWentOn)
        for name in ["state", "stateMusicCanBeOpened", "stateMusicNotAllowed", "stateMusicNotAnswering", "stateMusicNotRunning", "stateWithoutRateCue"] {
            guard case let .state(state)? = events[name] else { Issue.record("\(name) is no state"); continue }
            #expect(state.music.running == !["stateMusicCanBeOpened", "stateMusicNotRunning"].contains(name), "\(name)")
            #expect(state.music.canOpen == (name == "stateMusicCanBeOpened"), "\(name)")
            #expect(state.music.allowed == (name != "stateMusicNotAllowed"), "\(name)")
            #expect(state.format.available == (name == "state"), "\(name)")
            #expect(state.says(Notices.musicNotAnswering) == (name == "stateMusicNotAnswering"), "\(name)")
        }
        guard case let .state(paused)? = events["stateWithoutRateCue"] else { return }
        #expect(paused.music == RemoteState.Music(running: true, player: .paused, volume: 70, shuffle: true, repeats: .one))
        #expect(paused.says(Notices.rateCueNotRunning) && paused.says(Notices.musicVolumeBelowFull))
        #expect(paused.standstill == nil)
        guard case let .state(stands)? = events["stateMusicDoesNotPlayTheTrack"] else { Issue.record("no such state"); return }
        #expect(stands.standstill == .init(text: "Music came to this track and does not play it. Play goes on to the next one."))
        #expect(stands.music.player == .paused && stands.track?.position == 0 && stands.track?.title == "Take Five")
        #expect(stands.notices == [Notices.rateCueNotRunning], "No word goes with it, which an older app would not know.")
        #expect(events.values.allSatisfy { if case .unread = $0 { false } else { true } })
        // What is of a later version, or no message at all, is passed over.
        for text in [#"{"type":"later"}"#, #"{"type":"state"}"#, #"{"type":"play","request":1}"#, "[]", "no message", "{}"] {
            guard case .unread = Incoming(reading: text) else { Issue.record("\(text) was read"); continue }
        }
    }
}
