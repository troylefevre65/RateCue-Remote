// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// Gets the cover of an album of Apple Music's catalog from Apple's image host.
///
/// Music's scripting cannot be relied on for the picture of a catalog track. On Dec 24, 2026 a
/// track put after the playing one came to play with the cover of the track that had been playing
/// when it was put next, at the Hi-Fi Mac and again at the development Mac, and Music then gave
/// that same wrong cover for the track each time it played. Music marks nothing about such a
/// picture. Apple's public search service gives the address of each album's cover on Apple's image
/// host, and the owner said that day that the helper may fetch it there.
public protocol CoverFetching: Sendable {
    /// The picture at `address`, which is one of the search service's cover addresses, at about
    /// `side` pixels. It throws when the address is not one of Apple's, or the picture did not come.
    func cover(at address: String, side: Int) throws -> Data
}

public enum CoverAddress {
    public enum Failure: Error, Equatable {
        case notApples
        case noAnswer(String)
        case status(Int)
        case notAPicture
    }

    /// The sizes a cover is fetched at, in pixels across. The host gives any size. With three of
    /// them, a phone and a tablet that ask for sizes of their own are mostly served by one.
    static let sizes = [300, 600, Wire.pictureSizes.upperBound]

    /// The size a cover is fetched at for a picture of `side` pixels: the smallest that will do.
    public static func pixels(for side: Int) -> Int {
        sizes.first { $0 >= side } ?? Wire.pictureSizes.upperBound
    }

    /// The address of the same cover at the size that suits `side` pixels. Nil for an address that
    /// is not a cover on Apple's image host, so that nothing a search answer holds can send the
    /// helper anywhere else.
    public static func sized(_ address: String, side: Int) -> URL? {
        guard let url = URL(string: address), url.scheme == "https", let host = url.host?.lowercased(),
              host.hasSuffix(".mzstatic.com"), url.query == nil, url.fragment == nil, url.user == nil else { return nil }
        // The last part of the path names the size, as in ".../cover.jpg/100x100bb.jpg".
        guard url.lastPathComponent.range(of: #"^[0-9]{2,4}x[0-9]{2,4}[a-z]{0,4}\.(jpg|png)$"#, options: .regularExpression) != nil,
              url.pathComponents.count >= 4 else { return nil }
        let pixels = pixels(for: side)
        return url.deletingLastPathComponent().appendingPathComponent("\(pixels)x\(pixels)bb.jpg")
    }
}

/// Asks Apple's image host, with no cookie, no account and no identifier. What goes is the
/// address of the cover, and so which album's cover is wanted.
public struct AppleCoverFetcher: CoverFetching {
    /// The most a cover may weigh. Of thirteen covers the heaviest was 205 KB at 600 pixels and 665
    /// at 1200.
    static let mostBytes = 4 * 1_024 * 1_024

    public init() {}

    public func cover(at address: String, side: Int) throws -> Data {
        guard let url = CoverAddress.sized(address, side: side) else { throw CoverAddress.Failure.notApples }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 12
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        final class Box: @unchecked Sendable {
            var result: Result<Data, CoverAddress.Failure> = .failure(.noAnswer("no reply"))
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        session.dataTask(with: url) { data, response, error in
            if let error {
                box.result = .failure(.noAnswer(error.localizedDescription))
            } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                box.result = .failure(.status(http.statusCode))
            } else if let data, !data.isEmpty, data.count <= Self.mostBytes,
                      (response?.mimeType ?? "").hasPrefix("image/") {
                box.result = .success(data)
            } else {
                box.result = .failure(.notAPicture)
            }
            done.signal()
        }.resume()
        done.wait()
        return try box.result.get()
    }
}

/// The covers the helper knows the addresses of: for each track of an album it has looked up, by
/// the track's title and its album's. It is what tells the helper that the playing track is one
/// whose cover Apple's search service named.
public struct KnownCovers: Sendable {
    /// How many tracks are kept. An album has 200 at most.
    static let most = 4_000
    private var addresses: [String: (cover: String, albumID: Int)] = [:]
    private var order: [String] = []
    /// The same addresses by the album's number, for the covers a list asks for.
    private var albumAddresses: [Int: String] = [:]
    private var albumOrder: [Int] = []
    /// The addresses of the covers found for lines of Up Next, by the name made of the artist and the
    /// album, and whether the artist has no other album of that name.
    private var named: [String: (address: String, isTheOnlyOne: Bool)] = [:]
    private var namedOrder: [String] = []

    public init() {}

    public static func key(title: String, album: String) -> String {
        Titles.normalized(title) + "\u{1F}" + Titles.normalized(album)
    }

    /// Remembers the cover of an album by the album's number, from any answer that names it.
    public mutating func remember(albumID: Int, address: String?) {
        guard let address, CoverAddress.sized(address, side: 600) != nil else { return }
        if albumAddresses[albumID] == nil { albumOrder.append(albumID) }
        albumAddresses[albumID] = address
        while albumOrder.count > Self.most { albumAddresses[albumOrder.removeFirst()] = nil }
    }

    /// The address of an album's cover by the album's number, or nil when no answer named it.
    public func address(albumID: Int) -> String? { albumAddresses[albumID] }

    public mutating func remember(_ album: CatalogAlbum) {
        for track in album.tracks {
            remember(albumID: track.albumID, address: track.artworkURL)
            guard let address = track.artworkURL, CoverAddress.sized(address, side: 600) != nil else { continue }
            let key = Self.key(title: track.title, album: track.album)
            if addresses[key] == nil { order.append(key) }
            addresses[key] = (address, track.albumID)
        }
        while order.count > Self.most { addresses[order.removeFirst()] = nil }
    }

    /// Remembers the cover of one track by the words Music has for it, and of its album by the
    /// album's number: a track that was found for its words while it played.
    public mutating func remember(title: String, album: String, albumID: Int, address: String) {
        guard CoverAddress.sized(address, side: 600) != nil else { return }
        remember(albumID: albumID, address: address)
        let key = Self.key(title: title, album: album)
        if addresses[key] == nil { order.append(key) }
        addresses[key] = (address, albumID)
        while order.count > Self.most { addresses[order.removeFirst()] = nil }
    }

    /// Remembers the cover found for the lines of Up Next with this name made of words. False for an
    /// address that is not of a cover of Apple's, of which nothing is remembered.
    public mutating func remember(named name: String, address: String, isTheOnlyOne: Bool) -> Bool {
        guard CoverAddress.sized(address, side: 600) != nil else { return false }
        if named[name] == nil { namedOrder.append(name) }
        named[name] = (address, isTheOnlyOne)
        while namedOrder.count > Self.most { named[namedOrder.removeFirst()] = nil }
        return true
    }

    /// The address of the cover for the lines of that name, or nil when none was found.
    public func address(named name: String) -> String? { named[name]?.address }

    /// The same, where the artist has no other album of that name. For the playing track, which is
    /// asked for by its title as well where the artist has two.
    public func addressOfTheOnlyOne(named name: String) -> String? {
        named[name].flatMap { $0.isTheOnlyOne ? $0.address : nil }
    }

    /// The address of the cover for a track Music names so, or nil when the helper has looked up
    /// no album with such a track.
    public func address(title: String, album: String) -> String? {
        addresses[Self.key(title: title, album: album)]?.cover
    }

    /// The album such a track is on, by the album's number, whose cover is the track's. Nil as above.
    public func albumID(title: String, album: String) -> Int? {
        addresses[Self.key(title: title, album: album)]?.albumID
    }
}
