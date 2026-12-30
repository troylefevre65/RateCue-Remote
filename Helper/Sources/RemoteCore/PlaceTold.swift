// SPDX-License-Identifier: GPL-3.0-only

/// Says when the remotes are to be told anew where in the track Music is.
///
/// A remote is told a place and when it was read, and counts on from there by itself. Where Music was moved along by a second, or
/// stood still for one, the remote is that second out from then on, until the next state. On a bar for the whole track nobody sees
/// that. Words that go by with the music show it at every line.
///
/// One look at Music does not say so: where Music takes its time to answer, the place is older than the look is. So a place that is
/// off by little is told once two looks, one after the other, have it off by about as much. One that is off by more is told at once.
public struct PlaceTold: Sendable {
    /// From how many seconds on a place is another one, when two looks agree on it.
    public static let near = 0.3
    /// And from how many on when one look has it so.
    public static let far = 1.5

    private var before = 0.0

    public init() {}

    /// A look found the track so many seconds further on than the remotes have it, or behind that where it is less than 0. True when
    /// they are to be told.
    public mutating func isOff(by seconds: Double) -> Bool {
        defer { before = seconds }
        if abs(seconds) > Self.far { return true }
        return abs(seconds) > Self.near && abs(before) > Self.near && abs(seconds - before) <= Self.near
    }

    /// They were told a state, and the place with it.
    public mutating func wasTold() { before = 0 }
}
