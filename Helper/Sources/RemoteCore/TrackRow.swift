// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A row that is selected in a list of Music's window.
public struct SelectedRow: Equatable, Sendable {
    /// What it holds in words: names, times, and what its buttons are called.
    public let texts: [String]
    /// What it held when it was selected already before Music was told to show a track. Nil when it
    /// was not selected then.
    public let before: [String]?

    public init(texts: [String], before: [String]? = nil) {
        self.texts = texts
        self.before = before
    }
}

/// What the row of a track in Music's window is known by.
///
/// Music lists the tracks of a classical work under the work's name, and the row of such a track has
/// only what follows that name. Apple's search calls a track "Symphony No. 1 in C Major, Op. 21: II.
/// Andante cantabile con moto (Live)", and its row has "II. Andante cantabile con moto". On Dec 26,
/// 2026 that was so on Apple's pages for each of the 1,057 tracks that 33 albums list under a work
/// with a shorter name, and Play Next had not found the one it was tried with.
public struct TrackRow: Equatable, Sendable {
    /// The whole title, as Apple's search or Music's scripting has it.
    public let title: String
    /// In seconds. Nil when it is not known.
    public let duration: Double?

    public init(title: String, duration: Double? = nil) {
        self.title = title
        self.duration = duration
    }

    /// True when the row is the track's. It is when it has the track's title. It is as well when it
    /// has what follows the work's name in the title, and a second mark. That is needed because a
    /// third of those tracks share their name with another of the same album, as "I. Allegro" does,
    /// and the row that was selected before may be that one. The mark is the track's time. Where no
    /// time can be compared, it is that the row was not selected with that name before Music was told
    /// to show the track.
    public func isShown(by row: SelectedRow) -> Bool {
        if row.texts.contains(where: { Titles.compare($0, title) != .different }) { return true }
        guard hasTheName(row.texts) else { return false }
        return hasTheTime(row.texts) ?? !hasTheName(row.before ?? [])
    }

    private func hasTheName(_ texts: [String]) -> Bool { texts.contains { Titles.followsTheWork($0, in: title) } }

    /// Whether a time among the texts is the track's, or nil where there is none or the track's is
    /// not known. A list has whole seconds, and may have them cut or rounded.
    private func hasTheTime(_ texts: [String]) -> Bool? {
        let times = texts.compactMap(Titles.seconds)
        guard let duration, !times.isEmpty else { return nil }
        return times.contains { abs($0 - duration) <= 1 }
    }

    /// For the helper's log, when none of the selected rows is the track's: what they have of it, and
    /// how long their texts are. None of their words is said.
    public func account(of rows: [SelectedRow]) -> String {
        guard !rows.isEmpty else { return "no list has one row selected" }
        return rows.map { row in
            let texts = row.texts.isEmpty ? "no text" : "texts of " + row.texts.map { String($0.count) }.joined(separator: ", ") + " characters"
            let name = hasTheName(row.texts) ? "what follows the work's name" : "another name"
            let time = hasTheTime(row.texts).map { $0 ? "the track's time" : "another time" } ?? "no time to go by"
            return "a row \(row.before == nil ? "" : "selected before ")with \(texts) has \(name) and \(time)"
        }.joined(separator: "; ")
    }
}
