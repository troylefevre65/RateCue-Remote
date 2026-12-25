// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// One track of Apple Music's catalog, as Apple's public search service describes it.
public struct CatalogTrack: Codable, Equatable, Sendable {
    public let trackID: Int
    public let albumID: Int
    public let title: String
    public let artist: String
    public let album: String
    public let discNumber: Int
    public let trackNumber: Int
    /// In seconds. Nil when the service gave none.
    public let duration: Double?
    /// False for a track the service says cannot be streamed from Apple Music.
    public let streamable: Bool
    public let artworkURL: String?

    public init(
        trackID: Int, albumID: Int, title: String, artist: String, album: String, discNumber: Int = 1,
        trackNumber: Int, duration: Double? = nil, streamable: Bool = true, artworkURL: String? = nil
    ) {
        self.trackID = trackID
        self.albumID = albumID
        self.title = title
        self.artist = artist
        self.album = album
        self.discNumber = discNumber
        self.trackNumber = trackNumber
        self.duration = duration
        self.streamable = streamable
        self.artworkURL = artworkURL
    }
}

/// An album of the catalog with its tracks in playing order: by disc, then by track number.
public struct CatalogAlbum: Codable, Equatable, Sendable {
    public let albumID: Int
    public let title: String
    public let artist: String
    public let tracks: [CatalogTrack]

    public init(albumID: Int, title: String, artist: String, tracks: [CatalogTrack]) {
        self.albumID = albumID
        self.title = title
        self.artist = artist
        self.tracks = tracks.sorted { ($0.discNumber, $0.trackNumber) < ($1.discNumber, $1.trackNumber) }
    }

    /// How many tracks come before this one, which is how many skips reach it from the album's start.
    public func position(ofTrack trackID: Int) -> Int? {
        tracks.firstIndex { $0.trackID == trackID }
    }
}

/// An album as a search answer lists it, without its tracks.
public struct CatalogAlbumSummary: Codable, Equatable, Sendable {
    public let albumID: Int
    public let title: String
    public let artist: String
    public let trackCount: Int?
    /// The address the search service gives for the album's cover. Nil when it gave none.
    public let artworkURL: String?

    public init(albumID: Int, title: String, artist: String, trackCount: Int? = nil, artworkURL: String? = nil) {
        self.albumID = albumID
        self.title = title
        self.artist = artist
        self.trackCount = trackCount
        self.artworkURL = artworkURL
    }
}

/// An artist of the catalog, as a search answer lists one.
public struct CatalogArtistSummary: Codable, Equatable, Sendable {
    public let artistID: Int
    public let name: String
    /// The artist's main genre, in the service's words. Nil when it gave none.
    public let genre: String?

    public init(artistID: Int, name: String, genre: String? = nil) {
        self.artistID = artistID
        self.name = name
        self.genre = genre
    }
}

/// An artist of the catalog with its albums, in the order the service gave them.
public struct CatalogArtistAlbums: Codable, Equatable, Sendable {
    public let artistID: Int
    public let name: String
    public let albums: [CatalogAlbumSummary]

    public init(artistID: Int, name: String, albums: [CatalogAlbumSummary]) {
        self.artistID = artistID
        self.name = name
        self.albums = albums
    }
}

/// The name a handset asks for the cover of an album of the catalog by: one name for the album and
/// for each of its tracks, so that a list of an album's tracks asks for one picture.
public enum CoverName {
    static let prefix = "cover-"

    public static func name(albumID: Int) -> String { prefix + String(albumID) }

    /// The album a name is for, or nil when it is no such name.
    public static func albumID(inRef ref: String) -> Int? {
        guard ref.hasPrefix(prefix), let albumID = Int(ref.dropFirst(prefix.count)), albumID > 0, String(albumID) == ref.dropFirst(prefix.count) else { return nil }
        return albumID
    }
}

/// Reads the answers of Apple's public search service (`itunes.apple.com/search` and `/lookup`).
/// It takes only what it recognizes: a result that is not a song, or that lacks an identifier or a
/// name, is left out.
public enum CatalogParser {
    public enum Failure: Error, Equatable {
        case notAnAnswer
        case noAlbum
        case noArtist
    }

    public static func tracks(fromSearch data: Data) throws -> [CatalogTrack] {
        try results(in: data).compactMap(track)
    }

    public static func albums(fromSearch data: Data) throws -> [CatalogAlbumSummary] {
        try results(in: data).compactMap { item in
            guard item["wrapperType"] as? String == "collection", let albumID = item["collectionId"] as? Int,
                  let title = item["collectionName"] as? String else { return nil }
            return CatalogAlbumSummary(
                albumID: albumID, title: title, artist: item["artistName"] as? String ?? "",
                trackCount: item["trackCount"] as? Int, artworkURL: item["artworkUrl100"] as? String
            )
        }
    }

    public static func artists(fromSearch data: Data) throws -> [CatalogArtistSummary] {
        try results(in: data).compactMap { item in
            guard item["wrapperType"] as? String == "artist", let artistID = item["artistId"] as? Int,
                  let name = item["artistName"] as? String else { return nil }
            return CatalogArtistSummary(artistID: artistID, name: name, genre: item["primaryGenreName"] as? String)
        }
    }

    /// An artist's albums, from a lookup of the artist's number that asks for albums: the artist
    /// comes first in the answer and the albums after it.
    public static func albums(fromArtistLookup data: Data) throws -> CatalogArtistAlbums {
        let all = try results(in: data)
        guard let artist = all.first(where: { $0["wrapperType"] as? String == "artist" }),
              let artistID = artist["artistId"] as? Int, let name = artist["artistName"] as? String else { throw Failure.noArtist }
        return CatalogArtistAlbums(artistID: artistID, name: name, albums: try albums(fromSearch: data))
    }

    public static func album(fromLookup data: Data) throws -> CatalogAlbum {
        let all = try results(in: data)
        guard let collection = all.first(where: { $0["wrapperType"] as? String == "collection" }),
              let albumID = collection["collectionId"] as? Int,
              let title = collection["collectionName"] as? String else { throw Failure.noAlbum }
        return CatalogAlbum(
            albumID: albumID, title: title, artist: collection["artistName"] as? String ?? "",
            tracks: all.compactMap(track).filter { $0.albumID == albumID }
        )
    }

    private static func results(in data: Data) throws -> [[String: Any]] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { throw Failure.notAnAnswer }
        return results
    }

    private static func track(_ item: [String: Any]) -> CatalogTrack? {
        guard item["wrapperType"] as? String == "track", item["kind"] as? String == "song",
              let trackID = item["trackId"] as? Int, let albumID = item["collectionId"] as? Int,
              let title = item["trackName"] as? String, let album = item["collectionName"] as? String,
              let trackNumber = item["trackNumber"] as? Int else { return nil }
        return CatalogTrack(
            trackID: trackID, albumID: albumID, title: title, artist: item["artistName"] as? String ?? "",
            album: album, discNumber: item["discNumber"] as? Int ?? 1, trackNumber: trackNumber,
            duration: (item["trackTimeMillis"] as? Double).map { $0 / 1_000 },
            streamable: item["isStreamable"] as? Bool ?? false, artworkURL: item["artworkUrl100"] as? String
        )
    }
}

/// A link handed to Music with `open location`. It is always a `music://` link, built from numbers or
/// from a station's name that `StationID` has passed. Handed an `https://` link, Music takes it for
/// an audio stream and adds it to the library, so there is no way to make one of those here.
public struct MusicLink: Codable, Equatable, Sendable {
    public let text: String

    /// The album's page, with one of its tracks named when `trackID` is given. Music plays the album
    /// from its first track either way. Nil when `country` is not a two-letter store code.
    public static func album(_ albumID: Int, track trackID: Int? = nil, country: String = "us") -> MusicLink? {
        guard albumID > 0, trackID.map({ $0 > 0 }) ?? true, isAStore(country) else { return nil }
        let query = trackID.map { "?i=\($0)" } ?? ""
        return MusicLink(text: "music://music.apple.com/\(country)/album/\(albumID)\(query)")
    }

    /// A station of Apple Music's. Music starts it by the link alone. Nil when `id` is not a
    /// station's or `country` is not a two-letter store code.
    public static func station(_ id: String, country: String = "us") -> MusicLink? {
        guard StationID.isOne(id), isAStore(country) else { return nil }
        return MusicLink(text: "music://music.apple.com/\(country)/station/\(id)")
    }

    private static func isAStore(_ country: String) -> Bool {
        country.count == 2 && country.unicodeScalars.allSatisfy { ("a"..."z").contains($0) }
    }
}
