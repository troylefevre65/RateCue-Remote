// SPDX-License-Identifier: GPL-3.0-only

/// The helper's clock, as this remote knows it.
///
/// The helper stamps a state with its own clock, and a device kept as a remote may have the wrong
/// time. So a stamp is never compared with the device's own time of day. How far each state's stamp
/// was from the device's running clock when the state arrived is noted, and the smallest difference
/// is kept: that one came from the state that spent the least time on the way.
///
/// `tick` is the device's running clock in milliseconds, one that never jumps.
public struct HelperClock {
    private var offset: Int?

    public init() {}

    /// Notes a state made at `helperMillis` that arrived at `tick`.
    public mutating func saw(helperMillis: Int, tick: Int) {
        let seen = tick - helperMillis
        offset = offset.map { min($0, seen) } ?? seen
    }

    /// What the helper's clock reads at `tick`. Nil until a state has arrived.
    public func millis(at tick: Int) -> Int? { offset.map { tick - $0 } }

    public mutating func forget() { offset = nil }
}

extension RemoteState {
    /// Where the current track is at `tick`, in seconds. The helper does not stream the position: it
    /// is worked out from the position the helper read, when it read it, and whether Music plays.
    public func position(at tick: Int, clock: HelperClock) -> Double? {
        guard let track, var position = track.position else { return nil }
        if music.player == .playing, let now = clock.millis(at: tick), let readAt = track.positionAtMillis, now > readAt {
            position += Double(now - readAt) / 1_000
        }
        return track.duration.map { min($0, position) } ?? position
    }
}
