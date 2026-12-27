// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What Music says of itself as one track gives way to the next, for a trial that looks at it ten
/// times a second there. It names no track: the first one seen is track 1.
public struct TrackChanges: Sendable {
    /// How near a change of track, in seconds, Music is looked at closely.
    public static let near = 3.0
    /// How often, in seconds, that is. RateCue has its own questions for Music at that moment, by
    /// which it times its pause, and they are not to wait for these.
    static let closely = 0.1
    /// How often, in seconds, one that does not play is looked at.
    static let idly = 0.25

    private struct Said: Equatable {
        let state: PlayerState
        let track: Int?
        /// False while the position is given as the track's very start, or not given.
        let isUnderWay: Bool
    }

    private var tracks: [Int] = []
    private var last: Said?
    private var lastAt: Double?

    public init() {}

    /// A line for what a look found, `at` seconds into the trial, or nil when Music says the same as
    /// at the look before.
    public mutating func line(for now: NowPlaying, at: Double) -> String? {
        let number = now.track.map { track in
            if let known = tracks.firstIndex(of: track.databaseID) { return known + 1 }
            tracks.append(track.databaseID)
            return tracks.count
        }
        let said = Said(state: now.state, track: number, isUnderWay: (now.position ?? 0) > 0.01)
        guard said != last else { return nil }
        last = said
        lastAt = at
        var line = String(format: "%8.2f s  ", at) + now.state.rawValue.padding(toLength: 8, withPad: " ", startingAt: 0)
        guard let number else { return line + "no track" }
        line += "track \(number)  at " + (now.position.map { String(format: "%.2f", $0) } ?? "no position")
        if let duration = now.track?.duration { line += String(format: " of %.1f s", duration) }
        return line
    }

    /// How long to wait before the next look: next to nothing where a change of track is due or
    /// something has just changed, and otherwise a second at most, so that Music is not asked more
    /// than it need be.
    public func wait(after now: NowPlaying?, at: Double) -> Double {
        if let lastAt, at - lastAt < Self.near { return Self.closely }
        guard let now, now.state == .playing, let position = now.position, let duration = now.track?.duration else { return Self.idly }
        return min(1, max(Self.closely, duration - position - Self.near))
    }
}
