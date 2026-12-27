// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A row that is selected in a list of Music's window.
public struct SelectedRow: Equatable, Sendable {
    /// What it holds in words: names, times, and what its buttons are called.
    public let texts: [String]
    /// What it held when it was selected already before Music was told to show a track. Nil when it
    /// was not selected then.
    public let before: [String]?
    /// What it was found to be, when it is the row the helper found last.
    public let found: FoundRow?

    public init(texts: [String], before: [String]? = nil, found: FoundRow? = nil) {
        self.texts = texts
        self.before = before
        self.found = found
    }
}

/// What the row the helper found last was found to be.
public struct FoundRow: Equatable, Sendable {
    public let track: TrackRow
    /// What the row held then.
    public let texts: [String]
    /// True when that track is the one asked for now, and false when it was another.
    public let isAskedForAgain: Bool

    public init(track: TrackRow, texts: [String], isAskedForAgain: Bool) {
        self.track = track
        self.texts = texts
        self.isAskedForAgain = isAskedForAgain
    }

    /// Whether a row that holds `now` shows that track still: under a name of the track's, and with
    /// the times it had then. The same place in a list may hold a track of another album by now.
    /// Other words of a row change while it shows the same track, as what its button is called does.
    func isStillShown(by now: [String]) -> Bool {
        track.isNamed(in: now) && now.compactMap(Titles.seconds) == texts.compactMap(Titles.seconds)
    }
}

/// What the row of a track in Music's window is known by.
///
/// Music lists the tracks of a classical work under the work's name, and the row of such a track has
/// only what follows that name. Apple's search calls a track "Symphony No. 1 in C Major, Op. 21: II.
/// Andante cantabile con moto (Live)", and its row has "II. Andante cantabile con moto". On Dec 26,
/// 2026 that was so on Apple's pages for each of the 1,057 tracks that 33 albums list under a work
/// with a shorter name, and Play Next had not found the one it was tried with.
///
/// After the name of a track that Apple marks as clean or as explicit, the row has a space and the
/// mark, as a picture in the same text. That was seen the same day in Apple's own list, filled with
/// made-up tracks. The helper had taken the two characters for a part of the name, so it had refused
/// each such track. `Titles` sets the picture aside.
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
    ///
    /// One row is known without all that: the one the helper found last, for as long as it shows what
    /// it was found for. It is that track's and no other's. An album can have two tracks of one name
    /// and one time, and Music takes a moment to go from one to the other.
    public func isShown(by row: SelectedRow) -> Bool {
        if let found = row.found, found.isStillShown(by: row.texts) { return found.isAskedForAgain }
        if hasTheTitle(row.texts) { return true }
        guard hasTheName(row.texts) else { return false }
        return hasTheTime(row.texts) ?? !hasTheName(row.before ?? [])
    }

    /// Whether one of the texts is a name the track can have in a list.
    func isNamed(in texts: [String]) -> Bool { hasTheTitle(texts) || hasTheName(texts) }

    private func hasTheTitle(_ texts: [String]) -> Bool { texts.contains { Titles.compare($0, title) != .different } }

    private func hasTheName(_ texts: [String]) -> Bool { texts.contains { Titles.followsTheWork($0, in: title) } }

    /// Whether a time among the texts is the track's, or nil where there is none or the track's is
    /// not known. A list has whole seconds, and may have them cut or rounded.
    private func hasTheTime(_ texts: [String]) -> Bool? {
        let times = texts.compactMap(Titles.seconds)
        guard let duration, !times.isEmpty else { return nil }
        return times.contains { abs($0 - duration) <= 1 }
    }

    /// How many characters a text has beside the track's title, when it holds all of that.
    private func moreThanTheTitle(_ texts: [String]) -> Int? {
        let title = Titles.normalized(title)
        return texts.map(Titles.normalized).first { $0.contains(title) }.map { $0.count - title.count }
    }

    /// For the helper's log, when none of the selected rows is the track's: what they have of it, and
    /// how long their texts are. None of their words is said.
    public func account(of rows: [SelectedRow]) -> String {
        guard !rows.isEmpty else { return "no list has one row selected" }
        return rows.map { row in
            let texts = row.texts.isEmpty ? "no text" : "texts of " + row.texts.map { String($0.count) }.joined(separator: ", ") + " characters"
            let name = hasTheTitle(row.texts) ? "the title" : hasTheName(row.texts) ? "what follows the work's name"
                : moreThanTheTitle(row.texts).map { "the title with \($0) more" } ?? "another name"
            let time = hasTheTime(row.texts).map { $0 ? "the track's time" : "another time" } ?? "no time to go by"
            let found = row.found?.isStillShown(by: row.texts) == true ? ", and was found for another track" : ""
            return "a row \(row.before == nil ? "" : "selected before ")with \(texts) has \(name) and \(time)\(found)"
        }.joined(separator: "; ")
    }
}
