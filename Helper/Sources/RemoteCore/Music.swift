// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum PlayerState: String, Codable, Equatable, Sendable {
    case stopped, playing, paused
    /// Fast forwarding, rewinding, or a state this build does not know.
    case other
}

/// What Music says of its current track. A catalog track has no track number in Music (it gives 0),
/// so a track is told from another by its database identifier and checked by title and album.
public struct TrackInfo: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Double?
    public let databaseID: Int
    /// Music's lasting identifier for the track, 16 hexadecimal digits. Empty when Music gave none.
    public let persistentID: String
    /// True for a track Music streams from the catalog, which it gives the class `URL track`.
    public let fromCatalog: Bool

    public init(
        title: String, artist: String, album: String, duration: Double? = nil, databaseID: Int,
        persistentID: String = "", fromCatalog: Bool = true
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.databaseID = databaseID
        self.persistentID = persistentID
        self.fromCatalog = fromCatalog
    }
}

public struct NowPlaying: Codable, Equatable, Sendable {
    public let state: PlayerState
    /// Seconds into the track. Music reports "playing" before any sound: the position stays at 0
    /// until the stream has begun, so a position above 0 is what says the track is heard.
    public let position: Double?
    public let track: TrackInfo?
    /// Music's own volume, 0 to 100. Nil when it was not read.
    public let volume: Int?

    public init(state: PlayerState, position: Double? = nil, track: TrackInfo? = nil, volume: Int? = nil) {
        self.state = state
        self.position = position
        self.track = track
        self.volume = volume
    }
}

/// A track or playlist of the listener's library, as the remote lists it.
public struct LibraryEntry: Codable, Equatable, Sendable {
    public let persistentID: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Double?
    /// For a playlist in the list of playlists: how many tracks it holds.
    public let trackCount: Int?

    public init(persistentID: String, title: String, artist: String = "", album: String = "", duration: Double? = nil, trackCount: Int? = nil) {
        self.persistentID = persistentID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.trackCount = trackCount
    }

    /// Music's lasting identifiers are 16 hexadecimal digits. Nothing else is handed back to Music.
    public static func isPersistentID(_ text: String) -> Bool {
        text.count == 16 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("A"..."F").contains($0) }
    }
}

/// What went wrong between this program and Music.
public enum MusicError: Error, Equatable, CustomStringConvertible, Sendable {
    case notRunning
    /// macOS has not let this program control Music (Apple Event error -1743).
    case notAllowed
    /// Music did not answer in time (-1712).
    case timedOut
    case failed(number: Int, message: String)
    case unreadableReply

    public var description: String {
        switch self {
        case .notRunning: "Music is not running."
        case .notAllowed: "macOS has not let this program control Music."
        case .timedOut: "Music did not answer in time."
        case let .failed(number, message): "Music answered with error \(number): \(message)"
        case .unreadableReply: "Music's answer could not be read."
        }
    }
}

/// Everything the product asks of Music. Each is one command or property of Music's scripting
/// dictionary. Nothing here sets Music's `mute` property, and the volume is set only by `setVolume`,
/// which the service allows for 100 alone unless the listener has turned the slider on.
public protocol MusicControlling {
    func nowPlaying() throws -> NowPlaying

    // The play sequence.
    func openLocation(_ link: MusicLink) throws
    func stop() throws
    func play() throws
    func pause() throws
    func nextTrack() throws

    // The rest of the transport.
    func playPause() throws
    /// To the start of the track, or to the track before when already at the start.
    func backTrack() throws
    func previousTrack() throws
    func seek(to seconds: Double) throws
    func setVolume(_ percent: Int) throws

    // The library.
    func searchLibrary(_ text: String, limit: Int) throws -> [LibraryEntry]
    /// The listener's own playlists. Apple Music's playlists in the library are left out.
    func userPlaylists() throws -> [LibraryEntry]
    func playLibraryTrack(persistentID: String) throws
    func playPlaylist(persistentID: String) throws
    /// Every track of the library, in the order Music gives them.
    func libraryTracks() throws -> [LibraryTrack]
    /// One of the listener's playlists with its tracks, in the playlist's own order.
    func playlistTracks(persistentID: String) throws -> PlaylistContents
    /// Plays a playlist from one of its tracks: the one at `index`, counted from 1, when that is
    /// still the track `trackID`, and otherwise the first that is.
    func playPlaylistTrack(playlistID: String, trackID: String, index: Int) throws
    /// How many tracks Music has to play for a choice from the library: 1 for a track of the library
    /// or of a playlist, and for a playlist as many as it holds, which can be none. It is a question
    /// and changes nothing. Music answers it with its own error, "Can't get", when it no longer has
    /// the track or the playlist.
    func tracksToPlay(for reference: ItemReference) throws -> Int
}

/// Time, as the play sequence sees it. The tests hand it a clock of their own.
public protocol Pacing {
    func now() -> Double
    func sleep(_ seconds: Double)
}
