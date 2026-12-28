// SPDX-License-Identifier: GPL-3.0-only

/// The star between the helper's answer and its state.
///
/// The helper answers `favorite` when Music has taken the mark, and says how the mark stands in the
/// state that follows. For a track of Apple Music's catalog that is not in the library, Music first
/// adds the track. The answer to such a tap can come in half a second and the state that says the mark
/// five seconds after the tap. A star that was open again at the answer would stand empty for those
/// seconds and be tapped once more, and Music makes an edit for each tap.
///
/// So the star stays closed from the answer until the state says the mark is as it was asked for,
/// until the track is another, or until `waits` has gone by, which is for a mark Music did not make
/// after all. Times are the ticks of the running clock, in milliseconds.
public final class StarWatch {
    private let waits: Int
    private var ref: String?
    private var on = false
    private var since = 0

    public init(waits: Int = StarWatch.waits) { self.waits = waits }

    /// The helper answered that Music took the mark, `on` or off, for the track of this name.
    public func taken(_ ref: String, on: Bool, at now: Int) {
        self.ref = ref
        self.on = on
        since = now
    }

    /// A state has come, or is the one already held: the playing track's name in it, and how its mark
    /// stands. True when that ends the wait: the mark is as it was asked for, the track is another or
    /// none, or the helper no longer says.
    @discardableResult
    public func state(_ ref: String?, favorite: Bool?) -> Bool {
        guard let awaited = self.ref else { return false }
        if ref == awaited, favorite == !on { return false }
        self.ref = nil
        return true
    }

    /// True while the star is to stay closed.
    public func waiting(at now: Int) -> Bool {
        guard ref != nil else { return false }
        if now - since < waits { return true }
        ref = nil
        return false
    }

    /// The helper is lost, or is another: nothing is waited for.
    public func forget() { ref = nil }

    /// How long the state is waited for after the answer, in milliseconds. Twice what the slowest one
    /// seen took.
    public static let waits = 10_000
}
