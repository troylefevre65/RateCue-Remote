// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The words of a track, line by line, and where they are from.
public struct Lyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        /// Where in the track it begins, in seconds. Every line has it, or none has.
        public var at: Double?
        /// Empty for a stretch with no singing. Among lines without times it is the room between two verses.
        public var text: String

        public init(at: Double? = nil, text: String) {
            self.at = at
            self.text = text
        }
    }

    /// Who had them, for a program to read: the name of a `LyricsService`.
    public var from: String
    /// Whom they are from, as it is to stand beside them. Nil where nobody is to be named.
    public var credit: String?
    public var lines: [Line]
    /// True where whoever was asked says that nothing is sung in the track. It then has no lines.
    public var isInstrumental: Bool

    public init(from: String, credit: String? = nil, lines: [Line], isInstrumental: Bool = false) {
        self.from = from
        self.credit = credit
        self.lines = lines
        self.isInstrumental = isInstrumental
    }

    /// The most that a remote is given: so many lines, so many characters in one of them, and so many in
    /// all. A song comes nowhere near. A service can have anything.
    static let mostLines = 1_000
    static let longestLine = 400
    static let mostCharacters = 40_000

    /// The words as the protocol has them, whatever a service made of them. No service has to see to it.
    ///
    /// Every line has a time or none has, and lines with times come in their order. Where a line with
    /// words has no time, none keeps its own: a remote would leave that line out, or show it at a wrong
    /// moment. An empty line without a time says nothing among lines that have one. Several empty lines
    /// are one, and words without times have none at either end. Where all of them are empty there are no
    /// words. A line is one line, with nothing in it that is no text.
    public var tidied: Lyrics {
        let credit = credit.map(Self.onOneLine) ?? ""
        var tidy = Lyrics(from: from, credit: credit.isEmpty ? nil : credit, lines: [], isInstrumental: isInstrumental)
        guard !isInstrumental else { return tidy }

        var given = lines.prefix(Self.mostLines).map { line in
            Line(at: line.at.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }, text: Self.onOneLine(line.text))
        }
        guard given.contains(where: { !$0.text.isEmpty }) else { return tidy }
        let isTimed = !given.contains { $0.at == nil && !$0.text.isEmpty }
        if isTimed {
            // Two at one time stay in the order they came in, which `sorted` alone does not promise.
            given = given.filter { $0.at != nil }.enumerated()
                .sorted { ($0.element.at ?? 0, $0.offset) < ($1.element.at ?? 0, $1.offset) }.map(\.element)
        } else {
            given = given.map { Line(text: $0.text) }
        }

        var characters = 0
        for line in given {
            characters += line.text.count
            guard characters <= Self.mostCharacters else { break }
            // With times the first line may be an empty one: it says that the singing has yet to begin.
            let comesAfterAnEmptyOne = tidy.lines.last?.text.isEmpty ?? !isTimed
            if !line.text.isEmpty || !comesAfterAnEmptyOne { tidy.lines.append(line) }
        }
        if !isTimed, tidy.lines.last?.text.isEmpty == true { tidy.lines.removeLast() }
        return tidy
    }

    /// The text without what breaks a line or is no text, and with no room at either end.
    private static func onOneLine(_ text: String) -> String {
        let spaced = text.prefix(longestLine).map { character -> Character in
            let isText = !character.isNewline && !character.unicodeScalars.contains { $0.properties.generalCategory == .control }
            return isText ? character : " "
        }
        return String(spaced).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The words as the reply to `lyrics` has them, a line's time to the hundredth of a second.
    public var json: [String: Any] {
        var fields: [String: Any] = ["from": from]
        fields["lines"] = lines.map { line -> [String: Any] in
            guard let at = line.at else { return ["text": line.text] }
            return ["at": (at * 100).rounded() / 100, "text": line.text]
        }
        if let credit { fields["credit"] = credit }
        if isInstrumental { fields["instrumental"] = true }
        return fields
    }
}

/// The track whose words are looked for. This is all that a service outside the Mac is told of it.
public struct SungTrack: Hashable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    /// How long it is, in seconds. Nil where Music did not say.
    public let duration: Double?

    public init(title: String, artist: String, album: String, duration: Double?) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
    }

    /// The track that Music is on, as the state has it.
    public init(_ track: RemoteState.Track) {
        self.init(title: track.title, artist: track.artist, album: track.album, duration: track.duration)
    }

    /// What its words are kept under. Not Music's number for it: Music gives its numbers anew when it is
    /// opened again, and the words would then stand beside another song.
    public var key: String { [title, artist, album, duration.map { "\($0)" } ?? ""].joined(separator: "\u{1F}") }
}

/// What came of asking for the words of a track.
public enum LyricsAnswer: Equatable, Sendable {
    case words(Lyrics)
    /// It was asked, and has none for this track. That is an answer and no error.
    case noneKnown
    /// It could not be asked, or did not answer. `why` is for the helper's log, and names no track.
    /// `after` is for how many seconds it is to be left alone, where it said so.
    case notNow(why: String, after: Double? = nil)
}

/// A service outside the Mac that has the words of tracks. The tests answer in its place.
public protocol LyricsService {
    /// Its name, for a program: `from` in what it gives, and what a request lets the helper ask it by.
    var name: String { get }

    /// Asks it for the words of a track, and waits for the answer. The helper calls it for one track at
    /// a time, on a queue that nothing else waits for, and keeps what it says. It gives up as soon as
    /// `wanted` says no, which is when Music has gone on to another track, and by itself in time for a
    /// remote, which waits 30 seconds. What it gives up is `notNow`.
    func lyrics(of track: SungTrack, while wanted: () -> Bool) -> LyricsAnswer
}
