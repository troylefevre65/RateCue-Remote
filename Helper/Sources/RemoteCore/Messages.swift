// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The protocol's version, and how a connection names it: as a WebSocket subprotocol.
public enum Wire {
    public static let version = 0
    public static let subprotocol = "ratecue-remote.v0"
    /// The longest message the helper reads from a handset, in bytes.
    public static let longestRequest = 16 * 1_024
    /// How large a picture a handset can ask for, in pixels on its longer side. A size outside of it
    /// is taken as the nearest within it. The most was 600 until Dec 25, 2026, and a tablet draws the
    /// playing track's cover larger than that.
    public static let pictureSizes = 32...1_200
    /// What a handset is given that names no size.
    public static let usualPicture = 600
}

public enum ErrorCode: String, Codable, Equatable, Sendable, CaseIterable {
    case unauthorized, unsupportedProtocol, badRequest
    case musicNotRunning, musicRefused, musicTimeout, musicVolumeZero, musicNotResponding
    case searchUnavailable, searchLimited, notStreamable
    case wrongTrack, playFailed, replaced, volumeLocked
    /// For a station: Music was handed its link and goes on with the track it was playing. It does so
    /// when that station is on already, so nothing need be wrong, and a handset says it plainly.
    case musicWentOn
    /// For `addToPlaylist`: Music has not added the track to the playlist.
    case notAdded
    /// For `addToPlaylist`: Music was told to add the track, and whether the playlist has it could not be
    /// seen. An app reads the playlist again after it.
    case notConfirmed
    case tooManyHandsets
    /// For `hello`, `pair`, and what is done with the list of remotes at the Mac: the helper could not
    /// read that list, or not write it, and nothing was changed. It is never `unauthorized`, after which an
    /// app takes the remote for removed and stops asking.
    case handsetsUnavailable
    /// For `home`: macOS has not let the helper use Apple Music, and nothing was sent to Apple.
    case homeNotAllowed
    /// For `home`: Apple was asked, or could not be, and there is no Home to give.
    case homeUnavailable
    /// For `updates`: the check for updates is turned off at the Mac, and nothing was asked.
    case updatesOff
    /// For `updates`: the releases could not be looked at.
    case updatesUnavailable
    /// For `upNext`: Music's list of what comes next could not be had.
    case upNextUnavailable
    /// For `upNext`: Music does not know the helper for one of its remotes, and tells the list to
    /// those alone. `musicPairing` is how it comes to know it.
    case musicNotPaired
    /// For `openMusic`: macOS did not open Music.
    case musicNotOpened
    /// For `lyrics`: the request does not say that the service that has them may be asked, and nothing
    /// was sent to it.
    case lyricsNotAllowed
    /// For `lyrics`: the service did not answer, or is to be left alone for a while.
    case lyricsUnavailable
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
        case .trackHasNoFile:
            self.init(.playFailed, "Music has no file for that track, and does not play it. Nothing was sent to Music.")
        case .windowNotAllowed:
            // macOS 27.3 moved where this is given, and the helper's words name both places.
            self.init(.musicRefused, "macOS has not let the helper use Music's window, where a track is put next. It is allowed at the Mac, in Privacy & Security: under System & App Protection Override on macOS 27.3, and under Accessibility before it.")
        case .windowWithheld:
            self.init(.musicRefused, "macOS is keeping the helper from Music's window, where a track is put next. Its question about RateCue Remote Helper and Music may be waiting on the Mac's screen.")
        case let .window(message): self.init(.playFailed, message)
        }
    }

    /// What a remote is told that asked for Music to be opened, when macOS did not open it.
    public static let musicNotOpened = RemoteError(.musicNotOpened, "macOS did not open Music. It has to be opened at the Mac.")

    /// What a remote is told that asked for the lyrics and does not say who may be asked for them.
    public static let lyricsNotAllowed = RemoteError(
        .lyricsNotAllowed, "The lyrics come from a service on the web, and this remote has not said that it may be asked. Nothing was sent to it."
    )
    /// What a remote is told that asked for the lyrics of a track that Music is not on any more.
    public static let lyricsOfAnotherTrack = RemoteError(.wrongTrack, "Music has gone on to another track.")
    /// What a remote is told when the service gave none, with the seconds after which it can be asked again.
    public static func lyricsUnavailable(retryAfter: Int) -> RemoteError {
        RemoteError(.lyricsUnavailable, "The lyrics could not be looked up just now.", retryAfter: retryAfter)
    }
}

/// What the helper made to stand for something that can be played. A handset hands one back
/// unchanged, and the helper checks it again when it comes back.
public enum ItemReference: Equatable, Sendable {
    case catalog(albumID: Int, trackID: Int?)
    case library(persistentID: String)
    case playlist(persistentID: String)
    /// One track of a playlist, with its place in the playlist counted from 1. The playlist is
    /// played from it.
    case playlistTrack(playlistID: String, trackID: String, index: Int)
    /// An artist, an album, a genre or a composer of the library. It is listed, and not played:
    /// Music's scripting plays a track or a playlist, and has no command for any of these.
    case librarySet(LibraryScope)
    /// An artist of Apple Music's catalog. Its albums are listed, and it is not played.
    case catalogArtist(artistID: Int)
    /// A station of Apple Music's, by Apple Music's name for it. It is played, and has nothing to list.
    case station(id: String)

    public var json: [String: Any] {
        switch self {
        case let .catalog(albumID, trackID):
            var fields: [String: Any] = ["source": "catalog", "albumId": albumID]
            if let trackID { fields["trackId"] = trackID }
            return fields
        case let .library(persistentID): return ["source": "library", "libraryId": persistentID]
        case let .playlist(persistentID): return ["source": "playlist", "playlistId": persistentID]
        case let .playlistTrack(playlistID, trackID, index):
            return ["source": "playlistTrack", "playlistId": playlistID, "libraryId": trackID, "index": index]
        case let .librarySet(scope):
            var fields = scope.json
            fields["source"] = "librarySet"
            return fields
        case let .catalogArtist(artistID): return ["source": "catalogArtist", "artistId": artistID]
        case let .station(id): return ["source": "station", "stationId": id]
        }
    }

    /// True for what stands for one track: a track of a catalog album, of the library or of a playlist.
    public var isOneTrack: Bool {
        switch self {
        case let .catalog(_, trackID): trackID != nil
        case .library, .playlistTrack: true
        case .playlist, .librarySet, .catalogArtist, .station: false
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
        case "playlistTrack":
            guard let playlistID = fields["playlistId"] as? String, LibraryEntry.isPersistentID(playlistID),
                  let trackID = fields["libraryId"] as? String, LibraryEntry.isPersistentID(trackID),
                  let index = Messages.integer(fields["index"]), (1...1_000_000).contains(index) else { return nil }
            self = .playlistTrack(playlistID: playlistID, trackID: trackID, index: index)
        case "librarySet":
            guard let scope = LibraryScope(json: fields) else { return nil }
            self = .librarySet(scope)
        case "catalogArtist":
            guard let artistID = Messages.integer(fields["artistId"]), artistID > 0 else { return nil }
            self = .catalogArtist(artistID: artistID)
        case "station":
            guard let id = fields["stationId"] as? String, StationID.isOne(id) else { return nil }
            self = .station(id: id)
        default: return nil
        }
    }
}

public enum TransportAction: Equatable, Sendable {
    case play, pause, playpause, next, back, previous
    case seek(Double)
}

public enum SearchScope: String, Equatable, Sendable { case catalog, library }
public enum SearchKind: String, Equatable, Sendable { case songs, albums, artists }

public enum Request: Equatable, Sendable {
    /// From a handset that is not paired yet: the secret from the QR code or the typed code, and the
    /// name to list the handset under.
    case pair(offered: String, name: String)
    case hello(token: String, version: Int, app: String)
    case state
    case transport(TransportAction)
    case search(text: String, scope: SearchScope, kind: SearchKind, limit: Int)
    case album(ItemReference)
    /// The albums of an artist of the catalog.
    case artist(ItemReference)
    case playlists
    /// One list of the library, or of the part of it that `within` names. `fresh` asks for the
    /// library to be read from Music again.
    case library(list: LibraryList, within: LibraryScope, offset: Int, limit: Int, fresh: Bool)
    /// The tracks of one of the listener's playlists.
    case playlist(ItemReference, offset: Int, limit: Int, fresh: Bool)
    /// `shuffled` is true for a playlist asked for with `playShuffled`, and false for every `play`.
    case play(ItemReference, shuffled: Bool)
    /// One track, to play after the one that plays. Nothing that plays is touched.
    case playNext(ItemReference)
    case artwork(ref: String, size: Int)
    case musicVolume(Int)
    /// Music's shuffle, on or off.
    case shuffle(Bool)
    /// Music's repeat: off, one track, or all that is playing.
    case setRepeat(SongRepeat)
    /// The playing track marked as a favourite, or the mark taken off. The track is the one the
    /// state named, by its database identifier.
    case favorite(databaseID: Int, on: Bool)
    /// The playing track added to one of the listener's playlists. The track is the one the state
    /// named, by its database identifier, and the playlist one that `playlists` listed.
    case addToPlaylist(databaseID: Int, playlistID: String)
    /// The words of the playing track. The track is the one the state named, by its database identifier,
    /// and `ask` has the services outside the Mac that the remote's listener lets the helper ask for them.
    case lyrics(databaseID: Int, ask: Set<String>)
    /// Apple Music's Home, for the account Music is signed in to at the helper's Mac. It has no fields.
    case home
    /// Whether a newer helper is released, and which app is the newest. With `fresh` the releases
    /// are looked at now, and otherwise what was found within the last day answers.
    case updates(fresh: Bool)
    /// What Music has lined up after the track that plays. It has no fields, and changes nothing.
    case upNext
    /// The helper made one of Music's remotes, which `upNext` takes once: a passcode is shown, and
    /// somebody at the Mac types it in Music. With `open` true it is begun, with `open` false it is
    /// ended, and with none it is said how it stands.
    case musicPairing(open: Bool?)
    /// Music opened on the Mac when it is not open, behind what is in front. It has no fields, and
    /// is the one request that starts Music. Nothing is played by it.
    case openMusic

    // From the helper's own Mac only: what the person at the Mac does.
    case openPairing
    case pairingState
    case handsets
    case forget(handset: String)
    /// How Home stands at the Mac: whether it is turned on there, and macOS's leave for Apple Music.
    /// With `allow` true it is turned on, and macOS is to ask the person at the Mac if it has not
    /// yet. With `allow` false it is turned off. With none, nothing changes.
    case homeLeave(allow: Bool?)
    /// Whether macOS lets the helper use Music's window, which Play Next takes.
    case windowAccess
    /// Whether Apple knows the helper, asked of Apple afresh: Home takes that.
    case homeCheck
    /// Whether the check for updates is turned on at the Mac. With `on` it is turned on or off
    /// first. With none, nothing changes.
    case updatesSwitch(on: Bool?)

    /// True for the requests only the helper's own Mac may send.
    public var isForTheMacOnly: Bool {
        switch self {
        case .openPairing, .pairingState, .handsets, .forget, .homeLeave, .windowAccess, .homeCheck, .updatesSwitch: true
        default: false
        }
    }
}

/// One line of a search answer, an album's track list, the playlists or a list of the library: what
/// the handset shows, and the reference that plays it or, for a part of the library, opens it.
public struct ResultItem: Equatable, Sendable {
    public var kind: String
    public var title: String
    public var artist = ""
    public var album: String?
    public var trackNumber: Int?
    public var discNumber: Int?
    public var trackCount: Int?
    /// For an artist, a genre or a composer of the library: how many albums its tracks are from.
    public var albumCount: Int?
    /// For an album of the library: the latest year any of its tracks has.
    public var year: Int?
    public var duration: Double?
    public var streamable = true
    /// For a track of the library or of a playlist: why Music passes it over when it plays a list.
    public var passedOver: PassedOver?
    /// For a playlist: true when a track can be added to it.
    public var takesTracks = false
    /// For an artist of the catalog: the artist's main genre, in the search service's words.
    public var genre: String?
    /// For a song or an album of the catalog: the name to ask `artwork` for its cover by. One name
    /// for an album and for each of its tracks. Nil where the search service gave no cover.
    public var artwork: String?
    /// For a song or an album of the catalog: which of its two editions it is, where Apple marks one.
    public var edition: Edition?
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
        artwork = track.artworkURL == nil ? nil : CoverName.name(albumID: track.albumID)
        edition = track.edition
        item = .catalog(albumID: track.albumID, trackID: track.trackID)
    }

    public init(album: CatalogAlbumSummary) {
        kind = "album"
        title = album.title
        artist = album.artist
        trackCount = album.trackCount
        artwork = album.artworkURL == nil ? nil : CoverName.name(albumID: album.albumID)
        edition = album.edition
        item = .catalog(albumID: album.albumID, trackID: nil)
    }

    public init(artist: CatalogArtistSummary) {
        kind = "artist"
        title = artist.name
        genre = artist.genre
        item = .catalogArtist(artistID: artist.artistID)
    }

    public init(libraryTrack: LibraryEntry) {
        kind = "song"
        title = libraryTrack.title
        artist = libraryTrack.artist
        album = libraryTrack.album
        duration = libraryTrack.duration
        passedOver = libraryTrack.passedOver
        item = .library(persistentID: libraryTrack.persistentID)
    }

    public init(playlist: LibraryEntry) {
        kind = "playlist"
        title = playlist.title
        trackCount = playlist.trackCount
        takesTracks = playlist.takesTracks
        item = .playlist(persistentID: playlist.persistentID)
    }

    /// A track in a list of the library. It is played as a library search's result is.
    public init(librarySong track: LibraryTrack) {
        kind = "song"
        title = track.title
        artist = track.artist
        album = track.album
        trackNumber = track.trackNumber > 0 ? track.trackNumber : nil
        discNumber = track.discNumber > 0 ? track.discNumber : nil
        duration = track.duration
        passedOver = track.passedOver
        item = .library(persistentID: track.persistentID)
    }

    /// A track of a playlist, at `index` counted from 1. Its reference plays the playlist from it.
    public init(playlistTrack track: LibraryEntry, of playlistID: String, at index: Int) {
        kind = "song"
        title = track.title
        artist = track.artist
        album = track.album
        duration = track.duration
        passedOver = track.passedOver
        item = .playlistTrack(playlistID: playlistID, trackID: track.persistentID, index: index)
    }

    /// An artist, an album, a genre or a composer of the library. `artist` is given for an album.
    public init(libraryPart kind: String, title: String, artist: String = "", trackCount: Int, albumCount: Int? = nil, year: Int? = nil, scope: LibraryScope) {
        self.kind = kind
        self.title = title
        self.artist = artist
        self.trackCount = trackCount
        self.albumCount = albumCount
        self.year = year
        item = .librarySet(scope)
    }

    public var json: [String: Any] {
        var fields: [String: Any] = ["kind": kind, "title": title, "artist": artist, "item": item.json]
        if let album { fields["album"] = album }
        if let trackNumber { fields["trackNumber"] = trackNumber }
        if let discNumber { fields["discNumber"] = discNumber }
        if let trackCount { fields["trackCount"] = trackCount }
        if let albumCount { fields["albumCount"] = albumCount }
        if let year { fields["year"] = year }
        if let duration { fields["duration"] = duration }
        if !streamable { fields["streamable"] = false }
        if let passedOver { fields["passedOver"] = passedOver.rawValue }
        if takesTracks { fields["takesTracks"] = true }
        if let genre { fields["genre"] = genre }
        if let artwork { fields["artwork"] = artwork }
        if let edition { fields["edition"] = edition.rawValue }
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
                return bad("forget needs a remote's identifier.")
            }
            return .success((id, .forget(handset: handset)))
        case "openMusic": return .success((id, .openMusic))
        case "windowAccess": return .success((id, .windowAccess))
        case "homeCheck": return .success((id, .homeCheck))
        case "updatesSwitch":
            if let given = fields["on"], flag(given) == nil { return bad("updatesSwitch takes on, true or false.") }
            return .success((id, .updatesSwitch(on: flag(fields["on"]))))
        case "updates":
            if let given = fields["fresh"], flag(given) == nil { return bad("updates takes fresh, true or false.") }
            return .success((id, .updates(fresh: flag(fields["fresh"]) ?? false)))
        case "homeLeave":
            if let given = fields["allow"], flag(given) == nil { return bad("homeLeave takes allow, true or false.") }
            return .success((id, .homeLeave(allow: flag(fields["allow"]))))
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
                return bad("search needs a scope of catalog or library and a kind of songs, albums or artists.")
            }
            let limit = min(max(integer(fields["limit"]) ?? 25, 1), 50)
            return .success((id, .search(text: text, scope: scope, kind: kind, limit: limit)))
        case "album":
            guard let reference = ItemReference(json: fields["album"]), case .catalog = reference else {
                return bad("album needs the reference of a catalog album.")
            }
            return .success((id, .album(reference)))
        case "artist":
            guard let reference = ItemReference(json: fields["artist"]), case .catalogArtist = reference else {
                return bad("artist needs the reference of an artist of Apple Music.")
            }
            return .success((id, .artist(reference)))
        case "playlists": return .success((id, .playlists))
        case "library":
            guard let list = LibraryList(rawValue: fields["list"] as? String ?? "") else {
                return bad("library needs a list: artists, albums, songs, genres or composers.")
            }
            var scope = LibraryScope()
            if let within = fields["within"], !(within is NSNull) {
                guard case let .librarySet(given)? = ItemReference(json: within) else {
                    return bad("library takes, for within, the reference of an artist, an album, a genre or a composer from a list of the library.")
                }
                scope = given
            }
            let page = page(fields)
            return .success((id, .library(list: list, within: scope, offset: page.offset, limit: page.limit, fresh: fields["fresh"] as? Bool ?? false)))
        case "playlist":
            guard let reference = ItemReference(json: fields["playlist"]), case .playlist = reference else {
                return bad("playlist needs the reference of a playlist.")
            }
            let page = page(fields)
            return .success((id, .playlist(reference, offset: page.offset, limit: page.limit, fresh: fields["fresh"] as? Bool ?? false)))
        case "play":
            guard let reference = ItemReference(json: fields["item"]) else { return bad("play needs an item from a result.") }
            if case .librarySet = reference {
                return bad("An artist, an album, a genre or a composer of the library is listed and not played. play needs one of its tracks.")
            }
            if case .catalogArtist = reference {
                return bad("An artist of Apple Music is listed and not played. play needs one of the artist's albums, or a track.")
            }
            return .success((id, .play(reference, shuffled: false)))
        case "playShuffled":
            // A request of its own and not a word of `play`: a helper built before it would pass a
            // word over, and play the playlist in its order while the handset called it shuffled.
            // A playlist is what is shuffled, and nothing else is asked for so.
            guard let reference = ItemReference(json: fields["item"]), case .playlist = reference else {
                return bad("playShuffled needs the reference of a playlist.")
            }
            return .success((id, .play(reference, shuffled: true)))
        case "playNext":
            // One track and nothing wider: an album or a playlist put next is not what the choice offers.
            switch ItemReference(json: fields["item"]) {
            case let reference? where reference.isOneTrack: return .success((id, .playNext(reference)))
            default: return bad("playNext needs one track: a song from a result, or a track of an album or of a playlist.")
            }
        case "artwork":
            guard let ref = fields["ref"] as? String, ref.count <= 64 else { return bad("artwork needs a ref.") }
            let size = integer(fields["size"]) ?? Wire.usualPicture
            return .success((id, .artwork(ref: ref, size: min(max(size, Wire.pictureSizes.lowerBound), Wire.pictureSizes.upperBound))))
        case "musicVolume":
            guard let percent = integer(fields["percent"]), (0...100).contains(percent) else {
                return bad("musicVolume needs a percent from 0 to 100.")
            }
            return .success((id, .musicVolume(percent)))
        case "favorite":
            guard let ref = fields["ref"] as? String, let databaseID = PictureTiming.databaseID(inRef: ref), databaseID > 0,
                  let on = flag(fields["on"]) else {
                return bad("favorite needs ref, the playing track's name from the state, and on, true or false.")
            }
            return .success((id, .favorite(databaseID: databaseID, on: on)))
        case "addToPlaylist":
            guard let ref = fields["ref"] as? String, let databaseID = PictureTiming.databaseID(inRef: ref), databaseID > 0,
                  case let .playlist(playlistID)? = ItemReference(json: fields["playlist"]) else {
                return bad("addToPlaylist needs ref, the playing track's name from the state, and playlist, a playlist's reference.")
            }
            return .success((id, .addToPlaylist(databaseID: databaseID, playlistID: playlistID)))
        case "lyrics":
            guard let ref = fields["ref"] as? String, let databaseID = PictureTiming.databaseID(inRef: ref), databaseID > 0 else {
                return bad("lyrics needs ref, the playing track's name from the state.")
            }
            // Who may be told of the track is the listener's to say, so what cannot be read is not guessed
            // at. A service that this helper does not know is no fault: it is not asked.
            guard let ask = (fields["ask"] ?? [String]()) as? [String] else {
                return bad("lyrics takes ask, a list of the services that may be asked.")
            }
            return .success((id, .lyrics(databaseID: databaseID, ask: Set(ask))))
        case "shuffle":
            guard let on = flag(fields["on"]) else { return bad("shuffle needs on, true or false.") }
            return .success((id, .shuffle(on)))
        case "repeat":
            guard let mode = (fields["mode"] as? String).flatMap(SongRepeat.init(rawValue:)) else {
                return bad("repeat needs a mode: off, one or all.")
            }
            return .success((id, .setRepeat(mode)))
        // No fields: it is the Home of the account Music is signed in to at that Mac.
        case "home": return .success((id, .home))
        // Nor here: it is Music's own list, as it stands.
        case "upNext": return .success((id, .upNext))
        case "musicPairing":
            if let given = fields["open"], flag(given) == nil { return bad("musicPairing takes open, true or false.") }
            return .success((id, .musicPairing(open: flag(fields["open"]))))
        default: return bad("The helper does not know the request \"\(type.prefix(40))\".")
        }
    }

    /// Which lines of a list a request asks for: 100 from the first unless it says otherwise, and
    /// 200 at most.
    public static let longestPage = 200

    static func page(_ fields: [String: Any]) -> (offset: Int, limit: Int) {
        (max(integer(fields["offset"]) ?? 0, 0), min(max(integer(fields["limit"]) ?? 100, 1), longestPage))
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

    /// True or false from JSON. A number and a string are neither.
    static func flag(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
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
