// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A track of the library that has the title, the artist and the album of the one that plays.
///
/// Music's scripting adds no track to a playlist from outside the library, so a track of Apple Music
/// that plays from there is added as the library's own copy of it. The library can hold another
/// edition under the same words, such as the clean one of an explicit track, and nobody asked for that one.
public struct LibraryTwin: Equatable, Sendable {
    public let persistentID: String
    /// How long it is in seconds, and 0 where Music does not say.
    public let duration: Double

    public init(persistentID: String, duration: Double) {
        self.persistentID = persistentID
        self.duration = duration
    }

    public enum Match: Equatable, Sendable {
        /// This is the track that plays, by its words and its length, and it is the only one that is.
        case one(persistentID: String)
        /// None of them is it.
        case none
        /// So many could be it, and nothing Music says tells which, or whether one is.
        case unclear(Int)
    }

    /// Two exact lengths this near to each other are of one edition, in seconds.
    static let sameWithin = 0.01

    /// Which of the tracks with the same words is the one that plays, and is `duration` seconds long.
    ///
    /// The length is all there is to go by. Asked on Dec 28, 2026, Music gave a station's track no track
    /// number, no disc, no year and no lasting identifier. By the records of that Mac, the Hi-Fi Mac,
    /// 56 songs had played both from the library and from outside it since Nov 27. The two lengths were within
    /// 0.002 seconds for 54 of them. For the other two, one of the lengths was cut to whole seconds, as it was
    /// for 88 of 2,182 plays. Editions under the same words were 0.047 seconds or more apart, in eight pairs.
    ///
    /// So a length in whole seconds proves nothing: it can be either edition's.
    public static func match(for duration: Double, among twins: [LibraryTwin]) -> Match {
        let same = isExact(duration) ? twins.filter { isExact($0.duration) && abs($0.duration - duration) <= sameWithin } : []
        if same.count == 1 { return .one(persistentID: same[0].persistentID) }
        let possible = same.isEmpty ? twins.filter { couldBe($0.duration, duration) }.count : same.count
        return possible == 0 ? .none : .unclear(possible)
    }

    /// Whether two lengths show two editions: both are exact, and they are further apart than one edition's are. A
    /// length in whole seconds, or none, shows nothing either way.
    public static func showTwoEditions(_ a: Double, _ b: Double) -> Bool { isExact(a) && isExact(b) && abs(a - b) > sameWithin }

    /// Whether two lengths, of which one at least is not exact, can be of one edition.
    private static func couldBe(_ a: Double, _ b: Double) -> Bool {
        if a <= 0 || b <= 0 { return true }
        return !(isExact(a) && isExact(b)) && wholeSeconds(a) == wholeSeconds(b)
    }

    private static func wholeSeconds(_ duration: Double) -> Double { (duration + aHair).rounded(.down) }

    /// False for a length that is not known, and for one in whole seconds.
    private static func isExact(_ duration: Double) -> Bool { duration > 0 && abs(duration - duration.rounded()) > aHair }

    /// How far a length in whole seconds can be from them, as a number with a fraction is written.
    private static let aHair = 0.000_5
}
