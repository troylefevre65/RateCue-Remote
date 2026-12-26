// SPDX-License-Identifier: GPL-3.0-only

/// The position in the track from the finger that let it go until the helper's state has it.
///
/// The helper has Music go there and answers, and Music goes on reporting its old position for a moment.
/// The helper looks at it at once, 0.4 seconds after the answer and once more after a second, and says the
/// new position in the state that follows. Until then the state has the old one, and a bar that showed it
/// went back to where the track had been and then forward again.
///
/// So the place where it was let go is shown meanwhile. That ends when the state says that the track is
/// about there. It ends at once when the helper refuses, when no answer comes, and when the track is
/// another. And it ends `waits` after the answer, for a Music that went somewhere else. Times are the ticks
/// of the app's clock, in milliseconds, and positions are in seconds.
public final class SeekWatch {
    private struct LetGo {
        let to: Double
        let track: String?
        let at: Int
        var answeredAt: Int?
    }

    private var last: LetGo?
    private var turn = 0

    public init() {}

    /// The position was let go at `to`, in the track of this name. What it gives back goes with the answer.
    public func letGo(at to: Double, in track: String?, now: Int) -> Int {
        last = LetGo(to: to, track: track, at: now)
        turn += 1
        return turn
    }

    /// The helper answered the asking of this `turn`: Music went there, or it was refused or lost.
    public func answered(_ turn: Int, taken: Bool, now: Int) {
        guard turn == self.turn else { return }
        if taken { last?.answeredAt = now } else { last = nil }
    }

    /// What to show at `now` where the state has the track of this name at `position`.
    public func shown(_ position: Double?, in track: String?, now: Int) -> Double? {
        guard let last else { return position }
        if track == last.track, Self.holds(at: last.to, since: now - last.at, answered: last.answeredAt.map { now - $0 }, position: position) {
            return last.to
        }
        self.last = nil
        return position
    }

    /// True while the place where it was let go is shown and not the state's `position`: `since` after it
    /// was let go at `to`, and `answered` after the helper's answer, which is nil before there is one.
    public static func holds(at to: Double, since: Int, answered: Int?, position: Double?) -> Bool {
        if let answered, answered >= waits { return false }
        // The track may have been playing on from there since it was let go.
        guard let position else { return true }
        return position < to - near || position > to + Double(since) / 1_000 + near
    }

    /// How long the state is waited for after the answer, in milliseconds. The helper's last look at Music
    /// comes after one second.
    public static let waits = 2_000

    /// How far from the place a position may be that is still taken for it, in seconds. Music goes to about
    /// there.
    public static let near = 2.0
}
