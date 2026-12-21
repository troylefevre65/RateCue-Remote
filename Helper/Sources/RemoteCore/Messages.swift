// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The protocol's version, and how a connection names it: as a WebSocket subprotocol.
public enum Wire {
    public static let version = 0
    public static let subprotocol = "ratecue-remote.v0"
    /// The longest message the helper reads from a handset, in bytes.
    public static let longestRequest = 16 * 1_024
}

public enum ErrorCode: String, Codable, Equatable, Sendable, CaseIterable {
    case unauthorized, unsupportedProtocol, badRequest
    case musicNotRunning, musicRefused, musicTimeout, musicVolumeZero, musicNotResponding
    case searchUnavailable, searchLimited, notStreamable
    case wrongTrack, playFailed, replaced, volumeLocked
    case tooManyHandsets
}

/// A failure as the handset is told of it: a code from the protocol and words for the screen.
public struct RemoteError: Error, Equatable, Sendable {
    public let code: ErrorCode
    public let message: String
    /// With `searchLimited`: how many seconds to wait.
    public var retryAfter: Int?

    public init(_ code: ErrorCode, _ message: String, retryAfter: Int? = nil) {
        self.code = code
        self.message = message
        self.retryAfter = retryAfter
    }

    /// What a failure of Music's scripting interface is called on the wire.
    public init(_ error: MusicError) {
        switch error {
        case .notRunning: self.init(.musicNotRunning, "Music is not open on the Mac.")
        case .notAllowed: self.init(.musicRefused, "macOS has not let the helper control Music. Allow it under Privacy & Security, Automation.")
        case .timedOut: self.init(.musicTimeout, "Music did not answer in time.")
        case .failed, .unreadableReply: self.init(.playFailed, "Music answered in a way the helper could not use: \(error)")
        }
    }
}

/// What the helper made to stand for something that can be played. A handset hands one back
/// unchanged, and the helper checks it again when it comes back.
public enum ItemReference: Equatable, Sendable {
    case catalog(albumID: Int, trackID: Int?)
    case library(persistentID: String)
    case playlist(persistentID: String)

    public var json: [String: Any] {
        switch self {
        case let .catalog(albumID, trackID):
            var fields: [String: Any] = ["source": "catalog", "albumId": albumID]
            if let trackID { fields["trackId"] = trackID }
            return fields
        case let .library(persistentID): return ["source": "library", "libraryId": persistentID]
        case let .playlist(persistentID): return ["source": "playlist", "playlistId": persistentID]
        }
    }

    public init?(json: Any?) {
        guard let fields = json as? [String: Any], let source = fields["source"] as? String else { return nil }
        switch source {
        case "catalog":
            guard let albumID = Messages.integer(fields["albumId"]), albumID > 0 else { return nil }
            let trackID = Messages.integer(fields["trackId"])
            if fields["trackId"] != nil, (trackID ?? 0) <= 0 { return nil }
            self = .catalog(albumID: albumID, trackID: trackID)
        case "library":
            guard let id = fields["libraryId"] as? String, LibraryEntry.isPersistentID(id) else { return nil }
            self = .library(persistentID: id)
        case "playlist":
            guard let id = fields["playlistId"] as? String, LibraryEntry.isPersistentID(id) else { return nil }
            self = .playlist(persistentID: id)
        default: return nil
        }
    }
}

public enum TransportAction: Equatable, Sendable {
    case play, pause, playpause, next, back, previous
    case seek(Double)
}

public enum SearchScope: String, Equatable, Sendable { case catalog, library }
public enum SearchKind: String, Equatable, Sendable { case songs, albums }

public enum Request: Equatable, Sendable {
    /// From a handset that is not paired yet: the secret from the QR code or the typed code, and the
    /// name to list the handset under.
    case pair(offered: String, name: String)
    case hello(token: String, version: Int, app: String)
    case state
    case transport(TransportAction)
    case search(text: String, scope: SearchScope, kind: SearchKind, limit: Int)
    case album(ItemReference)
    case playlists
    case play(ItemReference)
    case artwork(ref: String, size: Int)
    case musicVolume(Int)

    // From the helper's own Mac only: what the person at the Mac does.
    case openPairing
    case pairingState
    case handsets
    case forget(handset: String)

    /// True for the requests only the helper's own Mac may send.
    public var isForTheMacOnly: Bool {
        switch self {
        case .openPairing, .pairingState, .handsets, .forget: true
        default: false
        }
    }
}

/// One line of a search answer, an album's track list or the playlists: what the handset shows, and
/// the reference that plays it.
public struct ResultItem: Equatable, Sendable {
    public var kind: String
    public var title: String
    public var artist = ""
    public var album: String?
    public var trackNumber: Int?
    public var discNumber: Int?
    public var trackCount: Int?
    public var duration: Double?
    public var streamable = true
    public var item: ItemReference

    public init(track: CatalogTrack) {
        kind = "song"
        title = track.title
        artist = track.artist
        album = track.album
        trackNumber = track.trackNumber
        discNumber = track.discNumber
        duration = track.duration
        streamable = track.streamable
        item = .catalog(albumID: track.albumID, trackID: track.trackID)
    }

    public init(album: CatalogAlbumSummary) {
        kind = "album"
        title = album.title
        artist = album.artist
        trackCount = album.trackCount
        item = .catalog(albumID: album.albumID, trackID: nil)
    }

    public init(libraryTrack: LibraryEntry) {
        kind = "song"
        title = libraryTrack.title
        artist = libraryTrack.artist
        album = libraryTrack.album
        duration = libraryTrack.duration
        item = .library(persistentID: libraryTrack.persistentID)
    }

    public init(playlist: LibraryEntry) {
        kind = "playlist"
        title = playlist.title
        trackCount = playlist.trackCount
        item = .playlist(persistentID: playlist.persistentID)
    }

    public var json: [String: Any] {
        var fields: [String: Any] = ["kind": kind, "title": title, "artist": artist, "item": item.json]
        if let album { fields["album"] = album }
        if let trackNumber { fields["trackNumber"] = trackNumber }
        if let discNumber { fields["discNumber"] = discNumber }
        if let trackCount { fields["trackCount"] = trackCount }
        if let duration { fields["duration"] = duration }
        if !streamable { fields["streamable"] = false }
        return fields
    }
}

/// Reads requests and writes replies and events, as JSON text.
public enum Messages {
    /// A request that could not be read. `id` is there when that much could be, so that the handset
    /// gets its answer.
    public struct Unreadable: Error, Equatable {
        public let id: Int?
        public let error: RemoteError
    }

    public static func decode(_ text: String) -> Result<(id: Int, request: Request), Unreadable> {
        guard text.utf8.count <= Wire.longestRequest,
              let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
            return .failure(Unreadable(id: nil, error: RemoteError(.badRequest, "The message is not a JSON object.")))
        }
        guard let id = integer(fields["id"]) else {
            return .failure(Unreadable(id: nil, error: RemoteError(.badRequest, "The request has no id.")))
        }
        func bad(_ message: String) -> Result<(id: Int, request: Request), Unreadable> {
            .failure(Unreadable(id: id, error: RemoteError(.badRequest, message)))
        }
        guard let type = fields["type"] as? String else { return bad("The request has no type.") }
        switch type {
        case "pair":
            let offered = (fields["secret"] as? String) ?? (fields["code"] as? String) ?? ""
            guard PairingWindow.isSecret(offered) || PairingWindow.isCode(offered) else { return bad("pair needs a secret or a code.") }
            return .success((id, .pair(offered: offered, name: String((fields["name"] as? String ?? "").prefix(60)))))
        case "pairingOpen": return .success((id, .openPairing))
        case "pairingState": return .success((id, .pairingState))
        case "handsets": return .success((id, .handsets))
        case "forget":
            guard let handset = fields["handset"] as? String, handset.count == 8,
                  handset.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
                return bad("forget needs a handset's identifier.")
            }
            return .success((id, .forget(handset: handset)))
        case "hello":
            guard let token = fields["token"] as? String, let version = integer(fields["protocol"]) else {
                return bad("hello needs a token and a protocol.")
            }
            return .success((id, .hello(token: token, version: version, app: fields["app"] as? String ?? "")))
        case "state": return .success((id, .state))
        case "transport":
            switch fields["action"] as? String {
            case "play": return .success((id, .transport(.play)))
            case "pause": return .success((id, .transport(.pause)))
            case "playpause": return .success((id, .transport(.playpause)))
            case "next": return .success((id, .transport(.next)))
            case "back": return .success((id, .transport(.back)))
            case "previous": return .success((id, .transport(.previous)))
            case "seek":
                guard let position = number(fields["position"]), position >= 0, position.isFinite else {
                    return bad("seek needs a position of 0 or more.")
                }
                return .success((id, .transport(.seek(position))))
            default: return bad("transport needs an action it knows.")
            }
        case "search":
            guard let text = fields["text"] as? String,
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.count <= 200 else {
                return bad("search needs some text, of 200 characters at most.")
            }
            guard let scope = SearchScope(rawValue: fields["scope"] as? String ?? "catalog"),
                  let kind = SearchKind(rawValue: fields["kind"] as? String ?? "songs") else {
                return bad("search needs a scope of catalog or library and a kind of songs or albums.")
            }
            if scope == .library, kind == .albums { return bad("The library is searched for songs.") }
            let limit = min(max(integer(fields["limit"]) ?? 25, 1), 50)
            return .success((id, .search(text: text, scope: scope, kind: kind, limit: limit)))
        case "album":
            guard let reference = ItemReference(json: fields["album"]), case .catalog = reference else {
                return bad("album needs the reference of a catalog album.")
            }
            return .success((id, .album(reference)))
        case "playlists": return .success((id, .playlists))
        case "play":
            guard let reference = ItemReference(json: fields["item"]) else { return bad("play needs an item from a result.") }
            return .success((id, .play(reference)))
        case "artwork":
            guard let ref = fields["ref"] as? String, ref.count <= 64 else { return bad("artwork needs a ref.") }
            return .success((id, .artwork(ref: ref, size: min(max(integer(fields["size"]) ?? 600, 32), 600))))
        case "musicVolume":
            guard let percent = integer(fields["percent"]), (0...100).contains(percent) else {
                return bad("musicVolume needs a percent from 0 to 100.")
            }
            return .success((id, .musicVolume(percent)))
        default: return bad("The helper does not know the request \"\(type.prefix(40))\".")
        }
    }

    public static func reply(id: Int, _ fields: [String: Any] = [:]) -> String {
        var message = fields
        message["id"] = id
        message["ok"] = true
        return text(message)
    }

    public static func failure(id: Int?, _ error: RemoteError) -> String {
        var message: [String: Any] = ["ok": false, "error": error.code.rawValue, "message": error.message]
        if let id { message["id"] = id }
        if let retryAfter = error.retryAfter { message["retryAfter"] = retryAfter }
        if error.code == .unsupportedProtocol { message["protocols"] = [Wire.version] }
        return text(message)
    }

    public static func event(_ type: String, _ fields: [String: Any] = [:]) -> String {
        var message = fields
        message["type"] = type
        return text(message)
    }

    /// The `play` event for a stage of the play sequence.
    public static func playEvent(request: Int, stage: PlayStage, reason: RemoteError? = nil, leftOn: TrackInfo? = nil) -> String {
        var fields: [String: Any] = ["request": request]
        switch stage {
        case .opening: fields["stage"] = "opening"
        case .starting: fields["stage"] = "starting"
        case let .skipping(track, of):
            fields["stage"] = "skipping"
            fields["track"] = track
            fields["of"] = of
        case .playing: fields["stage"] = "playing"
        case .failed:
            fields["stage"] = "failed"
            if let reason {
                fields["reason"] = reason.code.rawValue
                fields["message"] = reason.message
            }
            if let leftOn { fields["playingInstead"] = ["title": leftOn.title, "album": leftOn.album] }
        }
        return event("play", fields)
    }

    public static func text(_ message: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: message, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// A whole number from JSON. A fraction, a string and a Boolean are not one.
    static func integer(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite, double == double.rounded(), abs(double) < 1e15 else { return nil }
        return Int(double)
    }

    static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }

    public static func stamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}
