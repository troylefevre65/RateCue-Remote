// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The two fixtures are answers of Apple's public search service as they came on Dec 21, 2026.
@Suite struct CatalogTests {
    static func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    /// Two more answers of the service, as they came on Dec 24, 2026.
    @Test func aSearchForArtistsGivesEachWithItsNumberAndGenre() throws {
        let artists = try CatalogParser.artists(fromSearch: Self.fixture("search-artists-dave-brubeck-quartet"))
        #expect(artists.first == CatalogArtistSummary(artistID: 20425617, name: "The Dave Brubeck Quartet", genre: "Jazz"))
        #expect(artists.count == 3)
        // An answer with songs in it has no artist to give.
        #expect(try CatalogParser.artists(fromSearch: Self.fixture("search-songs-take-five")).isEmpty)
    }

    @Test func anArtistLookupGivesTheArtistAndItsAlbums() throws {
        let artist = try CatalogParser.albums(fromArtistLookup: Self.fixture("lookup-artist-albums-20425617"))
        #expect(artist.artistID == 20425617)
        #expect(artist.name == "The Dave Brubeck Quartet")
        #expect(artist.albums.count == 4)
        let first = try #require(artist.albums.first)
        #expect(first.albumID == 193085545)
        #expect(first.title == "Time Out")
        #expect(first.artist == "The Dave Brubeck Quartet")
        #expect(first.trackCount == 7)
        // The answer names each album's cover on Apple's image host, which is what a list's picture is fetched by.
        #expect(first.artworkURL?.hasPrefix("https://") == true)
        #expect(first.artworkURL?.contains(".mzstatic.com/") == true)
        #expect(artist.albums.allSatisfy { $0.artworkURL != nil })
        #expect(throws: CatalogParser.Failure.noArtist) {
            try CatalogParser.albums(fromArtistLookup: Data(#"{"resultCount": 0, "results": []}"#.utf8))
        }
    }

    @Test func anAlbumLookupGivesItsTracksInPlayingOrder() throws {
        let album = try CatalogParser.album(fromLookup: Self.fixture("lookup-album-193085545"))
        #expect(album.albumID == 193085545)
        #expect(album.title == "Time Out")
        #expect(album.artist == "The Dave Brubeck Quartet")
        #expect(album.tracks.map(\.title) == [
            "Blue Rondo À la Turk", "Strange Meadow Lark", "Take Five", "Three to Get Ready",
            "Kathy's Waltz", "Everybody's Jumpin'", "Pick Up Sticks"
        ])
        #expect(album.tracks.allSatisfy { $0.streamable })
        // Two tracks come before Take Five, so two skips reach it.
        #expect(album.position(ofTrack: 193085790) == 2)
        #expect(album.position(ofTrack: 1) == nil)
        #expect(album.tracks[2].duration == 328.832)
    }

    @Test func aSearchGivesSongsWithTheirAlbums() throws {
        let tracks = try CatalogParser.tracks(fromSearch: Self.fixture("search-songs-take-five"))
        #expect(tracks.count == 5)
        #expect(tracks.allSatisfy { $0.trackID > 0 && $0.albumID > 0 && !$0.album.isEmpty })
        #expect(tracks.map(\.title).contains("Take Five"))
    }

    @Test func tracksAreOrderedByDiscThenNumber() {
        let album = CatalogAlbum(albumID: 1, title: "Two Discs", artist: "", tracks: [
            CatalogTrack(trackID: 22, albumID: 1, title: "D2 T2", artist: "", album: "Two Discs", discNumber: 2, trackNumber: 2),
            CatalogTrack(trackID: 11, albumID: 1, title: "D1 T1", artist: "", album: "Two Discs", discNumber: 1, trackNumber: 1),
            CatalogTrack(trackID: 21, albumID: 1, title: "D2 T1", artist: "", album: "Two Discs", discNumber: 2, trackNumber: 1),
            CatalogTrack(trackID: 12, albumID: 1, title: "D1 T2", artist: "", album: "Two Discs", discNumber: 1, trackNumber: 2)
        ])
        #expect(album.tracks.map(\.trackID) == [11, 12, 21, 22])
        #expect(album.position(ofTrack: 21) == 2)
    }

    @Test func whatIsNotAnAnswerIsRefused() {
        #expect(throws: CatalogParser.Failure.notAnAnswer) { try CatalogParser.tracks(fromSearch: Data("<html>".utf8)) }
        #expect(throws: CatalogParser.Failure.noAlbum) {
            try CatalogParser.album(fromLookup: Data(#"{"resultCount": 0, "results": []}"#.utf8))
        }
    }

    @Test func aResultThatIsNotASongIsLeftOut() throws {
        let answer = #"{"results": [{"wrapperType": "track", "kind": "music-video", "trackId": 1, "collectionId": 2, "trackName": "A", "collectionName": "B", "trackNumber": 1}, {"wrapperType": "track", "kind": "song", "trackId": 3, "collectionId": 2, "trackName": "C", "collectionName": "B", "trackNumber": 2}]}"#
        let tracks = try CatalogParser.tracks(fromSearch: Data(answer.utf8))
        #expect(tracks.map(\.trackID) == [3])
        // The service did not say the track can be streamed, so it is not taken to be.
        #expect(tracks[0].streamable == false)
    }

    private static func song(_ number: Int, _ title: String, by artist: Int, _ more: [String: Any] = [:]) -> [String: Any] {
        [
            "wrapperType": "track", "kind": "song", "trackId": number, "collectionId": number / 10, "trackName": title,
            "collectionName": "Plain Spoken", "artistName": "The Tin Lanterns", "artistId": artist, "trackNumber": 1, "isStreamable": true
        ].merging(more) { $1 }
    }

    private static func album(_ number: Int, _ title: String, by artist: Int, _ mark: String) -> [String: Any] {
        ["wrapperType": "collection", "collectionId": number, "collectionName": title, "artistName": "The Tin Lanterns", "artistId": artist, "collectionExplicitness": mark]
    }

    private static func artist(_ number: Int) -> [String: Any] {
        ["wrapperType": "artist", "artistType": "Artist", "artistName": "The Tin Lanterns", "artistId": number]
    }

    private static func answer(_ results: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["resultCount": results.count, "results": results])
    }

    @Test func applesMarkSaysWhichEditionASongOrAnAlbumIs() throws {
        let tracks = try CatalogParser.tracks(fromSearch: Self.answer([
            Self.song(111, "Say It Plain", by: 71, ["trackExplicitness": "explicit", "collectionArtistName": "Various Artists"]),
            Self.song(121, "Say It Plain", by: 71, ["trackExplicitness": "cleaned"]),
            // One with no such words on an album that has them, and one with a mark Apple has not made yet.
            Self.song(131, "Lamp Light", by: 71, ["trackExplicitness": "notExplicit", "collectionExplicitness": "explicit"]),
            Self.song(141, "Murmur", by: 71, ["trackExplicitness": "whispered"]), Self.song(151, "Wicks", by: 71)
        ]))
        #expect(tracks.map(\.edition) == [.explicit, .clean, nil, nil, nil])
        #expect(tracks.map(\.albumArtist) == ["Various Artists", nil, nil, nil, nil])
        #expect(tracks.allSatisfy { $0.artistID == 71 })

        let marked = [Self.album(11, "Plain Spoken", by: 71, "explicit"), Self.album(12, "Plain Spoken", by: 71, "cleaned"), Self.album(13, "Wicks", by: 71, "notExplicit")]
        let albums = try CatalogParser.albums(fromSearch: Self.answer(marked))
        #expect(albums.map(\.edition) == [.explicit, .clean, nil])
        #expect(albums.map(\.artistID) == [71, 71, 71])
        #expect(try CatalogParser.album(fromLookup: Self.answer([marked[1], Self.song(121, "Say It Plain", by: 71)])).edition == .clean)
    }

    @Test func aLookupOfSeveralArtistsGivesTheListOfEach() throws {
        // A song by two may stand in the list of one of them with the number of the other.
        let songs = try CatalogParser.songs(fromArtistsLookup: Self.answer([
            Self.song(101, "Before Anybody", by: 71),
            Self.artist(71), Self.song(111, "Say It Plain", by: 71), Self.song(121, "With a Friend", by: 72),
            Self.artist(73),
            Self.artist(72), Self.song(131, "Elsewhere", by: 72)
        ]))
        #expect(songs.mapValues { $0.map(\.trackID) } == [71: [111, 121], 72: [131], 73: []])
        let albums = try CatalogParser.albums(fromArtistsLookup: Self.answer([
            Self.artist(71), Self.album(11, "Plain Spoken", by: 71, "explicit"), Self.album(12, "Plain Spoken", by: 71, "cleaned"),
            Self.artist(72), Self.album(21, "Elsewhere", by: 72, "notExplicit")
        ]))
        #expect(albums.mapValues { $0.map(\.albumID) } == [71: [11, 12], 72: [21]])
        #expect(try CatalogParser.songs(fromArtistsLookup: Self.answer([])).isEmpty)
        #expect(throws: CatalogParser.Failure.self) { try CatalogParser.songs(fromArtistsLookup: Data("<html>".utf8)) }
    }

    @Test func aLinkIsAlwaysAMusicLinkBuiltFromNumbers() {
        #expect(MusicLink.album(193085545)?.text == "music://music.apple.com/us/album/193085545")
        #expect(MusicLink.album(193085545, track: 193085790)?.text == "music://music.apple.com/us/album/193085545?i=193085790")
        #expect(MusicLink.album(193085545, country: "gb")?.text == "music://music.apple.com/gb/album/193085545")
        #expect(MusicLink.album(0) == nil)
        #expect(MusicLink.album(1, track: -5) == nil)
        #expect(MusicLink.album(1, country: "USA") == nil)
        #expect(MusicLink.album(1, country: "u\"") == nil)
    }
}

@Suite struct TitlesTests {
    /// A text of ASCII alone takes a shorter way, which is to come to the same.
    @Test func aPlainTextIsReadAsOneWithAnAccentIs() {
        for byte in UInt8(0)...0x7F {
            let one = String(UnicodeScalar(byte))
            // The accent has a text take the long way.
            for text in ["A\(one)B \(one)", "\(one)\(one) C", " \(one)"] { #expect(Titles.normalized(text + "E") == Titles.normalized(text + "\u{C9}"), "\(byte)") }
        }
        #expect(Titles.normalized(" \t Take\r\n\r\nFIVE  ") == "take five")
        #expect(Titles.normalized("") == "")
        #expect(Titles.normalized(" \n") == "")
    }

    @Test func theSameTextIsExact() {
        #expect(Titles.compare("Take Five", "Take Five") == .exact)
    }

    @Test func caseAccentsQuotesAndSpacingAreSetAside() {
        #expect(Titles.compare("Blue Rondo À la Turk", "Blue Rondo à la Turk") == .normalized)
        #expect(Titles.compare("Kathy\u{2019}s Waltz", "Kathy's Waltz") == .normalized)
        #expect(Titles.compare("So  What ", "so what") == .normalized)
        #expect(Titles.compare("Señorita", "Senorita") == .normalized)
    }

    @Test func nothingIsCutFromATitle() {
        #expect(Titles.compare("Take Five (Live)", "Take Five") == .different)
        #expect(Titles.compare("So What (Remastered)", "So What") == .different)
        #expect(Titles.compare("Take Five", "Take Four") == .different)
    }

    /// Music's lists end the name of a clean or an explicit track with a space and a picture.
    @Test func aPictureInATextIsNoPartOfIt() {
        #expect(Titles.compare("Take Five \u{FFFC}", "Take Five") == .normalized)
        #expect(Titles.compare("\u{FFFC}Take Five \u{FFFC}\u{FFFC}", "Take Five") == .normalized)
        #expect(Titles.compare("Take Five (Live) \u{FFFC}", "Take Five") == .different)
        #expect(Titles.compare("\u{FFFC}", "Take Five") == .different)
        #expect(Titles.followsTheWork("I. Allegro \u{FFFC}", in: "Sonata No. 1 in C Major: I. Allegro (Live)"))
    }

    /// Titles of Apple's search, and what Apple's pages list for them under the name of the work.
    @Test func whatFollowsTheNameOfAWorkIsKnownInItsTitle() {
        let first = "Symphony No. 1 in C Major, Op. 21: II. Andante cantabile con moto"
        #expect(Titles.followsTheWork("II. Andante cantabile con moto", in: first))
        #expect(Titles.followsTheWork("Var. 2. a 1 Clav.", in: "Goldberg Variations, BWV 988: Var. 2. a 1 Clav. (Live at Carnegie Hall)"))
        #expect(Titles.followsTheWork("III. Menuetto (Allegro molto e vivace)", in: "Symphony No. 1 in C Major, Op. 21: III. Menuetto (Allegro molto e vivace)"))
        #expect(Titles.followsTheWork("IV. Thunderstorm (Allegro)", in: "Symphony No. 6 in F Major, Op. 68, \"Pastoral\": IV. Thunderstorm (Allegro) [Live]"))
        // A movement and a work with a colon of their own, and a name that is written with other marks.
        #expect(Titles.followsTheWork("I. Overture: Largo", in: "Water Music, Suite No. 1: I. Overture: Largo"))
        #expect(Titles.followsTheWork("I. Prelude", in: "Bach: Suite No. 1 in G Major, BWV 1007: I. Prelude"))
        #expect(Titles.followsTheWork("Canone all\u{2019}Unisono", in: "Goldberg Variations, BWV 988: Canone all'Unisono"))
        // The name of the work, a part of what follows it, another movement, and nothing.
        #expect(!Titles.followsTheWork("Symphony No. 1 in C Major, Op. 21", in: first))
        #expect(!Titles.followsTheWork("II. Andante", in: first))
        #expect(!Titles.followsTheWork("Andante cantabile con moto", in: first))
        #expect(!Titles.followsTheWork("I. Adagio molto", in: first))
        #expect(!Titles.followsTheWork("", in: first))
        #expect(!Titles.followsTheWork(" ", in: "Symphony No. 1: "))
        // A title with no work in it is known by all of it alone.
        #expect(!Titles.followsTheWork("Take Five", in: "Take Five (Live)"))
        #expect(!Titles.followsTheWork("Take Five", in: "Take Five"))
    }

    @Test func aTimeIsReadAsAListOfMusicsWritesIt() {
        #expect(Titles.seconds(in: "4:21") == 261)
        #expect(Titles.seconds(in: "0:07") == 7)
        #expect(Titles.seconds(in: "12:00") == 720)
        #expect(Titles.seconds(in: "1:02:03") == 3723)
        for other in ["", "3", ":", "4:", ":21", "4:2", "4:211", "123:45", "1:2:03", "1:02:03:04", "4.21", "-4:21", "4:21 ", "II. Andante", "1:4x", "\u{0664}:\u{0662}\u{0661}"] {
            #expect(Titles.seconds(in: other) == nil, "\(other)")
        }
    }
}

@Suite struct TrackRowTests {
    static let movement = TrackRow(title: "Symphony No. 1 in C Major, Op. 21: II. Andante cantabile con moto (Live)", duration: 488.6)

    /// A row that came to be selected after Music was told to show the track.
    static func new(_ texts: String...) -> SelectedRow { SelectedRow(texts: texts) }
    /// One that was selected before, and still is.
    static func old(_ texts: String...) -> SelectedRow { SelectedRow(texts: texts, before: texts) }

    @Test func aTrackIsKnownByItsWholeTitleWhateverElseItsRowHas() {
        let track = TrackRow(title: "Take Five", duration: 324)
        #expect(track.isShown(by: Self.new("Take Five")))
        #expect(track.isShown(by: Self.new("3", "TAKE FIVE", "5:24")))
        // The length Music has for it may be another than the one Apple's search gives, and the
        // track may have been selected already.
        #expect(track.isShown(by: Self.old("Take Five", "7:00")))
        #expect(TrackRow(title: "Take Five").isShown(by: Self.old("Take Five", "5:24")))
        #expect(!track.isShown(by: Self.new("Three to Get Ready", "5:24")))
        #expect(!track.isShown(by: Self.new("Take Five (Live)", "5:24")))
        #expect(!track.isShown(by: Self.new()))
    }

    /// The rows as Apple's own list of an album's tracks gave them for made-up ones on Dec 26, 2026.
    @Test func aCleanOrAnExplicitTrackIsKnownWithThePictureAfterItsName() {
        let track = TrackRow(title: "Take Five", duration: 324)
        #expect(track.isShown(by: Self.new("popular", "popular", "Play", "Take Five \u{FFFC}", "5:24", "More")))
        #expect(track.isShown(by: Self.old("Take Five \u{FFFC}", "7:00")))
        #expect(!track.isShown(by: Self.new("Take Five (Live) \u{FFFC}", "5:24")))
        #expect(!track.isShown(by: Self.new("Three to Get Ready \u{FFFC}", "5:24")))
        #expect(!track.isShown(by: Self.new("\u{FFFC}", "5:24")))
        // A track of a work needs its second mark with the picture too.
        #expect(Self.movement.isShown(by: Self.new("II. Andante cantabile con moto \u{FFFC}", "8:08")))
        #expect(!Self.movement.isShown(by: Self.new("II. Andante cantabile con moto \u{FFFC}", "7:45")))
        // It stays the row it was found for, and is not taken for its twin.
        #expect(!TrackRow(title: "Take Five", duration: 442).isShown(by: Self.last(for: track, "Take Five \u{FFFC}", "5:24")))
        #expect(track.isShown(by: Self.last(for: track, "Take Five \u{FFFC}", "5:24", again: true)))
    }

    @Test func aTrackOfAWorkIsKnownByWhatFollowsTheWorksNameAndItsTime() {
        #expect(Self.movement.isShown(by: Self.new("II. Andante cantabile con moto", "8:08")))
        #expect(Self.movement.isShown(by: Self.new("2", "II. Andante cantabile con moto", "8:09", "More")))
        // The same track put next twice: its row was selected already.
        #expect(Self.movement.isShown(by: Self.old("II. Andante cantabile con moto", "8:08")))
        #expect(Self.movement.isShown(by: Self.old(Self.movement.title)))
    }

    /// The same words stand in many works, and the row selected before may be one of those.
    @Test func theSameWordsWithAnotherTimeAreNotTheTrack() {
        #expect(!Self.movement.isShown(by: Self.new("II. Andante cantabile con moto", "7:45")))
        #expect(!Self.movement.isShown(by: Self.new("II. Andante cantabile con moto", "8:07")))
        #expect(!Self.movement.isShown(by: Self.new("II. Andante cantabile con moto", "8:10")))
        #expect(!Self.movement.isShown(by: Self.new("III. Menuetto", "8:08")))
        #expect(!Self.movement.isShown(by: Self.new("Symphony No. 1 in C Major, Op. 21", "8:08")))
    }

    @Test func whereNoTimeCanBeComparedTheRowHasToBeAnotherThanBefore() {
        #expect(Self.movement.isShown(by: Self.new("II. Andante cantabile con moto")))
        #expect(!Self.movement.isShown(by: Self.old("II. Andante cantabile con moto")))
        #expect(!Self.movement.isShown(by: Self.new("III. Menuetto")))
        // Its button says something else by now, and it is the row that was selected before.
        #expect(!Self.movement.isShown(by: SelectedRow(texts: ["II. Andante cantabile con moto", "Pause"], before: ["II. Andante cantabile con moto", "Play"])))
        // The place in the list was selected before, and had another track.
        #expect(Self.movement.isShown(by: SelectedRow(texts: ["II. Andante cantabile con moto"], before: ["III. Menuetto"])))
        // The track's own length is not known.
        let unknown = TrackRow(title: Self.movement.title)
        #expect(unknown.isShown(by: Self.new("II. Andante cantabile con moto", "8:08")))
        #expect(!unknown.isShown(by: Self.old("II. Andante cantabile con moto", "8:08")))
    }

    /// The row the helper found last, `texts` being what it held then, and still holds unless `now` says otherwise.
    static func last(for track: TrackRow, _ texts: String..., now: [String]? = nil, again: Bool = false) -> SelectedRow {
        SelectedRow(texts: now ?? texts, before: now ?? texts, found: FoundRow(track: track, texts: texts, isAskedForAgain: again))
    }

    /// Music has been handed the link of the second, and has the first selected still.
    @Test func theRowFoundForOneTrackIsNotTakenForItsTwin() {
        let first = TrackRow(title: "Sonata No. 1: I. Allegro", duration: 301), second = TrackRow(title: "Sonata No. 2: I. Allegro", duration: 301.4)
        #expect(!second.isShown(by: Self.last(for: first, "I. Allegro", "5:01")))
        #expect(!second.isShown(by: Self.last(for: first, "I. Allegro", "5:01", "Play", now: ["I. Allegro", "5:01", "Pause"])))
        #expect(!second.isShown(by: Self.last(for: first, "I. Allegro")))
        // Music goes on to the second, whose row has the same words.
        #expect(second.isShown(by: Self.new("I. Allegro", "5:01")))
        #expect(second.isShown(by: Self.new("I. Allegro")))
        // An album can have two tracks of one title as well.
        let interlude = TrackRow(title: "Interlude", duration: 62), other = TrackRow(title: "Interlude", duration: 95)
        #expect(!other.isShown(by: Self.last(for: interlude, "Interlude", "1:02")))
        #expect(!other.isShown(by: Self.last(for: interlude, "Interlude", "1:10")))
        #expect(other.isShown(by: Self.new("Interlude", "1:35")))
    }

    /// The first time the helper may have found the row and then stopped, for a busy keyboard say.
    @Test func theRowFoundForATrackIsTakenForItAgainWithNoSecondMark() {
        #expect(Self.movement.isShown(by: Self.last(for: Self.movement, "II. Andante cantabile con moto", again: true)))
        #expect(Self.movement.isShown(by: Self.last(for: Self.movement, "II. Andante cantabile con moto", "Play", now: ["II. Andante cantabile con moto", "Pause"], again: true)))
        // The place in the list has another track by now.
        #expect(!Self.movement.isShown(by: Self.last(for: Self.movement, "II. Andante cantabile con moto", now: ["III. Menuetto"], again: true)))
        #expect(!Self.movement.isShown(by: Self.last(for: Self.movement, "II. Andante cantabile con moto", "8:08", now: ["II. Andante cantabile con moto", "7:45"], again: true)))
    }

    /// A list that is filled with another album has its places as the same rows.
    @Test func whatARowWasFoundForCountsOnlyWhileItShowsThat() {
        let takeFive = TrackRow(title: "Take Five", duration: 324)
        #expect(TrackRow(title: "So What", duration: 562).isShown(by: Self.last(for: takeFive, "Take Five", "5:24", now: ["So What", "9:22"])))
        #expect(TrackRow(title: "Take Five", duration: 442).isShown(by: Self.last(for: takeFive, "Take Five", "5:24", now: ["Take Five", "7:22"])))
        #expect(Self.movement.isShown(by: Self.last(for: takeFive, "Take Five", "5:24", now: ["II. Andante cantabile con moto", "8:08"])))
    }

    @Test func aTrackIsTheSameWhicheverWayItIsChosen() throws {
        let link = try #require(MusicLink.album(7, track: 72)), other = try #require(MusicLink.album(7, track: 73))
        let first = NextItem.catalog(link: link, row: TrackRow(title: "Interlude", duration: 62))
        #expect(first.isTheSameTrack(as: .catalog(link: link, row: TrackRow(title: "Interlude"))))
        #expect(!first.isTheSameTrack(as: .catalog(link: other, row: TrackRow(title: "Interlude", duration: 62))))
        let owned = NextItem.library(persistentID: "D1713CFD2CF13A31")
        #expect(owned.isTheSameTrack(as: .playlistTrack(playlistID: "00000000000000AB", trackID: "D1713CFD2CF13A31")))
        #expect(!owned.isTheSameTrack(as: .library(persistentID: "D1713CFD2CF13A32")))
        #expect(!owned.isTheSameTrack(as: .playlistTrack(playlistID: "D1713CFD2CF13A31", trackID: "00000000000000A1")))
        #expect(!owned.isTheSameTrack(as: first))
    }

    @Test func theAccountOfTheRowsSaysNoneOfTheirWords() {
        #expect(Self.movement.account(of: []) == "no list has one row selected")
        #expect(Self.movement.account(of: [Self.old("Search"), Self.old("II. Andante cantabile con moto", "More")])
            == "a row selected before with texts of 6 characters has another name and no time to go by; "
            + "a row selected before with texts of 30, 4 characters has what follows the work's name and no time to go by")
        #expect(Self.movement.account(of: [Self.new("II. Andante cantabile con moto", "7:45")])
            == "a row with texts of 30, 4 characters has what follows the work's name and another time")
        #expect(Self.movement.account(of: [Self.new("Allegretto", "8:08"), Self.new()])
            == "a row with texts of 10, 4 characters has another name and the track's time; a row with no text has another name and no time to go by")
        // A name that holds the whole title says how much more it has, which tells an unknown mark from another track.
        #expect(TrackRow(title: "Take Five", duration: 324).account(of: [Self.new("Take Five (Live) \u{FFFC}", "5:24"), Self.new("Take Four", "5:24")])
            == "a row with texts of 18, 4 characters has the title with 7 more and the track's time; a row with texts of 9, 4 characters has another name and the track's time")
        let interlude = TrackRow(title: "Interlude", duration: 62), other = TrackRow(title: "Interlude", duration: 95)
        #expect(other.account(of: [Self.last(for: interlude, "Interlude \u{FFFC}", "1:02")])
            == "a row selected before with texts of 11, 4 characters has the title and another time, and was found for another track")
        let twin = TrackRow(title: "Symphony No. 2: II. Andante cantabile con moto", duration: 488)
        #expect(Self.movement.account(of: [Self.last(for: twin, "II. Andante cantabile con moto", "8:08")])
            == "a row selected before with texts of 30, 4 characters has what follows the work's name and the track's time, and was found for another track")
        #expect(Self.movement.account(of: [Self.last(for: twin, "II. Andante cantabile con moto", "8:08", now: ["III. Menuetto", "3:20"])])
            == "a row selected before with texts of 13, 4 characters has another name and another time")
    }
}
