// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import Testing

/// Which addresses the helper fetches a cover from, and which covers it knows.
@Suite struct CoversTests {
    static let cover = "https://is1-ssl.mzstatic.com/image/thumb/Music/7f/9f/d6/mzi.vtnaewef.jpg/100x100bb.jpg"

    @Test func aCoversAddressIsTakenAtTheSizeAsked() {
        #expect(CoverAddress.sized(Self.cover, side: 600)?.absoluteString == "https://is1-ssl.mzstatic.com/image/thumb/Music/7f/9f/d6/mzi.vtnaewef.jpg/600x600bb.jpg")
        #expect(CoverAddress.sized(Self.cover, side: 64)?.absoluteString.hasSuffix("/300x300bb.jpg") == true)
        #expect(CoverAddress.sized(Self.cover, side: 301)?.absoluteString.hasSuffix("/600x600bb.jpg") == true)
        // A tablet's, since Dec 25, 2026.
        #expect(CoverAddress.sized(Self.cover, side: 840)?.absoluteString.hasSuffix("/1200x1200bb.jpg") == true)
        #expect(CoverAddress.sized(Self.cover, side: 1_200)?.absoluteString.hasSuffix("/1200x1200bb.jpg") == true)
        #expect(CoverAddress.sized(Self.cover, side: 5_000)?.absoluteString.hasSuffix("/1200x1200bb.jpg") == true)
    }

    @Test func nothingButACoverOnApplesImageHostIsFetched() {
        // What a search answer holds cannot send the helper to another host, or to another kind of address.
        for address in [
            "https://example.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "https://mzstatic.com.example.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "http://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "https://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg?to=elsewhere",
            "https://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg",
            "https://user@is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "file:///etc/hosts", "", "not an address"
        ] {
            #expect(CoverAddress.sized(address, side: 600) == nil, "\(address)")
        }
        #expect(throws: CoverAddress.Failure.notApples) { try AppleCoverFetcher().cover(at: "https://example.com/a/100x100bb.jpg", side: 600) }
    }

    @Test func aTrackIsKnownByItsTitleAndItsAlbumsWhateverTheirCase() {
        var known = KnownCovers()
        known.remember(CatalogAlbum(albumID: 268443092, title: "Kind of Blue", artist: "Miles Davis", tracks: [
            CatalogTrack(trackID: 1, albumID: 268443092, title: "So What", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 1, artworkURL: Self.cover),
            // A track with an address that is not Apple's is not remembered, and one with none neither.
            CatalogTrack(trackID: 2, albumID: 268443092, title: "Freddie Freeloader", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 2, artworkURL: "https://example.com/x/100x100bb.jpg"),
            CatalogTrack(trackID: 3, albumID: 268443092, title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 3)
        ]))
        #expect(known.address(title: "So What", album: "Kind of Blue") == Self.cover)
        #expect(known.address(title: "SO WHAT", album: "kind  of blue") == Self.cover)
        // The same title on another album is another track.
        #expect(known.address(title: "So What", album: "Greatest Hits") == nil)
        #expect(known.address(title: "Freddie Freeloader", album: "Kind of Blue") == nil)
        #expect(known.address(title: "Blue in Green", album: "Kind of Blue") == nil)
        // A track found for its words while it played is remembered by them, and its album by its number.
        known.remember(title: "Blue in Green", album: "Kind of Blue", albumID: 268443092, address: Self.cover)
        #expect(known.address(title: "blue in green", album: "Kind Of Blue") == Self.cover)
        #expect(known.address(albumID: 268443092) == Self.cover)
        known.remember(title: "All Blues", album: "Kind of Blue", albumID: 1, address: "https://example.com/x/100x100bb.jpg")
        #expect(known.address(title: "All Blues", album: "Kind of Blue") == nil)
    }

    @Test func aLinesCoverIsRememberedByTheLinesNameAndForThePlayingTrackOnlyWhereThereIsOneAlbum() {
        var known = KnownCovers()
        #expect(known.address(named: "words-0123456789abcdef") == nil)
        var isKept = known.remember(named: "words-0123456789abcdef", address: Self.cover, isTheOnlyOne: true)
        #expect(isKept)
        #expect(known.address(named: "words-0123456789abcdef") == Self.cover)
        #expect(known.addressOfTheOnlyOne(named: "words-0123456789abcdef") == Self.cover)
        isKept = known.remember(named: "words-fedcba9876543210", address: Self.cover, isTheOnlyOne: false)
        #expect(isKept)
        #expect(known.address(named: "words-fedcba9876543210") == Self.cover)
        #expect(known.addressOfTheOnlyOne(named: "words-fedcba9876543210") == nil)
        // An address that is not of a cover of Apple's is not remembered.
        isKept = known.remember(named: "words-00000000000000aa", address: "https://example.com/x/100x100bb.jpg", isTheOnlyOne: true)
        #expect(!isKept)
        #expect(known.address(named: "words-00000000000000aa") == nil)
    }

    // MARK: The playing track, found by its words

    static func song(_ title: String, _ artist: String, _ album: String, _ id: Int, length: Double? = nil, cover: String? = CoversTests.cover) -> CatalogTrack {
        CatalogTrack(trackID: id, albumID: id * 10, title: title, artist: artist, album: album, trackNumber: 1, duration: length, artworkURL: cover)
    }

    @Test func aPlayingTrackIsAskedForByItsTitleItsArtistAndItsAlbum() {
        let track = TrackInfo(title: " Take Five ", artist: "The Dave Brubeck Quartet", album: "Time Out", databaseID: 1)
        #expect(PlayingTrackSearch.text(for: track) == "Take Five The Dave Brubeck Quartet Time Out")
        // A Music that names no artist leaves it out, and a track with no album is not asked for.
        #expect(PlayingTrackSearch.text(for: TrackInfo(title: "Take Five", artist: "", album: "Time Out", databaseID: 1)) == "Take Five Time Out")
        #expect(PlayingTrackSearch.text(for: TrackInfo(title: "Take Five", artist: "Somebody", album: " ", databaseID: 1)) == nil)
        #expect(PlayingTrackSearch.text(for: TrackInfo(title: "", artist: "Somebody", album: "Time Out", databaseID: 1)) == nil)
        let long = TrackInfo(title: String(repeating: "a", count: 300), artist: "b", album: "c", databaseID: 1)
        #expect(PlayingTrackSearch.text(for: long)?.count == 200)
    }

    @Test func theSongThatIsThePlayingTrackHasItsTitleAndItsAlbum() {
        let track = TrackInfo(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324, databaseID: 1)
        // What the service gave for these words on Dec 24, 2026, in its order, with the lengths it gave.
        let found = [
            Self.song("Take Five", "The Dave Brubeck Quartet", "Time Out (50th Anniversary Legacy Edition)", 1, length: 324.68),
            Self.song("Take Five (Live)", "Dave Brubeck", "Time Out (50th Anniversary Legacy Edition)", 2, length: 438.4),
            Self.song("Take Five", "The Dave Brubeck Quartet", "Time Outtakes", 3, length: 348.574),
            Self.song("take five", "The Dave Brubeck Quartet", "TIME  OUT", 4, length: 328.832),
            Self.song("Take Five", "Dave Brubeck", "Dave Brubeck's Greatest Hits", 5, length: 324.16)
        ]
        // The album's name decides, whatever its case and spacing, and not the nearest length.
        #expect(PlayingTrackSearch.match(track, among: found)?.trackID == 4)
        // A song of the same title on another album has another cover, and is not taken.
        #expect(PlayingTrackSearch.match(track, among: Array(found.prefix(3))) == nil)
        #expect(PlayingTrackSearch.match(track, among: []) == nil)
    }

    @Test func ofSeveralSongsWithTheWordsTheSameArtistsAndThenTheNearestInLengthIsTaken() {
        let track = TrackInfo(title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 548, databaseID: 1)
        let found = [
            Self.song("So What", "A Tribute Band", "Kind of Blue", 1, length: 548),
            Self.song("So What", "Miles Davis", "Kind of Blue", 2, length: 562.64),
            Self.song("So What", "Miles Davis", "Kind of Blue", 3, length: 547.983),
            // One with no cover named is of no use.
            Self.song("So What", "Miles Davis", "Kind of Blue", 4, length: 548, cover: nil)
        ]
        #expect(PlayingTrackSearch.match(track, among: found)?.trackID == 3)
        // A Music that names no artist, or another, still has the album's song: the nearest in length.
        let unnamed = TrackInfo(title: "So What", artist: "", album: "Kind of Blue", duration: 548, databaseID: 1)
        #expect(PlayingTrackSearch.match(unnamed, among: found)?.trackID == 1)
        let other = TrackInfo(title: "So What", artist: "Miles Davis Sextet", album: "Kind of Blue", duration: 562, databaseID: 1)
        #expect(PlayingTrackSearch.match(other, among: found)?.trackID == 2)
        // With no length from Music the service's first is taken.
        let timeless = TrackInfo(title: "So What", artist: "Miles Davis", album: "Kind of Blue", databaseID: 1)
        #expect(PlayingTrackSearch.match(timeless, among: found)?.trackID == 2)
    }

    // MARK: The playing track's album, where none of the songs is the track

    static func album(_ title: String, _ artist: String, _ id: Int, cover: String? = CoversTests.cover) -> CatalogAlbumSummary {
        CatalogAlbumSummary(albumID: id, title: title, artist: artist, artworkURL: cover)
    }

    @Test func theAlbumOfAPlayingTrackIsAskedForByItsArtistAndItsName() {
        let track = TrackInfo(title: "Freddie Freeloader (feat. John Coltrane)", artist: " Miles Davis ", album: "Kind of Blue", databaseID: 1)
        #expect(PlayingTrackSearch.albumText(for: track) == "Miles Davis Kind of Blue")
        // With no artist nothing would tell the album from another of the same name.
        #expect(PlayingTrackSearch.albumText(for: TrackInfo(title: "So What", artist: " ", album: "Kind of Blue", databaseID: 1)) == nil)
        #expect(PlayingTrackSearch.albumText(for: TrackInfo(title: "So What", artist: "Miles Davis", album: "", databaseID: 1)) == nil)
        let long = TrackInfo(title: "a", artist: String(repeating: "b", count: 300), album: "c", databaseID: 1)
        #expect(PlayingTrackSearch.albumText(for: long)?.count == 200)
    }

    @Test func theAlbumOfAPlayingTrackHasItsNameAndItsArtist() {
        let track = TrackInfo(title: "Freddie Freeloader (feat. John Coltrane)", artist: "Miles Davis", album: "Kind of Blue", databaseID: 1)
        let found = [
            Self.album("Kind of Blue (Legacy Edition)", "Miles Davis", 1),
            Self.album("Kind of Blue", "A Tribute Band", 2),
            // One with no cover named is of no use.
            Self.album("Kind of Blue", "Miles Davis", 3, cover: nil),
            Self.album("KIND  OF BLUE", "miles davis", 4),
            Self.album("Kind of Blue", "Miles Davis", 5)
        ]
        #expect(PlayingTrackSearch.album(of: track, among: found)?.albumID == 4)
        // The artist has it twice here, and once where the second is left out. Somebody else's of that
        // name, and another edition by its name, are no matter.
        #expect(PlayingTrackSearch.hasNamesake(found[3], among: found))
        #expect(!PlayingTrackSearch.hasNamesake(found[3], among: [found[0], found[1], found[3]]))
        // An album of the same name by somebody else is another album, with another cover.
        #expect(PlayingTrackSearch.album(of: track, among: Array(found.prefix(3))) == nil)
        #expect(PlayingTrackSearch.album(of: track, among: []) == nil)
        #expect(PlayingTrackSearch.album(of: TrackInfo(title: "So What", artist: "", album: "Kind of Blue", databaseID: 1), among: found) == nil)
    }

    @Test func anAlbumByAnybodyIsTheTracksWhenItHasTheSongByTheTracksArtist() {
        let found = [
            Self.album("Hits", "Various Artists", 1), Self.album("More Hits", "Various Artists", 2), Self.album("HITS ", "Somebody", 3)
        ] + (4...9).map { Self.album("Hits", "Artist \($0)", $0) }
        #expect(PlayingTrackSearch.albumsByAnybody(named: "hits", among: found) == [1, 3, 4, 5, 6])
        #expect(PlayingTrackSearch.albumsByAnybody(named: "Other Hits", among: found) == [])
        #expect(PlayingTrackSearch.albumsByAnybody(named: " ", among: [Self.album("", "Somebody", 1)]) == [])
        let track = TrackInfo(title: "So What", artist: "Miles Davis", album: "Hits", databaseID: 1)
        let songs = [Self.song("So What", "A Tribute Band", "Hits", 1), Self.song("All Blues", "Miles Davis", "Hits", 3), Self.song("SO WHAT", "miles  davis", "Hits", 4)]
        #expect(PlayingTrackSearch.song(track, on: songs)?.trackID == 4)
        #expect(PlayingTrackSearch.song(track, on: Array(songs.prefix(2))) == nil)
        #expect(PlayingTrackSearch.song(TrackInfo(title: "So What", artist: "", album: "Hits", databaseID: 1), on: [Self.song("So What", "", "Hits", 1)]) == nil)
    }

    @Test func aTrackByTwoIsLookedForOnTheAlbumOfOneOfThem() {
        func track(_ artist: String) -> TrackInfo { TrackInfo(title: "So What", artist: artist, album: "Kind of Blue", databaseID: 1) }
        let found = [Self.album("Kind of Blue", "Miles Davis", 1), Self.album("Kind of Blue", "Miles Davis & John Coltrane", 2)]
        #expect(PlayingTrackSearch.album(of: track("John Coltrane, Miles Davis & Bill Evans"), among: found)?.albumID == 1)
        // The album by just those artists goes before the album of one of them.
        #expect(PlayingTrackSearch.album(of: track("Miles Davis & John Coltrane"), among: found)?.albumID == 2)
        // A name that is only a part of another word is no artist of the track. Further on it may be.
        let air = [Self.album("Kind of Blue", "Air", 3)]
        #expect(PlayingTrackSearch.album(of: track("Fairport Convention"), among: air) == nil)
        #expect(PlayingTrackSearch.album(of: track("Fairport Convention & Air"), among: air)?.albumID == 3)
        #expect(PlayingTrackSearch.album(of: track("Miles Davis"), among: [Self.album("Kind of Blue", "", 4)]) == nil)
    }

    @Test func theArtistOfAPlayingTrackIsTheOneOfThatNameAndThenOneNamedAmongOthers() {
        func track(_ artist: String) -> TrackInfo { TrackInfo(title: "So What", artist: artist, album: "Kind of Blue", databaseID: 1) }
        let found = [
            CatalogArtistSummary(artistID: 1, name: "Miles Davis Quintet"), CatalogArtistSummary(artistID: 2, name: "Air"),
            CatalogArtistSummary(artistID: 3, name: "MILES  DAVIS"), CatalogArtistSummary(artistID: 4, name: "Miles Davis")
        ]
        #expect(PlayingTrackSearch.artist(of: track("Miles Davis"), among: found)?.artistID == 3)
        #expect(PlayingTrackSearch.artist(of: track("John Coltrane & Miles Davis"), among: found)?.artistID == 3)
        // A name that is a part of another word is nobody's.
        #expect(PlayingTrackSearch.artist(of: track("Fairport Convention"), among: found) == nil)
        #expect(PlayingTrackSearch.artist(of: track(""), among: found) == nil)
        #expect(PlayingTrackSearch.artist(of: track("Miles Davis"), among: []) == nil)
    }
}
