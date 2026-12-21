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
    /// True for a track Music streams from the catalog, which it gives the class `URL track`.
    public let fromCatalog: Bool

    public init(title: String, artist: String, album: String, duration: Double? = nil, databaseID: Int, fromCatalog: Bool = true) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.databaseID = databaseID
        self.fromCatalog = fromCatalog
    }
}

public struct NowPlaying: Codable, Equatable, Sendable {
    public let state: PlayerState
    /// Seconds into the track. Music reports "playing" before any sound: the position stays at 0
    /// until the stream has begun, so a position above 0 is what says the track is heard.
    public let position: Double?
    public let track: TrackInfo?

    public init(state: PlayerState, position: Double? = nil, track: TrackInfo? = nil) {
        self.state = state
        self.position = position
        self.track = track
    }
}

/// The commands the play sequence sends Music. Each is one command of Music's scripting dictionary.
/// Nothing here changes Music's volume, and nothing sets its `mute` property.
public protocol MusicControlling {
    func nowPlaying() throws -> NowPlaying
    func openLocation(_ link: MusicLink) throws
    func stop() throws
    func play() throws
    func pause() throws
    func nextTrack() throws
}

/// Time, as the play sequence sees it. The tests hand it a clock of their own.
public protocol Pacing {
    func now() -> Double
    func sleep(_ seconds: Double)
}
