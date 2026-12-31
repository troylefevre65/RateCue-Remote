// SPDX-License-Identifier: GPL-3.0-only

/// The words of a track, line by line, as the reply to `lyrics` gives them.
///
/// Every line has the time at which it is begun, or none has. A line with a time and no words is a stretch with no singing.
public struct Lyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        /// Where in the track it is begun, in seconds. Nil for words without times.
        public var at: Double?
        public var text: String

        public init(at: Double? = nil, text: String) {
            self.at = at
            self.text = text
        }
    }

    /// Empty where no words are known for the track.
    public var lines: [Line]
    /// Whom the words are from, as it is to stand beside them. Nil where nobody is to be named.
    public var credit: String?
    /// Who had them, for a program to read, as `lrclib`. Nil where the helper did not say.
    public var from: String?
    /// True where whoever had them says that nothing is sung in the track. There are no lines then.
    public var isInstrumental: Bool

    public init(lines: [Line], credit: String? = nil, from: String? = nil, isInstrumental: Bool = false) {
        self.lines = lines
        self.credit = credit
        self.from = from
        self.isInstrumental = isInstrumental
    }

    /// Nil when the answer has no list of lines. A line that is none is left out.
    init?(_ fields: JSONObject) {
        guard let sent = fields.list("lines") else { return nil }
        lines = sent.compactMap(\.asObject).compactMap { line in
            line.text("text").map { Line(at: line.number("at").flatMap { $0 >= 0 ? $0 : nil }, text: $0.trimmed) }
        }
        credit = fields.text("credit")?.trimmed.nonEmpty
        from = fields.text("from")?.trimmed.nonEmpty
        isInstrumental = fields.flag("instrumental") == true
    }
}

/// The words as a page shows them, one row under the other, and which row is sung at a time.
public struct LyricsSheet: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        /// Its place, from 0.
        public let id: Int
        /// Where in the track it is begun, in seconds. Nil for words without times.
        public let at: Double?
        /// Empty for a stretch with no singing, and for the room between two verses of words without times.
        public let text: String
    }

    public let rows: [Row]
    /// True where the rows have times, so that one of them is the one that is sung.
    public let isTimed: Bool
    /// Whom the words are from, where somebody is to be named.
    public let credit: String?
    /// Whose the words are, for the end of them. Nil where they are not from a service that this app knows.
    public let whose: String?

    /// Nil where there are no words to show.
    ///
    /// Words of which some lines have a time are shown by their times, and the lines without one are left out: they are what
    /// stands between, such as an empty line. A stretch with no singing has a row of its own where it is `restsFrom` long, the one
    /// before the first line too, so that it is seen that something comes. A shorter one has none, and the line before it goes on.
    public init?(_ lyrics: Lyrics) {
        let timed = lyrics.lines.filter { $0.at != nil }
        isTimed = timed.contains { !$0.text.isEmpty }
        let lines = isTimed ? Self.timed(timed) : Self.plain(lyrics.lines)
        guard lines.contains(where: { !$0.text.isEmpty }) else { return nil }
        rows = lines.enumerated().map { Row(id: $0.offset, at: $0.element.at, text: $0.element.text) }
        credit = lyrics.credit
        whose = lyrics.from == LyricsWatch.lrclib ? LyricsWatch.whoseOfLRCLIB : nil
    }

    private static func timed(_ lines: [Lyrics.Line]) -> [Lyrics.Line] {
        // Two at one time stay in the order they came in, which `sorted` alone does not promise.
        let sorted = lines.enumerated().sorted { ($0.element.at ?? 0, $0.offset) < ($1.element.at ?? 0, $1.offset) }.map(\.element)
        var rows: [Lyrics.Line] = []
        // Before the first line nothing is sung.
        var rest: Lyrics.Line? = Lyrics.Line(at: 0, text: "")
        for line in sorted {
            guard !line.text.isEmpty else {
                rest = rest ?? line
                continue
            }
            if let since = rest, let from = since.at, let to = line.at, to - from >= restsFrom { rows.append(since) }
            rest = nil
            rows.append(line)
        }
        // How long the music goes on after the last line is not known here. That the singing has ended is.
        if let rest { rows.append(rest) }
        return rows
    }

    /// Several empty lines are one, and none stands at either end.
    private static func plain(_ lines: [Lyrics.Line]) -> [Lyrics.Line] {
        var rows: [Lyrics.Line] = []
        for line in lines where !line.text.isEmpty || rows.last?.text.isEmpty == false { rows.append(Lyrics.Line(text: line.text)) }
        if rows.last?.text.isEmpty == true { rows.removeLast() }
        return rows
    }

    /// The place of the row that is sung at this position in the track. Where two are begun at once it is the first of them, so that both
    /// are read from there down. Nil before the first row, and for words without times.
    public func row(at position: Double) -> Int? {
        guard isTimed, let last = rows.last(where: { ($0.at ?? .infinity) <= position + Self.ahead }) else { return nil }
        return rows.firstIndex { $0.at == last.at }
    }

    /// How long after this position each row comes to its place that has not yet, in seconds, the next one first. A page that looks at
    /// these moments has every row in time. Empty after the last one, and for words without times.
    public func comes(after position: Double) -> [Double] {
        guard isTimed else { return [] }
        return rows.compactMap { row in row.at.map { $0 - Self.ahead - position } }.filter { $0 > 0 }
    }

    /// True for the row that is sung, which is the one at the place `sung`, and for another that is begun with it.
    public func isSung(_ row: Row, with sung: Int?) -> Bool { isTimed && self.row(sung).map { $0.at == row.at } ?? false }

    /// The row at this place. Nil where there is none, as for a place that is from another track's words.
    public func row(_ place: Int?) -> Row? { place.flatMap { rows.indices.contains($0) ? rows[$0] : nil } }

    /// How long a stretch with no singing has to be for a row of its own, in seconds.
    public static let restsFrom = 5.0

    /// How long before its time a row comes to its place, in seconds: about half of what it takes to get there.
    public static let ahead = 0.2
}

/// The moments at which a page with words that go by looks where the music is, in seconds from the first look on: ten times a second, and
/// besides at the moment of each row. By the ten times alone a row came up to a tenth of a second late, and by as much all through a song.
public struct LyricsLooks: Sequence, IteratorProtocol {
    /// How long after the first look each row comes that is still to come, the next one first.
    private var rows: ArraySlice<Double>
    private var beats = 0

    public init(rows: [Double]) { self.rows = rows[...] }

    public mutating func next() -> Double? {
        let beat = Double(beats) / 10
        if let row = rows.first, row < beat {
            rows.removeFirst()
            return row
        }
        beats += 1
        return beat
    }
}
