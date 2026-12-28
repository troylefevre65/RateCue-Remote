// SPDX-License-Identifier: GPL-3.0-only

/// How the library and Now Playing share a tablet's window, by the window's size alone.
///
/// On a phone each has the screen to itself. A tablet has room for both. They are side by side in a
/// window that is wider than it is high. In one that is higher than it is wide the library is over Now
/// Playing, so that the keyboard comes up over Now Playing and not over what is searched for. A window
/// with too little room for both has one at a time, as a phone has: a small tablet held upright, or one
/// of two apps that share the screen.
///
/// Sizes are in points.
public struct Arrangement: Equatable, Sendable {
    public enum Kind: Sendable { case oneAtATime, sideBySide, oneOverTheOther }

    /// The room one of the two has. `sideways` is true for a room that is laid out as a phone on its side
    /// is: the picture beside the words, and what is chosen by beside the list. That is for a room with
    /// little height. One with enough has the one over the other, however wide it is.
    public struct Room: Equatable, Sendable {
        public var wide: Int
        public var high: Int
        public var sideways: Bool

        /// With nothing said of it, a room is `sideways` when it is wider than high and has little height.
        public init(wide: Int, high: Int, sideways: Bool? = nil) {
            self.wide = wide
            self.high = high
            self.sideways = sideways ?? (wide > high && high < Arrangement.low)
        }
    }

    public let kind: Kind
    public let library: Room
    public let playing: Room

    /// How a window of this size is shared.
    public init(wide: Int, high: Int) {
        if high >= wide, wide >= Self.overWide, high >= Self.overHigh {
            let playingHigh = Self.share(Self.playingShare, of: high, within: Self.playingHeights)
            kind = .oneOverTheOther
            library = Room(wide: wide, high: high - playingHigh - Self.top)
            playing = Room(wide: wide, high: playingHigh)
        } else if wide >= Self.besideWide, high >= Self.besideHigh {
            let under = high - Self.top
            let sideways = under < Self.besideLow && wide - Self.share(Self.libraryShareLow, of: wide, within: Self.libraryWidths) > under
            let libraryWide = Self.share(sideways ? Self.libraryShareLow : Self.libraryShare, of: wide, within: Self.libraryWidths)
            kind = .sideBySide
            library = Room(wide: libraryWide, high: high)
            playing = Room(wide: wide - libraryWide, high: under, sideways: sideways)
        } else {
            kind = .oneAtATime
            library = Room(wide: wide, high: high)
            playing = library
        }
    }

    /// So much of a length, and no less or more of it than `bounds` has.
    private static func share(_ share: Double, of length: Int, within bounds: ClosedRange<Int>) -> Int {
        min(max(Int((Double(length) * share).rounded()), bounds.lowerBound), bounds.upperBound)
    }

    /// True for a screen, or a window, whose shorter side is this long, where it is a tablet's.
    public static func isTablet(shorterSide: Int) -> Bool { shorterSide >= tablet }

    /// The shorter side of the smallest screen that is a tablet's. A large iPhone's is 440, and an iPad
    /// mini's 744.
    public static let tablet = 510

    /// The line over the two, with the state of the connection and the way to Settings. It is taken from
    /// the room of the one under it.
    public static let top = 48

    /// A room lower than this has little height.
    private static let low = 560

    // Side by side: the narrowest window for it, and the lowest. A phone on its side is lower.
    private static let besideWide = 840
    private static let besideHigh = 480

    // Beside the library, a room lower than this has the picture beside the words when it is wider than
    // high. The picture is then larger than it would be over them.
    private static let besideLow = 670

    // The library's share of that width. It is as wide as a phone at least, and no wider than its lines
    // need. It is smaller where the picture is beside the words, which is then as large as the width that
    // is left lets it be.
    private static let libraryShare = 0.42
    private static let libraryShareLow = 0.38
    private static let libraryWidths = 360...520

    // One over the other: the narrowest window for it, and the lowest.
    private static let overWide = 720
    private static let overHigh = 900

    // Now Playing's share of that height.
    private static let playingShare = 0.36
    private static let playingHeights = 320...460
}
