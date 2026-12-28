// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// LRCLIB, a public collection of lyrics at lrclib.net: what it is asked for a track, and what its
/// answers mean.
///
/// The owner said on Dec 28, 2026 that the helper may ask it for the words of a track that plays,
/// a track of the owner's own library too. It is told the track's title, its artist, its album and
/// its length, and nothing else: no number of Music's or of Apple's, no cover, and nothing of the
/// Mac or of the listener. It sees the address the request comes from, as any site does. It needs
/// no account and no key.
///
/// By its documentation of that day, `GET /api/get` takes `track_name` and `artist_name`, and
/// recommends `album_name` and `duration`. It answers only where the length is within 2 seconds
/// of its record's, and takes a length of 1 to 3,600 seconds. Where it has no record it answers
/// 404, and may look for the track elsewhere by itself, so that a later asking can find it.
///
/// Tried that day with twelve well-known songs, each named as Apple's public search names it:
/// all twelve were found at the first asking, nine with times for their lines and three as tracks
/// in which nothing is sung. An answer took 0.4 to 0.7 seconds. A length 2 seconds off was found
/// and one 3 seconds longer was not, a title in capitals was found, and a track that does not
/// exist was answered with 404. Of eleven well-known songs by two artists or more, nine were found
/// as they are named, one without its album, and one under the first of its six artists alone.
public enum LRCLIBRecords {
    /// Its name for a program: `from` in what it gives, and what a request lets the helper ask it by.
    public static let name = "lrclib"
    /// The words that stand beside the lyrics on a remote.
    public static let credit = "Lyrics from LRCLIB"
    public static let host = "lrclib.net"
    public static let path = "/api/get"
    /// The lengths it takes a question for, in seconds.
    public static let lengths = 1...3_600
    /// The longest title, artist or album that is sent, as for Apple's search.
    public static let longestText = 200

    /// One question: a track by what stands on its sleeve.
    public struct Question: Equatable, Sendable {
        public var title: String
        public var artist: String
        /// Nil where the album is not named.
        public var album: String?
        /// The track's length, in whole seconds.
        public var seconds: Int

        public init(title: String, artist: String, album: String?, seconds: Int) {
            self.title = title
            self.artist = artist
            self.album = album
            self.seconds = seconds
        }
    }

    /// The questions for a track, in the order they are put, each only where the one before found
    /// no record. First the track as Music names it. Then without its album, since the same
    /// recording stands on other albums too. Then with what stands in brackets taken out of its
    /// title, as "(Remastered)", where there is such a thing. And then under the first of its
    /// artists alone, where it names several. The length is in each of them, so no other recording
    /// of the song is taken for this one.
    ///
    /// Empty for a track that LRCLIB is not asked for: one with no title or no artist, and one whose
    /// length Music did not say or that LRCLIB takes no question for.
    public static func questions(for track: SungTrack) -> [Question] {
        let title = sent(track.title), artist = sent(track.artist), album = sent(track.album)
        guard !title.isEmpty, !artist.isEmpty, let duration = track.duration, duration.isFinite else { return [] }
        let seconds = Int(duration.rounded())
        guard lengths.contains(seconds) else { return [] }
        var questions = [Question(title: title, artist: artist, album: album.isEmpty ? nil : album, seconds: seconds)]
        if !album.isEmpty { questions.append(Question(title: title, artist: artist, album: nil, seconds: seconds)) }
        let bare = withoutBrackets(title)
        if !bare.isEmpty, bare != title { questions.append(Question(title: bare, artist: artist, album: nil, seconds: seconds)) }
        let first = firstArtist(of: artist)
        if first != artist { questions.append(Question(title: bare.isEmpty ? title : bare, artist: first, album: nil, seconds: seconds)) }
        return questions
    }

    /// The first of several artists, as "Somebody" of "Somebody & Somebody Else", of "Somebody,
    /// Another & A Third" and of "Somebody feat. Another". The name as it is where it names one,
    /// and where nothing would be left of it. A band with such a sign in its name is asked for
    /// under its whole name first, and this comes only where that found no record.
    static func firstArtist(of artist: String) -> String {
        var first = artist
        for sign in [" & ", ", ", " feat. ", " feat ", " featuring ", " with ", " and ", " x ", " X "] {
            if let found = first.range(of: sign, options: .caseInsensitive) { first = String(first[..<found.lowerBound]) }
        }
        first = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return first.isEmpty ? artist : first
    }

    /// The address a question is asked at. Every sign that is no letter or digit of ASCII is
    /// written as its bytes: a `+` left as it is would be read as a space, and an `&` as the end
    /// of the name.
    public static func url(for question: Question) -> URL? {
        var fields = [("track_name", question.title), ("artist_name", question.artist)]
        if let album = question.album { fields.append(("album_name", album)) }
        fields.append(("duration", String(question.seconds)))
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.percentEncodedQuery = fields.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }.joined(separator: "&")
        return components.url
    }

    /// What one answer says.
    public enum Reply: Equatable, Sendable {
        /// It has the track: with words, or as one in which nothing is sung.
        case found(Lyrics)
        /// It has no record of the track, or one with no words in it.
        case unknown
        /// It has been asked too often. `seconds` is how long it says to wait, where it says so.
        case limited(seconds: Double?)
        /// Anything else, in words for the helper's log, which name no track.
        case failed(String)
    }

    /// Reads an answer by its status and its body, and `Retry-After` where a 429 has one.
    ///
    /// Of a record the times are taken where it has any, and the words without times where it has
    /// none. Its `lyricsfile`, which can have a time for each word, is not read.
    public static func read(status: Int, body: Data, retryAfter: String? = nil) -> Reply {
        let fields = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        switch status {
        case 200:
            guard let fields, fields["trackName"] != nil || fields["id"] != nil else { return .failed("an answer that is no record") }
            if fields["instrumental"] as? Bool == true { return .found(Lyrics(from: name, credit: credit, lines: [], isInstrumental: true)) }
            let timed = (fields["syncedLyrics"] as? String).map(LyricsText.timed) ?? []
            if !timed.isEmpty { return .found(Lyrics(from: name, credit: credit, lines: timed)) }
            let plain = (fields["plainLyrics"] as? String).map(LyricsText.plain) ?? []
            return plain.isEmpty ? .unknown : .found(Lyrics(from: name, credit: credit, lines: plain))
        case 404:
            // Its own "no such track". Another 404 would mean that the address is wrong.
            return fields?["name"] as? String == "TrackNotFound" ? .unknown : .failed("status 404")
        case 429:
            let seconds = retryAfter.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            return .limited(seconds: seconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil })
        default:
            return .failed("status \(status)")
        }
    }

    /// How long LRCLIB is left alone after a 429: as long as it said and up to three tenths more,
    /// as its documentation asks, a minute where it named no time, and between a second and an
    /// hour whatever it says. `chance` is a number from 0 to 1.
    public static func leftAlone(for seconds: Double?, chance: Double) -> Double {
        let said = min(max(seconds ?? 60, 1), 3_600)
        // To the thousandth first: 20 seconds and a half more of three tenths are 23, and not a hair over it.
        return ((said * (1 + 0.3 * min(max(chance, 0), 1)) * 1_000).rounded() / 1_000).rounded(.up)
    }

    /// The text without what stands in round or square brackets, and with one space where there
    /// were more.
    static func withoutBrackets(_ text: String) -> String {
        var out = ""
        var depth = 0
        for character in text {
            switch character {
            case "(", "[": depth += 1
            case ")", "]": depth = max(depth - 1, 0)
            default: if depth == 0 { out.append(character) }
            }
        }
        return out.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func sent(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestText))
    }

    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
}
