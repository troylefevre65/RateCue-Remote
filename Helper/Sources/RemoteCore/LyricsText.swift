// SPDX-License-Identifier: GPL-3.0-only

/// Reads the words of a track out of a text: with the times that a file of the kind `.lrc` gives
/// each line, or without any.
///
/// Seen at LRCLIB on Dec 28, 2026, in its answers for nine well-known songs: every line was
/// `[mm:ss.xx] words`, with two digits after the point and one space after the bracket. The lines
/// stood in the order of their times, and no time came twice. A stretch with no singing was a line
/// with a time and nothing after it, one to fourteen of them in a song. Nothing else was in those
/// texts: no line that names an artist or an album, no time inside a line, and no line with two
/// times. What such a file may have beyond that is read here all the same, since anybody can hand
/// LRCLIB a text.
public enum LyricsText {
    /// The most lines that are read. The longest of the nine had 72.
    public static let mostLines = 2_000
    /// The most letters of a line. The longest of the nine had 84.
    public static let longestLine = 400

    /// Words with their times, in the order of the times. Empty where the text has no line with a
    /// time and words.
    ///
    /// - A line may have several times before it, and then stands at each of them.
    /// - A time inside a line, `<mm:ss.xx>`, which is there for a single word, is taken out.
    /// - A line with no time stands at the time of the line before it. Before the first time it is
    ///   left out, and so is one that is nothing but a pair of brackets, as `[ar:somebody]`.
    /// - Of several stretches with no singing that follow one another the first is kept.
    public static func timed(_ text: String) -> [Lyrics.Line] {
        var lines: [Lyrics.Line] = []
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var rest = raw.drop(while: isRoom)
            var times: [Double] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]"), let time = seconds(rest[rest.index(after: rest.startIndex)..<close]) {
                times.append(time)
                rest = rest[rest.index(after: close)...].drop(while: isRoom)
            }
            if times.isEmpty {
                let words = clean(rest)
                guard !words.isEmpty, !(words.first == "[" && words.last == "]"), let before = lines.last?.at else { continue }
                lines.append(Lyrics.Line(at: before, text: words))
            } else {
                let words = clean(withoutTimes(rest))
                lines.append(contentsOf: times.map { Lyrics.Line(at: $0, text: words) })
            }
            // Twice as many as are kept, since stretches with no singing are yet to be put together.
            if lines.count >= mostLines * 2 { break }
        }
        // Two at one time stay in the order they came in, which `sorted` alone does not promise.
        let sorted = lines.enumerated().sorted { ($0.element.at ?? 0, $0.offset) < ($1.element.at ?? 0, $1.offset) }.map(\.element)
        var kept: [Lyrics.Line] = []
        for line in sorted where !(line.text.isEmpty && kept.last?.text.isEmpty == true) {
            kept.append(line)
        }
        guard kept.contains(where: { !$0.text.isEmpty }) else { return [] }
        return Array(kept.prefix(mostLines))
    }

    /// Words without times, line by line. An empty line is the room between two verses: several of
    /// them are one, and none stands at either end. Empty where the text has no words.
    public static func plain(_ text: String) -> [Lyrics.Line] {
        var lines: [Lyrics.Line] = []
        for raw in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let words = clean(raw)
            if !words.isEmpty {
                lines.append(Lyrics.Line(text: words))
            } else if lines.last?.text.isEmpty == false {
                lines.append(Lyrics.Line(text: ""))
            }
            if lines.count >= mostLines { break }
        }
        while lines.last?.text.isEmpty == true { lines.removeLast() }
        return lines
    }

    /// A time as it stands between two brackets: minutes, a colon, two digits of seconds, and after
    /// a point up to three digits more. Nil for anything else, as for `ar:somebody`.
    static func seconds(_ tag: Substring) -> Double? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...3).contains(parts[0].count), parts[0].allSatisfy(isDigit), let minutes = Int(parts[0]) else { return nil }
        let rest = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(rest.count), rest[0].count == 2, rest[0].allSatisfy(isDigit), let whole = Int(rest[0]), whole < 60 else { return nil }
        guard rest.count == 2 else { return Double(minutes * 60 + whole) }
        guard (1...3).contains(rest[1].count), rest[1].allSatisfy(isDigit) else { return nil }
        // Read as one number, so that it is the same one that a remote reads out of the answer.
        return Double("\(minutes * 60 + whole).\(rest[1])")
    }

    /// The text without the times that stand inside it, each between `<` and `>`.
    static func withoutTimes(_ text: Substring) -> String {
        var out = ""
        var rest = text
        while let open = rest.firstIndex(of: "<") {
            out += rest[..<open]
            let after = rest[rest.index(after: open)...]
            if let close = after.firstIndex(of: ">"), seconds(after[..<close]) != nil {
                rest = after[after.index(after: close)...]
            } else {
                out.append("<")
                rest = after
            }
        }
        return out + rest
    }

    /// A line as it is shown: with one space wherever there was room of any kind, none at either
    /// end, nothing that is no letter, and no longer than a line may be.
    static func clean<Text: StringProtocol>(_ text: Text) -> String {
        var out = ""
        var isApart = false
        for character in text {
            if isRoom(character) {
                isApart = !out.isEmpty
            } else {
                if isApart { out.append(" ") }
                isApart = false
                out.append(character)
            }
        }
        return String(out.prefix(longestLine))
    }

    /// Room between words, and what is no letter at all: a control character, and the mark that
    /// some programs put at the beginning of a text.
    private static func isRoom(_ character: Character) -> Bool {
        character.isWhitespace || character.unicodeScalars.allSatisfy { $0.properties.generalCategory == .control || $0 == "\u{FEFF}" }
    }

    private static func isDigit(_ character: Character) -> Bool {
        ("0"..."9").contains(character)
    }
}
