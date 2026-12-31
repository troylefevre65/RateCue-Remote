// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Whether the Mac has slept since music was last heard on it.
///
/// A Mac that the network wakes has its screen off, and macOS starts no sound in that state. On Dec 31, 2026
/// on the Hi-Fi Mac a remote had Music play then: Music said "playing", its place in the track stood still
/// for 1 minute 42 seconds, and pause, play and skip did not help. It was heard within about a second of
/// macOS being told that a user is active, which wakes the Mac fully. So the helper tells macOS that when a
/// remote starts music, and only when this says that it may be needed: the same word turns on a screen that
/// is off, and nobody wants that at each tap.
///
/// No documented way was found to ask macOS whether a wake was a full one. It does say when the last wake was.
/// Music whose place moves along is heard, so the Mac was awake then, and a wake since then may be one with no
/// sound. A Mac that somebody woke by hand is counted among them until music has been heard. Its screen is on.
public struct AfterASleep: Sendable {
    /// Two readings of one wake may differ by a little when the clock is set. No two wakes are this near.
    static let sameWake = 1.0
    /// How far apart two looks are at least, and at most, for a track to be seen to move, in seconds.
    static let apart = 0.5...10.0

    private var heardSinceTheWakeAt: Double
    private var look: (databaseID: Int, position: Double, at: Double, wake: Double)?

    /// `wake` is when the Mac last woke, 0 for never, as the helper starts.
    public init(wake: Double) {
        heardSinceTheWakeAt = wake
    }

    /// Takes what a look at Music found, at `at` by the continuous clock.
    public mutating func take(_ now: NowPlaying, at: Double, wake: Double) {
        guard now.state == .playing, let databaseID = now.track?.databaseID, let position = now.position else {
            look = nil
            return
        }
        if let look, look.databaseID == databaseID, abs(look.wake - wake) < Self.sameWake {
            let time = at - look.at
            // Looks can follow each other closely. The earlier one stands until there is time between them.
            if time < Self.apart.lowerBound, position >= look.position { return }
            // It went on as time did. A remote's move along the track is another matter.
            if Self.apart.contains(time), abs(position - look.position - time) < time / 2 { heardSinceTheWakeAt = wake }
        }
        look = (databaseID, position, at, wake)
    }

    /// Whether music that is started now may be silent, with the Mac's last wake at `wake`.
    public func mayBeSilent(wake: Double) -> Bool {
        abs(wake - heardSinceTheWakeAt) >= Self.sameWake
    }
}
