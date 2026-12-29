// SPDX-License-Identifier: GPL-3.0-only

/// What there was to tap on the screen a moment ago, and where, for a finger that was on its way to it.
///
/// Things change by themselves. A search brings other lines, Home comes in above the playlists, or what is said of a choice goes and the mark
/// for Pause is there. The finger that was in the air then came down on what had come, and played a song or a station that nobody had chosen.
///
/// So all there is to tap is noted each time something may change with no tap. A tap counts where the same thing stood at its place all the
/// while, as the first line of a search does while more letters are typed. It counts too where nothing stood: nobody's finger is on its way to
/// nothing. But the lines of a search can go as a letter is typed, and others come some tenths of a second later. The finger was meant for one
/// that has gone, and what came in its place has just come.
///
/// A mark that moves by itself is held to the same. The name of the next track takes a line more, and shuffle goes up to where the position's bar
/// was. Where it was before too, it can be tapped at once.
public struct WhatStood<What: Equatable> {
    /// Something that a tap is for, and its place in the window.
    public struct Thing {
        let what: What
        public let across, down: ClosedRange<Double>
        /// It lies over others, as a bar over a list.
        let isOver: Bool

        public init(_ what: What, across: ClosedRange<Double>, down: ClosedRange<Double>, isOver: Bool = false) {
            (self.what, self.across, self.down, self.isOver) = (what, across, down, isOver)
        }
    }

    private var moments: [(things: [Thing], at: Int)] = []
    /// How long a place can have been empty when a finger still comes down there for what has gone from it.
    static var empty: Int { 700 }

    public init() {}

    /// Something may change now with no tap. This is what there is until then.
    public mutating func changes(_ things: [Thing], at now: Int) {
        moments.removeAll { now - $0.at >= SecondTap.seen + Self.empty }
        moments.append((things, now))
    }

    /// The listener has tapped something or moved a list, and has seen what there was.
    public mutating func forget() { moments = [] }

    /// What stood at this place before what is there now, and since when that is there. Nil where nothing else stood there, or where what is there
    /// has been there for half a second.
    public func gone(x: Double, y: Double, now things: [Thing], at now: Int) -> (thing: Thing, at: Int)? {
        let here = Self.thing(x, y, things)
        var came: Int?
        for moment in moments.reversed() {
            let stood = Self.thing(x, y, moment.things)
            if came == nil {
                guard now - moment.at < SecondTap.seen else { return nil }
                if stood?.what == here?.what { continue }
                came = moment.at
            }
            guard let came, came - moment.at <= Self.empty else { return nil }
            if let stood { return stood.what == here?.what ? nil : (stood, came) }
        }
        return nil
    }

    private static func thing(_ x: Double, _ y: Double, _ things: [Thing]) -> Thing? {
        let there = things.filter { $0.across.contains(x) && $0.down.contains(y) }
        return there.first(where: \.isOver) ?? there.first
    }
}
