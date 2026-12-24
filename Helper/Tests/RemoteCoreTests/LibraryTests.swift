// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The library as the helper lists it from memory. The tracks here are a made-up library: albums of
/// the catalog, with what a library also holds, such as a compilation, a track with no names, and
/// one artist spelled two ways.
@Suite struct LibraryTests {
    static func track(
        _ id: Int, _ title: String, _ artist: String, _ album: String, genre: String = "Jazz", composer: String = "",
        number: Int = 0, disc: Int = 1, year: Int = 0, albumArtist: String = "", compilation: Bool = false,
        sortArtist: String = "", sortAlbum: String = "", sortTitle: String = ""
    ) -> LibraryTrack {
        LibraryTrack(
            persistentID: String(format: "%016X", id), title: title, artist: artist, albumArtist: albumArtist, album: album,
            genre: genre, composer: composer, trackNumber: number, discNumber: disc, year: year, duration: 200 + Double(id),
            compilation: compilation, sortTitle: sortTitle, sortArtist: sortArtist, sortAlbum: sortAlbum
        )
    }

    static let tracks: [LibraryTrack] = [
        track(0xA3, "Blue in Green", "Miles Davis", "Kind of Blue", composer: "Miles Davis & Bill Evans", number: 3, year: 1959),
        track(0xA1, "So What", "Miles Davis", "Kind of Blue", composer: "Miles Davis", number: 1, year: 1959),
        track(0xA2, "Freddie Freeloader", "Miles Davis", "Kind of Blue", composer: "Miles Davis", number: 2, year: 1997),
        // The same artist as Music has him on another album, spelled without capitals.
        track(0xB1, "Milestones", "miles davis", "Milestones", composer: "Miles Davis", number: 6, year: 1958),
        // Music's own sort words put this quartet under D.
        track(0xC1, "Blue Rondo À la Turk", "The Dave Brubeck Quartet", "Time Out", composer: "Dave Brubeck", number: 1, year: 1959, sortArtist: "Dave Brubeck Quartet"),
        track(0xC3, "Take Five", "The Dave Brubeck Quartet", "Time Out", composer: "Paul Desmond", number: 3, year: 1959, sortArtist: "Dave Brubeck Quartet"),
        // No sort words: the article is left out by the helper.
        track(0xD1, "Django", "The Modern Jazz Quartet", "Django", composer: "John Lewis", number: 1, year: 1956),
        // An album artist that is not the tracks' artist.
        track(0xE1, "Can't We Be Friends?", "Ella Fitzgerald", "Ella and Louis", number: 1, year: 1956, albumArtist: "Ella Fitzgerald & Louis Armstrong"),
        // A compilation with no album artist: one album, under "Various Artists".
        track(0xF2, "My Funny Valentine", "Chet Baker", "Jazz at Midnight", number: 2, compilation: true),
        track(0xF1, "Feeling Good", "Nina Simone", "Jazz at Midnight", number: 1, compilation: true),
        // Two discs, and a track with no number.
        track(0x101, "Aria", "Glenn Gould", "Goldberg Variations", genre: "Classical", composer: "Johann Sebastian Bach", number: 1, disc: 1, year: 1981),
        track(0x103, "Variation 30", "Glenn Gould", "Goldberg Variations", genre: "Classical", composer: "Johann Sebastian Bach", number: 1, disc: 2, year: 1981),
        track(0x102, "Variation 1", "Glenn Gould", "Goldberg Variations", genre: "Classical", composer: "Johann Sebastian Bach", number: 2, disc: 1, year: 1981),
        track(0x104, "An Interview", "Glenn Gould", "Goldberg Variations", genre: "Classical", disc: 2, year: 1981),
        // Music has no artist, no album and no genre for this one.
        track(0x111, "Untitled Recording", "", "", genre: "")
    ]

    static let index = LibraryIndex(tracks: tracks)

    func titles(_ page: LibraryPage) -> [String] { page.items.map(\.title) }

    @Test func artistsAreTheOnesTheAlbumsAreListedUnder() {
        let artists = Self.index.page(.artists)
        #expect(titles(artists) == [
            "The Dave Brubeck Quartet", "Ella Fitzgerald & Louis Armstrong", "Glenn Gould", "Miles Davis",
            "The Modern Jazz Quartet", "Various Artists", ""
        ])
        #expect(artists.total == 7)
        // Two spellings are one artist, with both albums.
        let miles = artists.items[3]
        #expect(miles.kind == "artist")
        #expect(miles.albumCount == 2)
        #expect(miles.trackCount == 4)
        #expect(miles.item == .librarySet(LibraryScope(artist: "Miles Davis")))
        // The tracks Music has no artist for are one artist with no name, last.
        #expect(artists.items.last?.trackCount == 1)
        #expect(artists.items.last?.item == .librarySet(LibraryScope(artist: "")))
    }

    @Test func aCompilationStaysOneAlbum() {
        let albums = Self.index.page(.albums)
        #expect(titles(albums) == ["Django", "Ella and Louis", "Goldberg Variations", "Jazz at Midnight", "Kind of Blue", "Milestones", "Time Out", ""])
        let compilation = albums.items[3]
        #expect(compilation.artist == LibraryIndex.variousArtists)
        #expect(compilation.trackCount == 2)
        #expect(compilation.item == .librarySet(LibraryScope(artist: "Various Artists", album: "Jazz at Midnight")))
        // An album has the latest year of its tracks, and none when no track has one.
        #expect(albums.items[4].year == 1997)
        #expect(compilation.year == nil)
        #expect(compilation.json["year"] == nil)
        #expect(albums.items[4].json["year"] as? Int == 1997)
    }

    @Test func anAlbumsTracksAreInTheAlbumsOrder() {
        let album = LibraryScope(artist: "Glenn Gould", album: "Goldberg Variations")
        let songs = Self.index.page(.songs, within: album)
        // By disc, then by number, and the track with no number after those of its disc that have one.
        #expect(titles(songs) == ["Aria", "Variation 1", "Variation 30", "An Interview"])
        #expect(songs.items[1].trackNumber == 2)
        #expect(songs.items[2].discNumber == 2)
        #expect(songs.items[3].trackNumber == nil)
        // A song is played as a search of the library gives it: by Music's identifier for the track.
        #expect(songs.items[0].item == .library(persistentID: "0000000000000101"))
        #expect(songs.items[0].kind == "song")
        #expect(songs.items[0].duration == 457)
    }

    @Test func songsOutsideAnAlbumAreInTheOrderOfTheirTitles() {
        let songs = Self.index.page(.songs, within: LibraryScope(artist: "miles davis"))
        #expect(titles(songs) == ["Blue in Green", "Freddie Freeloader", "Milestones", "So What"])
        // "An Interview" is under I, and an accent makes no difference.
        let all = titles(Self.index.page(.songs))
        #expect(all.firstIndex(of: "An Interview")! > all.firstIndex(of: "Freddie Freeloader")!)
        #expect(all.firstIndex(of: "An Interview")! < all.firstIndex(of: "Milestones")!)
        #expect(all.count == Self.tracks.count)
    }

    @Test func numbersCountAsNumbersAndCapitalsMakeNoDifference() {
        #expect(LibraryIndex.inOrder("2 Degrees East", "10 to 4") == true)
        #expect(LibraryIndex.inOrder("so what", "So What") == nil)
        #expect(LibraryIndex.inOrder("Élan", "Elbow") == true)
        #expect(LibraryIndex.inOrder("", "Zebra") == false)
        #expect(LibraryIndex.sortWords("The Modern Jazz Quartet") == "Modern Jazz Quartet")
        #expect(LibraryIndex.sortWords("A Love Supreme") == "Love Supreme")
        #expect(LibraryIndex.sortWords("The") == "The")
        #expect(LibraryIndex.sortWords("Theme") == "Theme")
        #expect(LibraryIndex.sortWords("The Dave Brubeck Quartet", musics: "Dave Brubeck Quartet") == "Dave Brubeck Quartet")
    }

    @Test func narrowingGoesOnFromWhereItWas() throws {
        let genres = Self.index.page(.genres)
        // A track with no genre is in none.
        #expect(titles(genres) == ["Classical", "Jazz"])
        #expect(genres.items[1].albumCount == 6)
        guard case let .librarySet(jazz) = genres.items[1].item else {
            Issue.record("A genre's reference is a part of the library.")
            return
        }
        #expect(jazz == LibraryScope(genre: "Jazz"))

        let artists = Self.index.page(.artists, within: jazz)
        #expect(!titles(artists).contains("Glenn Gould"))
        let miles = try #require(artists.items.first { $0.title == "Miles Davis" })
        guard case let .librarySet(milesInJazz) = miles.item else { return }
        #expect(milesInJazz == LibraryScope(artist: "Miles Davis", genre: "Jazz"))

        let albums = Self.index.page(.albums, within: milesInJazz)
        #expect(titles(albums) == ["Kind of Blue", "Milestones"])
        guard case let .librarySet(album) = albums.items[0].item else { return }
        #expect(album == LibraryScope(artist: "Miles Davis", album: "Kind of Blue", genre: "Jazz"))
        #expect(titles(Self.index.page(.songs, within: album)) == ["So What", "Freddie Freeloader", "Blue in Green"])

        // A composer's albums, and what a part of the library does not hold.
        let composers = Self.index.page(.composers)
        #expect(titles(composers) == ["Dave Brubeck", "Johann Sebastian Bach", "John Lewis", "Miles Davis", "Miles Davis & Bill Evans", "Paul Desmond"])
        #expect(titles(Self.index.page(.albums, within: LibraryScope(composer: "Miles Davis"))) == ["Kind of Blue", "Milestones"])
        #expect(Self.index.page(.albums, within: LibraryScope(artist: "Nobody")).total == 0)
        #expect(Self.index.page(.genres, within: LibraryScope(artist: "Glenn Gould")).items.map(\.title) == ["Classical"])
    }

    @Test func theFirstPageSaysWhereEachLetterBegins() {
        func places(_ page: LibraryPage) -> [String]? { page.letters?.map { "\($0.letter)\($0.offset)" } }
        // By the words the list is in order by: the quartets under D and M, and what has no name last.
        #expect(places(Self.index.page(.artists)) == ["D0", "E1", "G2", "M3", "V5", "#6"])
        #expect(places(Self.index.page(.albums)) == ["D0", "E1", "G2", "J3", "K4", "M5", "T6", "#7"])
        // The places are in the whole list, whatever the page holds of it.
        #expect(places(Self.index.page(.artists, limit: 2)) == ["D0", "E1", "G2", "M3", "V5", "#6"])
        // A later page has none, and neither have the songs of an album, which are in its order.
        #expect(Self.index.page(.artists, offset: 2).letters == nil)
        #expect(Self.index.page(.songs, within: LibraryScope(artist: "Miles Davis", album: "Kind of Blue")).letters == nil)
        // Within a part of the library the places are that part's.
        #expect(places(Self.index.page(.albums, within: LibraryScope(artist: "Miles Davis"))) == ["K0", "M1"])
        #expect(Self.index.page(.songs).letters?.first == LetterPlace(letter: "A", offset: 0))
    }

    @Test func aLineStandsUnderItsFirstLetterWhateverItsCaseOrAccent() {
        #expect(LibraryIndex.mark(for: "élan") == "E")
        #expect(LibraryIndex.mark(for: " zebra") == "Z")
        #expect(LibraryIndex.mark(for: "2 Tone") == "#")
        #expect(LibraryIndex.mark(for: "(What's the Story)") == "#")
        #expect(LibraryIndex.mark(for: "") == "#")
    }

    @Test func albumsAndArtistsAreFoundByAPartOfTheirName() {
        func found(_ list: LibraryList, _ text: String, limit: Int = 25) -> [String] { Self.index.search(list, matching: text, limit: limit).map(\.title) }
        #expect(found(.albums, "blue") == ["Kind of Blue"])
        #expect(found(.artists, "QUARTET") == ["The Dave Brubeck Quartet", "The Modern Jazz Quartet"])
        #expect(found(.artists, "quartet", limit: 1) == ["The Dave Brubeck Quartet"])
        #expect(found(.artists, "ella") == ["Ella Fitzgerald & Louis Armstrong"])
        #expect(found(.albums, "nothing of the kind").isEmpty)
        #expect(found(.albums, "  ").isEmpty)
        // What is found is what the list gives, reference and all, so that it opens as a line of the list does.
        let album = Self.index.search(.albums, matching: "kind of", limit: 5).first
        #expect(album == Self.index.page(.albums).items.first { $0.title == "Kind of Blue" })
        #expect(album?.item == .librarySet(LibraryScope(artist: "Miles Davis", album: "Kind of Blue")))
    }

    @Test func aPageSaysWhereItIsInTheWholeList() {
        let first = Self.index.page(.songs, offset: 0, limit: 4)
        #expect(first.items.count == 4)
        #expect(first.total == 15)
        #expect(first.offset == 0)
        let last = Self.index.page(.songs, offset: 12, limit: 4)
        #expect(last.items.count == 3)
        #expect(last.offset == 12)
        // Past the end there is nothing, and the page says where the list ends.
        let past = Self.index.page(.songs, offset: 40, limit: 4)
        #expect(past.items.isEmpty)
        #expect(past.offset == 15)
        // The pages together are the list.
        let whole = Self.index.page(.songs, limit: 200).items
        #expect(Array(whole[0..<4]) == first.items)
        #expect(Array(whole[12...]) == last.items)
        let json = first.json
        #expect(json["list"] as? String == "songs")
        #expect(json["total"] as? Int == 15)
        #expect(json["revision"] as? String == Self.index.revision)
    }

    @Test func theRevisionIsTheLibrarysAndNotTheOrderItWasReadIn() {
        #expect(Self.index.revision.count == 12)
        #expect(LibraryIndex(tracks: Self.tracks.reversed()).revision == Self.index.revision)
        var renamed = Self.tracks
        renamed[0].title = "Blue In Green"
        #expect(LibraryIndex(tracks: renamed).revision != Self.index.revision)
        #expect(LibraryIndex(tracks: Array(Self.tracks.dropLast())).revision != Self.index.revision)
        // An empty library is a library.
        let empty = LibraryIndex(tracks: [])
        #expect(empty.page(.artists).total == 0)
        #expect(empty.trackCount == 0)
    }

    @Test func aTrackMusicPassesOverIsMarkedInEveryList() {
        // Music's two answers come to one mark, and a track with no file is said to have none.
        #expect(PassedOver(ticked: true, heldAsAFileThatIsMissing: false) == nil)
        #expect(PassedOver(ticked: false, heldAsAFileThatIsMissing: false) == .unticked)
        #expect(PassedOver(ticked: true, heldAsAFileThatIsMissing: true) == .noFile)
        #expect(PassedOver(ticked: false, heldAsAFileThatIsMissing: true) == .noFile)

        // A list of the library.
        var tracks = Self.tracks
        tracks[1].passedOver = .unticked  // So What
        tracks[2].passedOver = .noFile  // Freddie Freeloader
        let songs = LibraryIndex(tracks: tracks).page(.songs, within: LibraryScope(album: "Kind of Blue")).items
        #expect(songs.map(\.title) == ["So What", "Freddie Freeloader", "Blue in Green"])
        #expect(songs.map { $0.json["passedOver"] as? String } == ["unticked", "noFile", nil])
        // A track Music plays says nothing of it, as every track did before the mark.
        #expect(Self.index.page(.songs).items.allSatisfy { $0.json["passedOver"] == nil })

        // A playlist, and a result of a search of the library.
        let contents = PlaylistContents(persistentID: "00000000000000AB", title: "Evening", tracks: [
            LibraryEntry(persistentID: "00000000000000A1", title: "So What"),
            LibraryEntry(persistentID: "00000000000000A2", title: "Freddie Freeloader", passedOver: .noFile)
        ])
        let listed = contents.json(offset: 0, limit: 5)["tracks"] as? [[String: Any]] ?? []
        #expect(listed.map { $0["passedOver"] as? String } == [nil, "noFile"])
        #expect(ResultItem(libraryTrack: LibraryEntry(persistentID: "00000000000000A1", title: "So What", passedOver: .unticked)).json["passedOver"] as? String == "unticked")
    }

    @Test func theRevisionChangesWhenATrackComesToBePassedOver() {
        var tracks = Self.tracks
        tracks[1].passedOver = .unticked
        let unticked = LibraryIndex(tracks: tracks).revision
        #expect(unticked != Self.index.revision)
        tracks[1].passedOver = .noFile
        #expect(LibraryIndex(tracks: tracks).revision != unticked)
        // Ticked again, the library is the one it was.
        tracks[1].passedOver = nil
        #expect(LibraryIndex(tracks: tracks).revision == Self.index.revision)
    }

    @Test func aPlaylistsTracksKeepTheirPlaces() {
        let contents = PlaylistContents(persistentID: "00000000000000AB", title: "Evening", tracks: [
            LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562),
            LibraryEntry(persistentID: "00000000000000C3", title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out"),
            // The same track twice is two places.
            LibraryEntry(persistentID: "00000000000000A1", title: "So What", artist: "Miles Davis", album: "Kind of Blue", duration: 562)
        ])
        let page = contents.json(offset: 1, limit: 5)
        #expect(page["title"] as? String == "Evening")
        #expect(page["total"] as? Int == 3)
        #expect(page["offset"] as? Int == 1)
        #expect(ItemReference(json: page["item"]) == .playlist(persistentID: "00000000000000AB"))
        let tracks = page["tracks"] as? [[String: Any]] ?? []
        #expect(tracks.map { $0["title"] as? String } == ["Take Five", "So What"])
        // A place is counted from 1, in the whole playlist and not in the page.
        #expect(ItemReference(json: tracks[0]["item"]) == .playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000C3", index: 2))
        #expect(ItemReference(json: tracks[1]["item"]) == .playlistTrack(playlistID: "00000000000000AB", trackID: "00000000000000A1", index: 3))
        #expect((contents.json(offset: 9, limit: 5)["tracks"] as? [[String: Any]])?.isEmpty == true)
    }
}
