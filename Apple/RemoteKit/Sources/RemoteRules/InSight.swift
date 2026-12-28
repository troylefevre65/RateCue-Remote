// SPDX-License-Identifier: GPL-3.0-only

/// Where a page that can be moved has to stand for a part of it to be in sight.
public enum InSight {
    /// Where the page has to stand, counted from its beginning. It stands at `now` and is `long`, and `room` of it is seen, which fades
    /// out over `edge` at each end that is not the page's own. The part goes from `top` to `bottom`. The page moves as little as will do,
    /// and not at all for a part that is in sight. Of one that is higher than the room the beginning is shown.
    public static func at(now: Double, long: Double, room: Double, edge: Double, top: Double, bottom: Double) -> Double {
        let least = min(bottom + edge, long) - room
        let most = max(top - edge, 0)
        return min(max(min(max(now, least), most), 0), max(long - room, 0))
    }
}

/// A page that goes by itself to what came under its edge, and back once that has gone, unless a finger has moved it meanwhile: whoever
/// did has it where they want it.
///
/// On a small phone in large letters what plays is longer than the room there is for it. A notice that goes by itself would be gone there
/// before anybody had moved the page to it, and what a tap on the format opens would come where nobody sees it.
///
/// The system says where the page stands and not who moved it. So a move is a finger's when the page has neither gone somewhere by itself
/// nor become longer or shorter for a moment: the system moves it for either.
public struct PageWatch {
    /// How long that moment is, in milliseconds.
    static let settles = 600

    private var now = 0.0, long = 0.0, room = 0.0
    /// Until when a move of the page is its own, and where it came to rest after the last one.
    private var moves = 0, rests = 0.0
    /// Where it stood before it first went somewhere by itself. Nil where it has not, or a finger has moved it since.
    public private(set) var before: Double?

    public init() {}

    /// How far down the page the room is, from 0 at its beginning to 1 at its end, when it stands at `place`.
    public func share(_ place: Double) -> Double { long > room ? place / (long - room) : 0 }

    /// The system laid the page out, or moved it.
    public mutating func stands(at now: Double, long: Double, room: Double, time: Int) {
        if long != self.long || room != self.room { moves = time + Self.settles }
        if time < moves {
            rests = now
        } else if abs(now - rests) > 1 {
            // Counted from there and not from the last frame: a slow finger moves it by less than a point from one to the next.
            before = nil
        }
        (self.now, self.long, self.room) = (now, long, room)
    }

    /// Where it goes for the part from `top` to `bottom` to be in sight. Nil where it is. From one part to the next it is still the first
    /// place that the page goes back to.
    public mutating func goes(to top: Double, _ bottom: Double, edge: Double, time: Int) -> Double? {
        let there = InSight.at(now: now, long: long, room: room, edge: edge, top: top, bottom: bottom)
        guard there != now else { return nil }
        before = before ?? now
        moves = time + Self.settles
        return there
    }

    /// Where it goes back to, now that nothing is to be brought in sight any more. Nil where it stays.
    public mutating func goesBack(time: Int) -> Double? {
        guard let before else { return nil }
        self.before = nil
        moves = time + Self.settles
        return min(before, max(long - room, 0))
    }
}
