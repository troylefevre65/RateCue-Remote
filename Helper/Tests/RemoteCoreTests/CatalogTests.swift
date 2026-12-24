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
}
