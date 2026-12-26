// SPDX-License-Identifier: GPL-3.0-only
import CryptoKit
import Foundation

/// One track of the listener's library, with what Music gives to list it and to sort it by.
public struct LibraryTrack: Codable, Equatable, Sendable {
    /// Music's lasting identifier for the track, 16 hexadecimal digits.
    public let persistentID: String
    public var title: String
    public var artist: String
    public var albumArtist: String
    public var album: String
    public var genre: String
    public var composer: String
    /// 0 when Music has none.
    public var trackNumber: Int
    public var discNumber: Int
    public var year: Int
    public var duration: Double?
    /// True for a track of an album that Music holds as a compilation.
    public var compilation: Bool
    /// Music's own words to sort by, such as "Beatles" for "The Beatles". Empty when it has none.
    public var sortTitle: String
    public var sortArtist: String
    public var sortAlbumArtist: String
    public var sortAlbum: String
    /// Why Music passes the track over when it plays a list. Nil for a track it plays.
    public var passedOver: PassedOver?

    public init(
        persistentID: String, title: String, artist: String = "", albumArtist: String = "", album: String = "",
        genre: String = "", composer: String = "", trackNumber: Int = 0, discNumber: Int = 0, year: Int = 0,
        duration: Double? = nil, compilation: Bool = false, sortTitle: String = "", sortArtist: String = "",
        sortAlbumArtist: String = "", sortAlbum: String = "", passedOver: PassedOver? = nil
    ) {
        self.persistentID = persistentID
        self.title = title
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
        self.genre = genre
        self.composer = composer
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.year = year
        self.duration = duration
        self.compilation = compilation
        self.sortTitle = sortTitle
        self.sortArtist = sortArtist
        self.sortAlbumArtist = sortAlbumArtist
        self.sortAlbum = sortAlbum
        self.passedOver = passedOver
    }
}

/// A part of the library: the tracks that match every name given. The helper makes one for each
/// artist, album, genre and composer it lists, and a handset hands it back to see what is in it.
///
/// The names are the library's own, as Music gave them. A name that comes back from a handset is
/// compared with the index the helper holds and goes no further: it is never sent to Music.
public struct LibraryScope: Equatable, Sendable {
    /// The artist an album is listed under. See `LibraryIndex`.
    public var artist: String?
    public var album: String?
    public var genre: String?
    public var composer: String?

    /// The longest name the helper takes back from a handset, in characters.
    public static let longestName = 300

    public init(artist: String? = nil, album: String? = nil, genre: String? = nil, composer: String? = nil) {
        self.artist = artist
        self.album = album
        self.genre = genre
        self.composer = composer
    }

    /// True for the whole library.
    public var isEmpty: Bool { artist == nil && album == nil && genre == nil && composer == nil }

    public var json: [String: Any] {
        var fields: [String: Any] = [:]
        if let artist { fields["artist"] = artist }
        if let album { fields["album"] = album }
        if let genre { fields["genre"] = genre }
        if let composer { fields["composer"] = composer }
        return fields
    }

    /// Nil when no name is given, or when one is not text or is longer than the helper takes back.
    /// An empty name is a name: it stands for the tracks Music has no artist or album for.
    public init?(json fields: [String: Any]) {
        var names: [String: String] = [:]
        for key in ["artist", "album", "genre", "composer"] {
            guard let value = fields[key] else { continue }
            guard let name = value as? String, name.count <= Self.longestName else { return nil }
            names[key] = name
        }
        guard !names.isEmpty else { return nil }
        self.init(artist: names["artist"], album: names["album"], genre: names["genre"], composer: names["composer"])
    }
}

public enum LibraryList: String, Equatable, Sendable, CaseIterable {
    case artists, albums, songs, genres, composers
}

/// Some lines of one list of the library, with how many the whole list has.
public struct LibraryPage: Equatable, Sendable {
    public let list: LibraryList
    public let items: [ResultItem]
    public let total: Int
    /// How many lines of the list come before the first of `items`.
    public let offset: Int
    /// The `revision` of the index the lines were taken from.
    public let revision: String
    /// Where each letter begins in the whole list, given with its first page. Nil with a later
    /// page, and for the songs of one album, which are in the album's order.
    public var letters: [LetterPlace]?

    public var json: [String: Any] {
        var fields: [String: Any] = ["list": list.rawValue, "items": items.map(\.json), "total": total, "offset": offset, "revision": revision]
        if let letters { fields["letters"] = letters.map { ["letter": $0.letter, "offset": $0.offset] as [String: Any] } }
        return fields
    }
}

/// Where the lines under one letter begin in a list: how many lines come before the first of them.
public struct LetterPlace: Equatable, Sendable {
    /// A to Z, or "#" for a line that begins with no letter.
    public let letter: String
    public let offset: Int

    public init(letter: String, offset: Int) {
        self.letter = letter
        self.offset = offset
    }
}

/// One of the listener's playlists with its tracks, in the playlist's own order.
public struct PlaylistContents: Equatable, Sendable {
    public let persistentID: String
    public let title: String
    public let tracks: [LibraryEntry]

    public init(persistentID: String, title: String, tracks: [LibraryEntry]) {
        self.persistentID = persistentID
        self.title = title
        self.tracks = tracks
    }

    /// How Music comes to one of the playlist's tracks when it plays the playlist whole.
    public struct Way: Equatable, Sendable {
        /// The track it begins with, by its lasting identifier.
        public let first: String
        /// How many tracks it plays before it comes to the one meant.
        public let before: Int
    }

    /// How Music comes to the track `trackID` when it plays the playlist whole. Nil when Music goes
    /// past that track, or the playlist does not have it. Nil as well for a further place of the very
    /// track the playlist begins with: Music says the same of both places, so nobody could tell
    /// whether it had gone on to the second.
    ///
    /// It is the track at `index`, counted from 1, when that is still the one chosen, and otherwise
    /// the first that is: as Music's command for a track of a playlist is given it.
    public func way(to trackID: String, at index: Int) -> Way? {
        let isStillThere = tracks.indices.contains(index - 1) && tracks[index - 1].persistentID == trackID
        let place = isStillThere ? index - 1 : tracks.firstIndex { $0.persistentID == trackID }
        guard let place, tracks[place].passedOver == nil else { return nil }
        let played = tracks[...place].filter { $0.passedOver == nil }
        guard let first = played.first?.persistentID, first != trackID || played.count == 1 else { return nil }
        return Way(first: first, before: played.count - 1)
    }

    /// The playlist as a reply gives it: `limit` of its tracks from the one after `offset`. Each
    /// track's reference says its place in the playlist, counted from 1, so that the playlist can
    /// be played from it.
    public func json(offset: Int, limit: Int) -> [String: Any] {
        let start = min(max(offset, 0), tracks.count)
        let end = min(start + max(limit, 0), tracks.count)
        return [
            "title": title, "item": ItemReference.playlist(persistentID: persistentID).json,
            "total": tracks.count, "offset": start,
            "tracks": (start..<end).map { ResultItem(playlistTrack: tracks[$0], of: persistentID, at: $0 + 1).json }
        ]
    }
}

/// The listener's library, read from Music once and listed from memory: by artist, album, genre and
/// composer, and as songs.
///
/// **Which artist an album is listed under.** A track's album artist when it has one. "Various
/// Artists" for a track of a compilation that has none. Otherwise the track's artist. An album is
/// the tracks with one album title under one such artist, so a compilation stays one album.
///
/// **Names that differ only in capitals** are one artist, album, genre or composer, shown as the
/// first track read spells it.
///
/// **Order.** A list is in the order of Music's own sort words where a track has them, and of the
/// name without a leading "The", "A" or "An" where it has none. Capitals and accents make no
/// difference, and a number counts as a number. The tracks of one album are in the album's order:
/// by disc, then by track number, with a track that has no number after those that have.
///
/// **Music has no name** for the artist or the album of some tracks. They are listed under an
/// artist or an album with an empty title, last, and a handset says in its own words what that is.
/// A track with no genre or no composer is in no genre and under no composer.
public struct LibraryIndex: Sendable {
    public static let variousArtists = "Various Artists"

    public let trackCount: Int
    /// The same for the same tracks, in whatever order Music gave them, and different when a track
    /// is added, removed or named anew, or comes to be passed over or to be played again. A handset
    /// that pages through a list sees by it that the library was read again between two pages.
    public let revision: String

    private let rows: [Row]

    private struct Row: Sendable {
        let track: LibraryTrack
        /// The artist the track's album is listed under.
        let owner: String
        let ownerKey: String
        let ownerSort: String
        let albumKey: String
        let albumSort: String
        let genreKey: String
        let composerKey: String
        let titleSort: String
        /// The title as a search sees it, and with it everything else a song is found by.
        let title: String
        let names: String
    }

    public init(tracks: [LibraryTrack]) {
        trackCount = tracks.count
        rows = tracks.map { track in
            let owner: String
            let ownerSort: String
            if !Self.key(track.albumArtist).isEmpty {
                owner = track.albumArtist
                ownerSort = Self.sortWords(track.albumArtist, musics: track.sortAlbumArtist)
            } else if track.compilation {
                owner = Self.variousArtists
                ownerSort = Self.variousArtists
            } else {
                owner = track.artist
                ownerSort = Self.sortWords(track.artist, musics: track.sortArtist)
            }
            let title = Self.searched([track.title])
            return Row(
                track: track, owner: owner, ownerKey: Self.key(owner), ownerSort: ownerSort,
                albumKey: Self.key(track.album), albumSort: Self.sortWords(track.album, musics: track.sortAlbum),
                genreKey: Self.key(track.genre), composerKey: Self.key(track.composer),
                titleSort: Self.sortWords(track.title, musics: track.sortTitle), title: title,
                names: title + " " + Self.searched([track.artist, track.album, track.albumArtist, track.composer, track.genre])
            )
        }
        revision = Self.revision(of: tracks)
    }

    /// What two names are compared by to say whether they are the same one.
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// The words of a name or of a text, as a search sees them: with case and accents set aside, and
    /// with the straight form of what a keyboard makes round by itself. An iPhone writes "don’t" for a
    /// name that Music has as "Don't", and Music's own search finds nothing by that.
    static func words(_ name: String) -> [Substring] {
        var folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        if folded.utf8.contains(where: { $0 >= 0x80 }) {
            folded = String(folded.map { character -> Character in
                switch character {
                case "\u{2018}", "\u{2019}", "\u{02BC}", "\u{2032}": "'"
                case "\u{201C}", "\u{201D}", "\u{2033}": "\""
                case "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}": "-"
                default: character
                }
            })
        }
        return folded.split(whereSeparator: \.isWhitespace)
    }

    /// What a word is looked for in: the words of `names`, and behind each that has more in it than
    /// letters and figures the same word without the rest. So "dont" finds "Don't" as "don't" does, and
    /// "acdc" finds "AC/DC", as they do in Music's own search.
    static func searched(_ names: [String]) -> String {
        var found: [Substring] = []
        for word in words(names.joined(separator: " ")) {
            found.append(word)
            if word.utf8.allSatisfy({ (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) }) { continue }
            let bare = word.filter { $0.isLetter || $0.isNumber }
            if !bare.isEmpty, bare != word { found.append(Substring(bare)) }
        }
        return found.joined(separator: " ")
    }

    /// The words a name is put in order by: Music's own when it has them, and otherwise the name
    /// without a leading article.
    static func sortWords(_ name: String, musics: String = "") -> String {
        let given = musics.trimmingCharacters(in: .whitespacesAndNewlines)
        if !given.isEmpty { return given }
        let plain = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for article in ["the ", "an ", "a "] where plain.count > article.count && plain.lowercased().hasPrefix(article) {
            return String(plain.dropFirst(article.count))
        }
        return plain
    }

    /// True when `first` comes before `second`. An empty name, which is no name, comes last.
    ///
    /// The order is that of English on every Mac, whatever its language. It is not that of
    /// `en_US_POSIX`, which has every capital before every small letter even where it is told to set
    /// case aside: until Dec 25, 2026 "Blue Rondo" came before "Blue in Green" by it, and an artist
    /// written in small letters after Z.
    static func inOrder(_ first: String, _ second: String) -> Bool? {
        if first.isEmpty != second.isEmpty { return second.isEmpty }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive, .numeric]
        switch first.compare(second, options: options, range: nil, locale: Locale(identifier: "en_US")) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return nil
        }
    }

    /// Puts `first` before `second` by the first pair of words that differ.
    private static func before(_ pairs: [(String, String)]) -> Bool {
        for (first, second) in pairs {
            if let decided = inOrder(first, second) { return decided }
        }
        return false
    }

    private static func revision(of tracks: [LibraryTrack]) -> String {
        var hash = SHA256()
        for track in tracks.sorted(by: { $0.persistentID < $1.persistentID }) {
            let fields = [
                track.persistentID, track.title, track.artist, track.albumArtist, track.album, track.genre, track.composer,
                String(track.trackNumber), String(track.discNumber), String(track.year), track.duration.map { String($0) } ?? "",
                track.compilation ? "1" : "0", track.sortTitle, track.sortArtist, track.sortAlbumArtist, track.sortAlbum
            ]
            // Added only for a track that is passed over, so that a library with none has the
            // revision it had before the mark was read.
                + (track.passedOver.map { [$0.rawValue] } ?? [])
            hash.update(data: Data((fields.joined(separator: "\u{1F}") + "\u{1E}").utf8))
        }
        return hash.finalize().prefix(6).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Lists

    /// `limit` lines of one list from the one after `offset`, of the whole library or of the part
    /// that `scope` names. The reference of each artist, album, genre and composer listed is
    /// `scope` with that name added, so that narrowing goes on from where it was.
    public func page(_ list: LibraryList, within scope: LibraryScope = LibraryScope(), offset: Int = 0, limit: Int = 100) -> LibraryPage {
        let chosen = rows(in: scope)
        func cut<Line>(_ lines: [Line], sort: ((Line) -> String)?, _ item: (Line) -> ResultItem) -> LibraryPage {
            let start = min(max(offset, 0), lines.count)
            let end = min(start + max(limit, 0), lines.count)
            var page = LibraryPage(list: list, items: lines[start..<end].map(item), total: lines.count, offset: start, revision: revision)
            if start == 0, let sort { page.letters = Self.letters(lines.map(sort)) }
            return page
        }
        switch list {
        case .songs:
            let inAlbumOrder = scope.album != nil
            return cut(songs(chosen, inAlbumOrder: inAlbumOrder), sort: inAlbumOrder ? nil : { $0.titleSort }) { ResultItem(librarySong: $0.track) }
        case .albums:
            return cut(albums(chosen), sort: { $0.sort }) { album in
                var part = scope
                part.artist = album.owner
                part.album = album.name
                return ResultItem(libraryPart: "album", title: album.name, artist: album.owner, trackCount: album.tracks, year: album.year, scope: part)
            }
        case .artists:
            let groups = groups(chosen, key: { $0.ownerKey }, name: { $0.owner }, sort: { $0.ownerSort }, keepsUnnamed: true)
            return cut(groups, sort: { $0.sort }) { artist in
                var part = scope
                part.artist = artist.name
                return ResultItem(libraryPart: "artist", title: artist.name, trackCount: artist.tracks, albumCount: artist.albums.count, scope: part)
            }
        case .genres:
            let groups = groups(chosen, key: { $0.genreKey }, name: { $0.track.genre }, sort: { $0.track.genre }, keepsUnnamed: false)
            return cut(groups, sort: { $0.sort }) { genre in
                var part = scope
                part.genre = genre.name
                return ResultItem(libraryPart: "genre", title: genre.name, trackCount: genre.tracks, albumCount: genre.albums.count, scope: part)
            }
        case .composers:
            let groups = groups(chosen, key: { $0.composerKey }, name: { $0.track.composer }, sort: { Self.sortWords($0.track.composer) }, keepsUnnamed: false)
            return cut(groups, sort: { $0.sort }) { composer in
                var part = scope
                part.composer = composer.name
                return ResultItem(libraryPart: "composer", title: composer.name, trackCount: composer.tracks, albumCount: composer.albums.count, scope: part)
            }
        }
    }

    /// The mark a line stands under, by the words it is put in order by: their first letter as A to
    /// Z, with case and accents set aside, and "#" for a digit, a sign or no name at all.
    static func mark(for sort: String) -> String {
        let trimmed = sort.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "#" }
        let plain = String(first).folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX")).uppercased()
        let letters: ClosedRange<Unicode.Scalar> = "A"..."Z"
        if let scalar = plain.unicodeScalars.first, letters.contains(scalar) { return String(Character(scalar)) }
        // Folding takes the accent from É, and not the stroke from Ł. What it leaves stands under the
        // letter it is put in order among: Ł under L, and Æ under A. A digit and a sign come before A,
        // and what comes after every name with a Z, as Þ does, has no letter of these.
        let name = String(first)
        guard inOrder(name, "A") != true, inOrder(name, "Zz") == true else { return "#" }
        return alphabet.last { inOrder(name, $0) != true } ?? "#"
    }

    private static let alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ".map(String.init)

    /// Where each mark first comes in a list given by its lines' sort words, in the list's order.
    static func letters(_ sorts: [String]) -> [LetterPlace] {
        var seen: Set<String> = []
        var places: [LetterPlace] = []
        for (offset, sort) in sorts.enumerated() {
            let mark = mark(for: sort)
            if seen.insert(mark).inserted { places.append(LetterPlace(letter: mark, offset: offset)) }
        }
        return places
    }

    /// The songs, the albums or the artists of the library that `text` finds, in the list's own order
    /// and with the references the list gives. Music is not asked.
    ///
    /// Each word of `text` has to be there, as a word of the name or as a part of one, and in any order.
    /// An album or an artist is found by its name. A song is found by all that names it, as Music finds
    /// one: its title, its artist, its album, the album's artist, its composer and its genre, and the
    /// next word may be in another of them. The songs that have every word in the title come first.
    public func search(_ list: LibraryList, matching text: String, limit: Int) -> [ResultItem] {
        let wanted = Self.words(text)
        guard !wanted.isEmpty else { return [] }
        func has(_ name: String) -> Bool { wanted.allSatisfy { name.contains($0) } }
        guard list == .songs else {
            return Array(page(list, offset: 0, limit: rows.count).items.filter { has(Self.searched([$0.title])) }.prefix(max(limit, 0)))
        }
        // Only what is found is put in order: a library may have many thousand songs.
        let found = rows.filter { has($0.names) }
        let byTitle = found.filter { has($0.title) }, byMore = found.filter { !has($0.title) }
        return (songs(byTitle, inAlbumOrder: false) + songs(byMore, inAlbumOrder: false)).prefix(max(limit, 0)).map { row in
            let track = row.track
            return ResultItem(libraryTrack: LibraryEntry(
                persistentID: track.persistentID, title: track.title, artist: track.artist, album: track.album, duration: track.duration,
                passedOver: track.passedOver
            ))
        }
    }

    private func rows(in scope: LibraryScope) -> [Row] {
        guard !scope.isEmpty else { return rows }
        let artist = scope.artist.map(Self.key), album = scope.album.map(Self.key)
        let genre = scope.genre.map(Self.key), composer = scope.composer.map(Self.key)
        return rows.filter { row in
            (artist == nil || row.ownerKey == artist) && (album == nil || row.albumKey == album)
                && (genre == nil || row.genreKey == genre) && (composer == nil || row.composerKey == composer)
        }
    }

    private func songs(_ rows: [Row], inAlbumOrder: Bool) -> [Row] {
        if inAlbumOrder {
            func place(_ row: Row) -> (Int, Int) {
                (max(row.track.discNumber, 1), row.track.trackNumber > 0 ? row.track.trackNumber : Int.max)
            }
            return rows.sorted { first, second in
                if place(first) != place(second) { return place(first) < place(second) }
                return Self.before([(first.titleSort, second.titleSort), (first.track.persistentID, second.track.persistentID)])
            }
        }
        return rows.sorted { first, second in
            Self.before([
                (first.titleSort, second.titleSort), (first.ownerSort, second.ownerSort), (first.albumSort, second.albumSort),
                (first.track.persistentID, second.track.persistentID)
            ])
        }
    }

    private struct Group {
        var name: String
        var sort: String
        var tracks = 0
        /// The albums the tracks are from, each by its artist and its title.
        var albums: Set<String> = []
    }

    /// The rows gathered by `key`, in order. Rows with no name are one group when `keepsUnnamed`,
    /// and otherwise are left out.
    private func groups(
        _ rows: [Row], key: (Row) -> String, name: (Row) -> String, sort: (Row) -> String, keepsUnnamed: Bool
    ) -> [Group] {
        var places: [String: Int] = [:]
        var found: [Group] = []
        for row in rows {
            let key = key(row)
            guard keepsUnnamed || !key.isEmpty else { continue }
            let place: Int
            if let known = places[key] {
                place = known
            } else {
                place = found.count
                places[key] = place
                found.append(Group(name: key.isEmpty ? "" : name(row), sort: key.isEmpty ? "" : sort(row)))
            }
            found[place].tracks += 1
            found[place].albums.insert(row.ownerKey + "\u{1F}" + row.albumKey)
        }
        return found.sorted { Self.before([($0.sort, $1.sort), ($0.name, $1.name)]) }
    }

    private struct Album {
        var name: String
        var sort: String
        var owner: String
        var ownerSort: String
        var tracks = 0
        /// The latest year any of its tracks has. Nil when none has one.
        var year: Int?
    }

    private func albums(_ rows: [Row]) -> [Album] {
        var places: [String: Int] = [:]
        var found: [Album] = []
        for row in rows {
            let key = row.ownerKey + "\u{1F}" + row.albumKey
            let place: Int
            if let known = places[key] {
                place = known
            } else {
                place = found.count
                places[key] = place
                found.append(Album(
                    name: row.albumKey.isEmpty ? "" : row.track.album, sort: row.albumKey.isEmpty ? "" : row.albumSort,
                    owner: row.ownerKey.isEmpty ? "" : row.owner, ownerSort: row.ownerKey.isEmpty ? "" : row.ownerSort
                ))
            }
            found[place].tracks += 1
            if row.track.year > 0 { found[place].year = max(found[place].year ?? 0, row.track.year) }
        }
        return found.sorted { Self.before([($0.sort, $1.sort), ($0.ownerSort, $1.ownerSort), ($0.name, $1.name), ($0.owner, $1.owner)]) }
    }
}
