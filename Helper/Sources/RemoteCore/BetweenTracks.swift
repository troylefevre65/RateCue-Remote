// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Tells a Music that somebody paused from one that is on its way from one track to the next.
///
/// Where a track ends and another begins, Music can say for a moment that it is paused, on the new
/// track and at its start. The helper looks at Music once a second, and now and then a look falls
/// into that moment. On the evening of Dec 26, 2026 a station's next track stood on the owner's
/// tablet at 0:00, with the button for play, for the five seconds until the next look. It played.
///
/// So a look that finds Music paused on another track than the one that played a moment ago is told
/// to nobody, and Music is looked at again soon. What still stands so after `lasts` seconds is told.
/// A pause on the track that played is told at once, and so is one that a remote asked for.
public struct BetweenTracks: Sendable {
    /// For how long, in seconds, such a standstill is taken for that moment.
    public static let lasts = 2.0
    /// How long ago, in seconds, a look may have found the track before it playing. While a track
    /// plays Music is looked at every second, and a look can wait behind a command.
    public static let since = 4.0

    private struct Played {
        let databaseID: Int
        let at: Double
    }

    private var played: Played?
    private var found: Double?

    public init() {}

    /// Takes what a look at Music found, at `at` by the continuous clock. True when it seems to have
    /// fallen between two tracks, and is not to be told.
    public mutating func take(_ now: NowPlaying, at: Double) -> Bool {
        if now.state == .playing {
            played = now.track.map { Played(databaseID: $0.databaseID, at: at) }
            found = nil
            return false
        }
        if now.state == .paused, let track = now.track, let played, track.databaseID != played.databaseID {
            let first = found ?? at
            if first - played.at <= Self.since, at - first < Self.lasts {
                found = first
                return true
            }
        }
        // It stands still, then, and what comes after this is no change from a track that plays.
        standsStill()
        return false
    }

    /// Music was told to stand still, or is not there: the next look is taken as it is.
    public mutating func standsStill() {
        played = nil
        found = nil
    }
}
