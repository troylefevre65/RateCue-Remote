// SPDX-License-Identifier: GPL-3.0-only

/// What the helper made to stand for something that can be played. A remote hands one back
/// unchanged. It does not build one or read into it.
public struct ItemReference: Hashable, Sendable {
    public let fields: JSONObject

    public init(_ fields: JSONObject) { self.fields = fields }
}

/// What a line of a list is. A kind this build does not know is left out of the list.
public enum EntryKind: String, Sendable { case song, album, playlist, artist, genre, composer }

/// Why Music goes past a track when it plays the list the track is in. A word this build does not
/// know is as none: such a track is shown like any other.
public enum PassedOver: String, Sendable {
    /// The track's tick is off in Music's library. Chosen by itself it is sent to Music like any other.
    case unticked
    /// Music holds the track as a file and has no file for it. The helper sends Music nothing for it,
    /// and says so.
    case noFile
}

/// Which of two editions a song or an album of Apple Music's is, as Apple marks them: the original with explicit
/// words in it, or the clean one that they were taken out of. The two have one name. Most of what Apple Music has
/// is neither, and so is a word this build does not know.
public enum Edition: String, Sendable { case explicit, clean }

/// One line of a search's results, of an album's tracks, of the list of playlists, or of a list of
/// the library, as the helper gives it: what the screen shows, and the reference that is handed back
/// to open it or to play it.
///
/// It carries no format. A format is RateCue's, and RateCue has one for what plays and for nothing
/// else.
public struct Entry: Hashable, Sendable {
    public var kind: EntryKind
    public var title: String
    /// Empty for a playlist.
    public var artist: String
    /// A song's album.
    public var album: String?
    public var trackNumber: Int?
    public var discNumber: Int?
    /// How many tracks an album or a playlist has, or an artist, a genre or a composer of the library.
    public var trackCount: Int?
    /// How many albums the tracks of an artist, a genre or a composer of the library are from.
    public var albumCount: Int?
    /// For an album of the library: the latest year any of its tracks has.
    public var year: Int?
    /// For an artist of Apple Music's catalog: its main genre, where the search service gives one.
    public var genre: String?
    public var duration: Double?
    /// False for what Apple Music does not stream. The helper does not play it.
    public var streamable: Bool
    /// Set for a track of the library or of a playlist that Music goes past when it plays the list.
    public var passedOver: PassedOver?
    /// Set for a song or an album of Apple Music's catalog that Apple marks as one of two editions. An older helper
    /// says it of none.
    public var edition: Edition?
    /// The helper's name for the line's cover, which `artwork` gives by that name. A song and an album
    /// of Apple Music's catalog have one. It is handed back unchanged.
    public var artwork: String?
    /// True for a playlist the listener fills by hand, which a track can be added to. Only those are
    /// offered for it.
    public var takesTracks: Bool
    public var item: ItemReference

    public init(
        kind: EntryKind, title: String, artist: String = "", album: String? = nil, trackNumber: Int? = nil, discNumber: Int? = nil,
        trackCount: Int? = nil, albumCount: Int? = nil, year: Int? = nil, genre: String? = nil, duration: Double? = nil,
        streamable: Bool = true, passedOver: PassedOver? = nil, edition: Edition? = nil, artwork: String? = nil, takesTracks: Bool = false,
        item: ItemReference
    ) {
        self.kind = kind
        self.title = title
        self.artist = artist
        self.album = album
        self.trackNumber = trackNumber
        self.discNumber = discNumber
        self.trackCount = trackCount
        self.albumCount = albumCount
        self.year = year
        self.genre = genre
        self.duration = duration
        self.streamable = streamable
        self.passedOver = passedOver
        self.edition = edition
        self.artwork = artwork
        self.takesTracks = takesTracks
        self.item = item
    }

    /// False for a line a tap would play nothing of: what Apple Music does not stream, a track Music
    /// has no file for, and a playlist the helper counted no tracks in. The helper stops Music before
    /// it plays a choice, so one with nothing in it would leave the listener in silence. A playlist
    /// with no count given is not known to be empty.
    ///
    /// A track that is not ticked is not among them. Music goes past it in a list, and the helper
    /// sends it to Music like any other when it is chosen by itself.
    public var playable: Bool { streamable && passedOver != .noFile && !(kind == .playlist && trackCount == 0) }

    /// True for the line that is the track Music has, by its title, its artist and its album as the
    /// helper gave them. The artist counts because a single has its song's name, and a search shows
    /// several singles of one name. It is a mark on a list and no more: where the two spell a name
    /// differently, the line is not marked.
    public func isPlaying(_ track: RemoteState.Track?) -> Bool {
        guard kind == .song, !title.isEmpty, let track else { return false }
        return title == track.title && artist == track.artist && album ?? "" == track.album
    }

    /// True for a line a tap opens: everything but a song, which a tap plays.
    public var opens: Bool { kind != .song }

    /// True for a line that can be asked to play after the track that plays: a song, and one that can
    /// be played.
    public var canPlayNext: Bool { kind == .song && playable }
}

extension Entry {
    /// Reads one line. Nil for a line with no reference, or of a kind this build does not know.
    init?(_ fields: JSONObject) {
        guard let kind = fields.text("kind").flatMap(EntryKind.init(rawValue:)), let item = fields.part("item") else { return nil }
        func above(_ least: Int, _ key: String) -> Int? { fields.whole(key).flatMap { $0 > least ? $0 : nil } }
        self.init(
            kind: kind,
            title: fields.text("title") ?? "",
            artist: fields.text("artist") ?? "",
            album: fields.text("album")?.nonEmpty,
            trackNumber: above(0, "trackNumber"),
            discNumber: above(0, "discNumber"),
            trackCount: above(-1, "trackCount"),
            albumCount: above(-1, "albumCount"),
            year: above(0, "year"),
            genre: fields.words("genre"),
            duration: fields.number("duration").flatMap { $0 > 0 ? $0 : nil },
            streamable: fields.flag("streamable") ?? true,
            passedOver: fields.text("passedOver").flatMap(PassedOver.init(rawValue:)),
            edition: fields.text("edition").flatMap(Edition.init(rawValue:)),
            artwork: Self.coverName(fields),
            takesTracks: kind == .playlist && fields.flag("takesTracks") == true,
            item: ItemReference(item)
        )
    }

    /// The name of a cover, where one is given that can be handed back: not empty, and not longer than
    /// a name is.
    static func coverName(_ fields: JSONObject) -> String? {
        fields.text("artwork").flatMap { !$0.isBlank && $0.utf16.count <= 200 ? $0 : nil }
    }

    /// Reads a list of lines, leaving out what cannot be read. Nil when there is no list.
    static func list(_ fields: JSONObject, _ key: String) -> [Entry]? {
        fields.list(key)?.compactMap { $0.asObject.flatMap(Entry.init) }
    }
}

/// An album as the helper lists it: its names, the reference that plays it from the top, and its
/// tracks in order. `artwork` is the helper's name for its cover, as a line has one, and so is `edition`.
public struct AlbumListing: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var item: ItemReference
    public var tracks: [Entry]
    public var artwork: String?
    public var edition: Edition?

    /// True when the album has tracks on more than one disc, and a track's number alone does not place
    /// it.
    public var discs: Bool { Set(tracks.compactMap(\.discNumber)).count > 1 }

    init?(_ fields: JSONObject) {
        guard let item = fields.part("item") else { return nil }
        title = fields.text("title") ?? ""
        artist = fields.text("artist") ?? ""
        self.item = ItemReference(item)
        tracks = Entry.list(fields, "tracks") ?? []
        artwork = Entry.coverName(fields)
        edition = fields.text("edition").flatMap(Edition.init(rawValue:))
    }
}

/// An artist of Apple Music's catalog as the reply to `artist` gives it: its name, its reference, and
/// its albums in the order Apple's search service has them, 200 at most. An artist is listed and
/// never played.
public struct ArtistListing: Equatable, Sendable {
    public var title: String
    public var item: ItemReference
    public var albums: [Entry]

    init?(_ fields: JSONObject) {
        guard let item = fields.part("item") else { return nil }
        title = fields.text("title") ?? ""
        self.item = ItemReference(item)
        albums = Entry.list(fields, "albums") ?? []
    }
}

/// Where a letter begins in a list of the library: `offset` lines of the whole list come before the
/// first line under it. The letter is the helper's: A to Z by the words the list is in order by, and
/// `#` for every line that begins with anything else.
public struct Letter: Hashable, Sendable {
    public var letter: String
    public var offset: Int

    public init(_ letter: String, offset: Int) {
        self.letter = letter
        self.offset = offset
    }

    /// No list has more letters than this. What a helper sends beyond it is left out.
    public static let most = 64

    /// Reads the letters of a list's first page. One with no letter or no place is left out, and so is
    /// one that does not come after the one before it: the edge of a list goes downward.
    static func list(_ fields: JSONObject) -> [Letter] {
        var read: [Letter] = []
        for one in fields.list("letters") ?? [] {
            guard let told = one.asObject, let letter = told.words("letter")?.first, let offset = told.whole("offset"), offset >= 0,
                  read.last.map({ offset > $0.offset }) ?? true else { continue }
            read.append(Letter(String(letter), offset: offset))
            if read.count == most { break }
        }
        return read
    }
}

/// Some lines of a list that comes a page at a time: a list of the library, or a playlist's tracks.
///
/// `count` is how many lines the helper sent. It is more than `lines` has when some were of a kind
/// this build does not know, and the page after this one begins after all of them. `revision` is the
/// same for the same library, and a list of the library has one. `letters` comes with the first page
/// of a list of the library.
public struct ListPage: Equatable, Sendable {
    public var lines: [Entry]
    public var count: Int
    public var total: Int
    public var offset: Int
    public var revision: String?
    public var letters: [Letter]

    public init(lines: [Entry], count: Int? = nil, total: Int, offset: Int, revision: String? = nil, letters: [Letter] = []) {
        self.lines = lines
        self.count = count ?? lines.count
        self.total = total
        self.offset = offset
        self.revision = revision
        self.letters = letters
    }

    /// Nil when the answer has no list under `key`.
    init?(_ fields: JSONObject, _ key: String) {
        guard let sent = fields.list(key) else { return nil }
        let offset = fields.whole("offset").flatMap { $0 >= 0 ? $0 : nil } ?? 0
        self.init(
            lines: sent.compactMap { $0.asObject.flatMap(Entry.init) },
            count: sent.count,
            // A helper that does not say how many there are has sent all it has.
            total: fields.whole("total").flatMap { $0 >= 0 ? $0 : nil } ?? offset + sent.count,
            offset: offset,
            revision: fields.text("revision")?.nonEmpty,
            letters: Letter.list(fields)
        )
    }
}

/// The lists the helper makes of the listener's library. Each may be of the whole library or of a
/// part of it.
public enum LibraryList: String, CaseIterable, Sendable { case artists, albums, songs, genres, composers }

/// A page of one list of the library, as the reply to `library` gives it. `list` is nil for a list
/// this build does not know.
public struct LibraryPage: Equatable, Sendable {
    public var list: LibraryList?
    public var page: ListPage

    init?(_ fields: JSONObject) {
        guard let page = ListPage(fields, "items") else { return nil }
        list = fields.text("list").flatMap(LibraryList.init(rawValue:))
        self.page = page
    }
}

/// One of the listener's playlists as the reply to `playlist` gives it: its name, the reference that
/// plays it from its top, and a page of its tracks. Each track's own reference says its place in the
/// playlist. What a choice of one plays is the helper's to say: the playlist goes on after it, and
/// with a helper up to 0.3.11, or where Music does not know the helper as one of its remotes, a track
/// further down plays by itself.
public struct PlaylistListing: Equatable, Sendable {
    public var title: String
    public var item: ItemReference?
    public var page: ListPage

    init?(_ fields: JSONObject) {
        guard let page = ListPage(fields, "tracks") else { return nil }
        title = fields.text("title") ?? ""
        item = fields.part("item").map(ItemReference.init)
        self.page = page
    }
}
