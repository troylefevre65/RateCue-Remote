// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// What the helper asks of the catalog. The tests answer it from records.
public protocol CatalogSearching {
    func songs(matching text: String, limit: Int) throws -> [CatalogTrack]
    func albums(matching text: String, limit: Int) throws -> [CatalogAlbumSummary]
    /// Given up as soon as `wanted` says no.
    func album(_ albumID: Int, while wanted: () -> Bool) throws -> CatalogAlbum
    /// These albums without their tracks, in one question. One the catalog does not have is left out.
    func albums(numbered albumIDs: [Int]) throws -> [CatalogAlbumSummary]
    /// Given up as soon as `wanted` says no, as the three below are.
    func artists(matching text: String, limit: Int, while wanted: () -> Bool) throws -> [CatalogArtistSummary]
    func albums(ofArtist artistID: Int) throws -> CatalogArtistAlbums
    /// The songs in the list of each of these artists, up to `limit` of each. This and the two after
    /// it are one question each.
    func songs(ofArtists artistIDs: [Int], limit: Int, while wanted: () -> Bool) throws -> [Int: [CatalogTrack]]
    /// The albums in the list of each of these artists.
    func albums(ofArtists artistIDs: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]]
    /// The songs of these albums.
    func songs(ofAlbums albumIDs: [Int], while wanted: () -> Bool) throws -> [CatalogTrack]
}

extension CatalogSearching {
    public func album(_ albumID: Int) throws -> CatalogAlbum { try album(albumID) { true } }
    public func artists(matching text: String, limit: Int) throws -> [CatalogArtistSummary] { try artists(matching: text, limit: limit) { true } }
}

/// Apple's public search service, `itunes.apple.com`. It needs no key and no account. A request
/// carries the search text or an album's identifier, and the store's country. It carries no cookie
/// and no identifier, and nothing is kept between requests. It names the helper as a program, and
/// nothing of the Mac: `Outside` has what every request leaves out.
public struct SearchService: CatalogSearching {
    public enum Failure: Error, Equatable, CustomStringConvertible {
        case badCountry
        case noAnswer(String)
        case status(Int)
        case givenUp

        public var description: String {
            switch self {
            case .badCountry: "The store's country must be a two-letter code."
            case let .noAnswer(reason): "Apple's search service did not answer: \(reason)"
            case let .status(code): "Apple's search service answered with status \(code)."
            case .givenUp: "Apple's search service was not waited for any longer."
            }
        }
    }

    public let country: String

    public init(country: String = "us") throws {
        guard country.count == 2, country.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) }) else {
            throw Failure.badCountry
        }
        self.country = country
    }

    public func songs(matching text: String, limit: Int = 25) throws -> [CatalogTrack] {
        try CatalogParser.tracks(fromSearch: fetch("search", [
            URLQueryItem(name: "term", value: text), URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"), URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50))),
            URLQueryItem(name: "country", value: country)
        ]))
    }

    public func albums(matching text: String, limit: Int = 25) throws -> [CatalogAlbumSummary] {
        try CatalogParser.albums(fromSearch: fetch("search", [
            URLQueryItem(name: "term", value: text), URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "album"), URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50))),
            URLQueryItem(name: "country", value: country)
        ]))
    }

    public func artists(matching text: String, limit: Int, while wanted: () -> Bool) throws -> [CatalogArtistSummary] {
        try CatalogParser.artists(fromSearch: fetch("search", [
            URLQueryItem(name: "term", value: text), URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "musicArtist"), URLQueryItem(name: "limit", value: String(min(max(limit, 1), 50))),
            URLQueryItem(name: "country", value: country)
        ], while: wanted))
    }

    public func albums(ofArtist artistID: Int) throws -> CatalogArtistAlbums {
        try CatalogParser.albums(fromArtistLookup: fetch("lookup", [
            URLQueryItem(name: "id", value: String(artistID)), URLQueryItem(name: "entity", value: "album"),
            URLQueryItem(name: "limit", value: "200"), URLQueryItem(name: "country", value: country)
        ]))
    }

    public func album(_ albumID: Int, while wanted: () -> Bool) throws -> CatalogAlbum {
        try CatalogParser.album(fromLookup: fetch("lookup", [
            URLQueryItem(name: "id", value: String(albumID)), URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "200"), URLQueryItem(name: "country", value: country)
        ], while: wanted))
    }

    public func albums(numbered albumIDs: [Int]) throws -> [CatalogAlbumSummary] {
        try CatalogParser.albums(fromSearch: fetch("lookup", [
            URLQueryItem(name: "id", value: albumIDs.map(String.init).joined(separator: ",")), URLQueryItem(name: "country", value: country)
        ]))
    }

    public func songs(ofArtists artistIDs: [Int], limit: Int, while wanted: () -> Bool) throws -> [Int: [CatalogTrack]] {
        try CatalogParser.songs(fromArtistsLookup: lookup(artistIDs, for: "song", limit: limit, while: wanted))
    }

    public func albums(ofArtists artistIDs: [Int], while wanted: () -> Bool) throws -> [Int: [CatalogAlbumSummary]] {
        try CatalogParser.albums(fromArtistsLookup: lookup(artistIDs, for: "album", limit: 200, while: wanted))
    }

    public func songs(ofAlbums albumIDs: [Int], while wanted: () -> Bool) throws -> [CatalogTrack] {
        try CatalogParser.tracks(fromSearch: lookup(albumIDs, for: "song", limit: 200, while: wanted))
    }

    private func lookup(_ numbers: [Int], for entity: String, limit: Int, while wanted: () -> Bool) throws -> Data {
        try fetch("lookup", [
            URLQueryItem(name: "id", value: numbers.map(String.init).joined(separator: ",")), URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: String(min(max(limit, 1), 200))), URLQueryItem(name: "country", value: country)
        ], while: wanted)
    }

    /// Asks the service and waits for its answer, for as long as `wanted` says so.
    private func fetch(_ path: String, _ query: [URLQueryItem], while wanted: () -> Bool = { true }) throws -> Data {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/" + path
        components.queryItems = query
        guard let url = components.url else { throw Failure.noAnswer("the request could not be formed") }
        return try Self.overTheNetwork(url, while: wanted)
    }

    /// One request to Apple's search service, as the helper sends it.
    public static func overTheNetwork(_ url: URL, while wanted: () -> Bool = { true }) throws -> Data {
        let session = URLSession(configuration: Outside.keepingNothing(request: 15))
        defer { session.invalidateAndCancel() }

        // `remotectl` runs one request at a time and waits for it.
        final class Box: @unchecked Sendable {
            var result: Result<Data, Failure> = .failure(.noAnswer("no reply"))
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        session.dataTask(with: Outside.request(url)) { data, response, error in
            if let error {
                box.result = .failure(.noAnswer(error.localizedDescription))
            } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                box.result = .failure(.status(http.statusCode))
            } else if let data {
                box.result = .success(data)
            }
            done.signal()
        }.resume()
        while done.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            guard wanted() else { throw Failure.givenUp }
        }
        return try box.result.get()
    }
}
