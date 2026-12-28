// SPDX-License-Identifier: GPL-3.0-only

/// The covers of what the listener chose from Apple Music's lines on this device: a song played or
/// put next, and the tracks of an album played from its top. Each is kept under the song's title, its
/// artist and its album, with the name the helper gave the line for its cover.
///
/// It is here because Music gives a track that was put next the cover of what played as it was put
/// in, and goes on giving it. The helper mends that for a track whose album it looked up, and a helper
/// that was started again has looked nothing up. A cover's name stays good. So when the state has a
/// track with the words of a line that was chosen, the app asks for the picture by that line's cover,
/// and not by the track's own name, under which the helper may give Music's.
///
/// The words have to be the same, but for capitals and spaces. A track that Music has in other words
/// is asked about by its own name. So is one chosen from the library or from a playlist, whose line
/// names no cover: its picture is the one Music holds.
///
/// It holds no file. `written` gives what is kept as text and `read` takes it back, so that the app
/// can keep it on the device: a track put next may come to play after the system has closed the app.
public final class ChosenCovers {
    private let most: Int
    /// Each song's words with its cover's name, the one chosen or played longest ago first.
    private var named: [(words: String, cover: String)] = []

    public init(most: Int = ChosenCovers.most) { self.most = most }

    /// These lines were chosen. Each song among them that names a cover is kept, and the rest are not.
    /// True when one was kept.
    @discardableResult
    public func chose(_ lines: [Entry]) -> Bool {
        var kept = false
        for line in lines where line.kind == .song {
            guard let cover = line.artwork?.nonEmpty, !cover.contains(where: { $0 == Self.field || Self.ends.contains($0) }),
                  let words = Self.words(line.title, line.artist, line.album ?? "") else { continue }
            keep(words, cover)
            kept = true
        }
        return kept
    }

    /// The cover's name for a track with these words. Nil when no line that was chosen had them.
    public func of(_ title: String, by artist: String, on album: String) -> String? {
        guard let words = Self.words(title, artist, album), let cover = named.first(where: { $0.words == words })?.cover else { return nil }
        keep(words, cover)
        return cover
    }

    /// Keeps a song as the one chosen or played last.
    private func keep(_ words: String, _ cover: String) {
        named.removeAll { $0.words == words }
        named.append((words, cover))
        if named.count > most { named.removeFirst() }
    }

    /// The pairing is another, or there is none. A name is one helper's.
    public func forget() { named = [] }

    /// What is kept, as text: a line for each song, the one chosen or played longest ago first.
    public func written() -> String { named.map { "\($0.cover)\(Self.field)\($0.words)\n" }.joined() }

    /// Takes back what `written` gave. A line that is not one of its lines is passed over.
    public func read(_ text: String) {
        for line in text.split(whereSeparator: Self.ends.contains) {
            let parts = line.split(separator: Self.field, omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 4, !parts[0].isEmpty, let words = Self.words(parts[1], parts[2], parts[3]) else { continue }
            keep(words, parts[0])
        }
    }

    /// Nil for words that tell too little to go by: a track with no title or with no album.
    private static func words(_ title: String, _ artist: String, _ album: String) -> String? {
        let parts = [title.plain, artist.plain, album.plain]
        return parts[0].isEmpty || parts[2].isEmpty ? nil : parts.joined(separator: String(field))
    }

    /// How many songs are kept. The one that was chosen or played longest ago gives way.
    public static let most = 200

    /// Between the parts of a line of `written`. No word has one in it: a word's spaces are made plain
    /// ones.
    private static let field: Character = "\t"
    /// What ends a line. A return and a line feed together are one character here.
    private static let ends: Set<Character> = ["\n", "\r", "\r\n"]
}
