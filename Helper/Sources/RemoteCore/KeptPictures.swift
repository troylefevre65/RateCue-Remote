// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Pictures kept in the helper's memory, so that nobody is asked for the same one twice: Music for
/// the picture of a track of the library, and Apple's image host for a cover.
///
/// There are so many at most, and they weigh so much at most together. A count alone does not hold
/// them: a cover for a line of a list is some 25 KB, and one that fills a tablet can be 700. What
/// was kept first goes first.
public struct KeptPictures: Sendable {
    public struct Picture: Equatable, Sendable {
        public var key: String
        /// How many pixels across it was asked for. The picture itself is smaller when there is no
        /// larger one to be had.
        public var side: Int
        public var data: Data
        /// When it came, by the helper's continuous clock.
        public var at: Double
    }

    private let most: Int
    private let mostBytes: Int
    public private(set) var pictures: [Picture] = []

    public init(most: Int, mostBytes: Int) {
        self.most = most
        self.mostBytes = mostBytes
    }

    /// Keeps a picture. It takes the place of those under the same key that are no larger, since it
    /// does for whatever they did. The one that just came stays, whatever it weighs.
    public mutating func keep(_ data: Data, key: String, side: Int, at: Double) {
        pictures.removeAll { $0.key == key && $0.side <= side }
        pictures.append(Picture(key: key, side: side, data: data, at: at))
        while pictures.count > most || (pictures.count > 1 && bytes > mostBytes) { pictures.removeFirst() }
    }

    /// The smallest picture kept under the key that is no smaller than `side`. Nil when there is none.
    public func picture(_ key: String, side: Int) -> Picture? {
        pictures.filter { $0.key == key && $0.side >= side }.min { $0.side < $1.side }
    }

    /// What they weigh together.
    public var bytes: Int { pictures.reduce(0) { $0 + $1.data.count } }
}
