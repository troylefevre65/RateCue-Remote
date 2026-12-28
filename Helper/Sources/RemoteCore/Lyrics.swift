// SPDX-License-Identifier: GPL-3.0-only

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
    /// a time, on a queue that nothing else waits for. Given up as soon as `wanted` says no, which is
    /// when Music has gone on to another track.
    func lyrics(of track: SungTrack, while wanted: () -> Bool) -> LyricsAnswer
}
