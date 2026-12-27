// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Puts the originals into the answer to a search of the catalog.
///
/// Apple's public search service leaves out every song and every album that Apple marks explicit,
/// whatever way it is asked. On Dec 26, 2026 it gave 445 songs for 18 well-known ones that have such
/// an original, and not one of them was marked so. It gives the clean edition where there is one, and
/// otherwise songs of the same name by others. Its lists of an artist's songs and of an artist's
/// albums have the originals. So the lists of the artists who stand in an answer are asked for, and
/// what was looked for in them goes into the answer.
///
/// Nothing here asks anybody anything: it says whose lists are wanted, and puts them to use.
public enum Originals {
    /// How many artists' lists one search asks for. One question to the service has them all.
    public static let artistsAsked = 3
    /// How far down an answer a clean edition may stand and have its original looked for by its album.
    static let lookedForByAlbum = 10

    /// The artists whose whole name was typed, somewhere in the text, each once.
    public static func named(in text: String, of artists: [CatalogArtistSummary]) -> [CatalogArtistSummary] {
        let typed = TypedText(text)
        var named: [CatalogArtistSummary] = []
        for artist in artists where typed.names(artist.name) && !isVarious(artist.name) && !named.contains(where: { $0.artistID == artist.artistID }) {
            named.append(artist)
        }
        return named
    }

    /// Whether the text has this name in it, and whether the two are one name: "Offspring" and "The Offspring".
    public static func names(_ text: String, _ artist: String) -> Bool { TypedText(text).names(artist) }
    public static func isNamed(_ artist: String, _ name: String) -> Bool { TypedText(name).isJustTheName(of: artist) }

    /// The artists of an answer's lines, as far as each has a number.
    public static func artists<Line: CatalogLine>(of found: [Line]) -> [CatalogArtistSummary] {
        found.compactMap { line in line.artistID.map { CatalogArtistSummary(artistID: $0, name: line.artist) } }
    }

    /// The artist whom the covers in an answer name as the one of the original, the most of them where
    /// they differ: "Shout (Made Famous by The Loud Ones) [Karaoke Version]", "Shout (The Loud Ones
    /// Cover)". A song that is known for its explicit original has such covers mostly, and the answer
    /// may have nothing of the original's artist but their names for it.
    public static func credited<Line: CatalogLine>(in found: [Line]) -> String? {
        var names: [(name: String, times: Int)] = []
        for name in found.compactMap({ credit(in: $0.title) }) {
            if let known = names.firstIndex(where: { Titles.normalized($0.name) == Titles.normalized(name) }) {
                names[known].times += 1
            } else {
                names.append((name, 1))
            }
        }
        return names.max { $0.times < $1.times }?.name
    }

    private static let credits = ["made famous by ", "originally performed by ", "originally recorded by ", "in the style of ", "tribute to "]

    static func credit(in title: String) -> String? {
        for part in title.split(whereSeparator: { "()[]".contains($0) }).dropFirst() {
            for credit in credits {
                guard let words = part.range(of: credit, options: .caseInsensitive) else { continue }
                let name = part[words.upperBound...].trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { return name }
            }
            if let cover = part.range(of: " cover", options: [.caseInsensitive, .backwards, .anchored]) { return String(part[..<cover.lowerBound]) }
        }
        return nil
    }

    /// Whether the text may name an artist of whom the answer has nothing, as it is where all of the
    /// artist's songs with these words are explicit. Where a line has the text for its title, that is
    /// what was typed.
    public static func mayNameAnother<Line: CatalogLine>(_ text: String, than found: [Line]) -> Bool {
        let text = Titles.normalized(text)
        return !found.contains { Titles.normalized($0.title) == text }
    }

    /// Whether it is these artists, whose names are in the text, that the text means. Many a song has a
    /// title that is somebody's name as well: that one is meant where the first line is by them.
    public static func areMeant<Line: CatalogLine>(_ named: [CatalogArtistSummary], by text: String, in found: [Line]) -> Bool {
        !named.isEmpty && (mayNameAnother(text, than: found) || named.contains { $0.artistID == found.first?.artistID })
    }

    /// The artists whose lists have what `found` left out: those `named` in the text that was typed,
    /// and those of the clean editions found. Where the text names nobody, those of the first songs
    /// or albums as well: a song with no clean edition is left out without a trace, and mostly
    /// another by its artist is there.
    public static func artists<Line: CatalogLine>(whoseListsHave found: [Line], named: [CatalogArtistSummary]) -> [Int] {
        var artists: [Int] = []
        for artist in named + self.artists(of: found.filter { $0.edition == .clean }) + (named.isEmpty ? self.artists(of: found) : []) {
            guard !artists.contains(artist.artistID), !isVarious(artist.name) else { continue }
            artists.append(artist.artistID)
            if artists.count == artistsAsked { break }
        }
        return artists
    }

    /// What was found, with the originals in it. `lists` has each artist's list, in the order the
    /// service gave it, and `more` are originals that were found another way.
    ///
    /// An original stands in the place of its clean edition, and the clean edition goes to the end:
    /// a fifth of the answer is kept for those that were found first. An original with no clean
    /// edition in the answer is put in when it has every word that was typed, and stands by its
    /// artist's others. When the artist was named, all that have every word go ahead of everybody
    /// else's, in the order of the artist's list, which has the best known first: the service ranks a
    /// clean edition far lower than its original would be. So it is with an artist whom the covers
    /// credit, whose number is `credited`. Where the artist's name is all that was typed, songs by
    /// somebody else that the artist takes part in are not put in.
    public static func placed<Line: CatalogLine>(
        in found: [Line], from lists: [Int: [Line]], and more: [Line] = [], for text: String, credited: Int? = nil, limit: Int
    ) -> [Line] {
        let typed = TypedText(text)
        var places: [Int: (artist: Int, place: Int)] = [:]
        // The artists in one order, whatever order a dictionary has them in.
        for (artist, list) in lists.sorted(by: { $0.key < $1.key }) {
            for (place, line) in list.enumerated() where places[line.number] == nil { places[line.number] = (artist, place) }
        }
        // One that was found another way comes after all of its artist's list.
        let after = lists.values.map(\.count).max() ?? 0
        for (place, line) in more.enumerated() where places[line.number] == nil {
            if let artist = line.artistID { places[line.number] = (artist, after + place) }
        }
        let originals = originals(in: lists, and: more)
        // Whoever was named may have nothing in the answer, and is in the lists then.
        let everybody = artists(of: found) + artists(of: lists.sorted { $0.key < $1.key }.flatMap(\.value))
        let named = Set(everybody.filter { typed.names($0.name) || $0.artistID == credited }.map(\.artistID))
        let alone = Set(everybody.filter { typed.isJustTheName(of: $0.name) }.map(\.artistID))

        var answer: [Line] = [], clean: [Line] = []
        var there = Set(found.map(\.number))
        for line in found {
            guard let original = original(of: line, among: originals) else {
                answer.append(line)
                continue
            }
            clean.append(line)
            // One that is placed by its artist's list has its turn below.
            if let place = places[original.number], named.contains(place.artist), typed.isHeld(by: original.names) { continue }
            if there.insert(original.number).inserted { answer.append(original) }
        }

        /// Whether `line` stays before the one to be placed: it is by the same artist, stands before
        /// it in the artist's own list, and has every word that was typed as well.
        func isAhead(_ line: Line, of place: (artist: Int, place: Int)) -> Bool {
            places[line.number].map { $0.artist == place.artist && $0.place < place.place } ?? false && typed.isHeld(by: line.names)
        }
        for original in originals where !there.contains(original.number) && typed.isHeld(by: original.names) {
            guard let place = places[original.number], !alone.contains(place.artist) || original.artistID == place.artist else { continue }
            // A compilation's copy of a song that is there from an album of its artist's says nothing new.
            if original.isOnACompilation, originals.contains(where: { !$0.isOnACompilation && isSame($0, original) }) { continue }
            let at: Int
            if named.contains(place.artist) {
                at = answer.firstIndex { !isAhead($0, of: place) } ?? answer.count
            } else {
                let theirs = answer.indices.filter { answer[$0].artistID == place.artist || places[answer[$0].number]?.artist == place.artist }
                at = theirs.first { !isAhead(answer[$0], of: place) } ?? theirs.last.map { $0 + 1 } ?? answer.count
            }
            answer.insert(original, at: at)
            there.insert(original.number)
        }
        let limit = max(limit, 0)
        let kept = min(clean.count, max(1, limit / 5), limit)
        return Array((answer.prefix(limit - kept) + clean).prefix(limit))
    }

    /// The clean editions near the top of an answer that have every word that was typed, where the
    /// lists have no original with these words. The list of an artist's songs ends somewhere, and an
    /// artist may have a thousand.
    public static func lackingTheirs<Line: CatalogLine>(in found: [Line], from lists: [Int: [Line]], for text: String) -> [Line] {
        let typed = TypedText(text)
        let originals = originals(in: lists, and: [])
        guard !originals.contains(where: { typed.isHeld(by: $0.names) }) else { return [] }
        return found.prefix(lookedForByAlbum).filter {
            $0.edition == .clean && typed.isHeld(by: $0.names) && original(of: $0, among: originals) == nil
        }
    }

    /// Whether more songs are to be asked for of an artist who was named: where nothing that was found
    /// has every word that was typed and no list has an original with them. It is then a song far down
    /// in the artist's list, or none.
    public static func wantsMore<Line: CatalogLine>(for text: String, than found: [Line], and lists: [Int: [Line]]) -> Bool {
        let typed = TypedText(text)
        return !(found + originals(in: lists, and: [])).contains { typed.isHeld(by: $0.names) }
    }

    /// The albums that are the originals of the albums these songs are on, each once.
    public static func albums(ofTheOriginalsOf songs: [CatalogTrack], among albums: [CatalogAlbumSummary]) -> [Int] {
        var found: [Int] = []
        for song in songs {
            let artist = Titles.normalized(song.albumArtist ?? song.artist)
            for album in albums where album.edition == .explicit && !found.contains(album.albumID) {
                if isTheTitle(song.album, of: album.title), Titles.normalized(album.artist) == artist { found.append(album.albumID) }
            }
        }
        return Array(found.prefix(artistsAsked))
    }

    private static func originals<Line: CatalogLine>(in lists: [Int: [Line]], and more: [Line]) -> [Line] {
        (lists.sorted { $0.key < $1.key }.flatMap(\.value) + more).filter { $0.edition == .explicit && $0.streamable }
    }

    /// The original of a clean edition: the nearest to it of those that can be. Nil for a line that
    /// is no clean edition.
    private static func original<Line: CatalogLine>(of line: Line, among originals: [Line]) -> Line? {
        guard line.edition == .clean else { return nil }
        var nearest: (line: Line, by: Double)?
        for original in originals {
            guard let distance = original.distance(toItsCleanEdition: line) else { continue }
            if distance < nearest?.by ?? .infinity { nearest = (original, distance) }
        }
        return nearest?.line
    }

    private static func isSame<Line: CatalogLine>(_ one: Line, _ other: Line) -> Bool {
        Titles.normalized(one.title) == Titles.normalized(other.title) && Titles.normalized(one.artist) == Titles.normalized(other.artist)
    }

    /// Whether the title of a clean edition is that of the original: the same, or the same with stars
    /// for some letters of a word. A word with stars is held against the original's by what stands
    /// before the first star and after the last. No pattern is made of it: one with ten stars in a
    /// row takes a regular expression longer than anybody waits.
    static func isTheTitle(_ clean: String, of original: String) -> Bool {
        let clean = Titles.normalized(clean).split(separator: " "), original = Titles.normalized(original).split(separator: " ")
        return clean.count == original.count && zip(clean, original).allSatisfy { word, whole in
            guard let first = word.firstIndex(of: "*"), let last = word.lastIndex(of: "*") else { return word == whole }
            let start = word[..<first], end = word[word.index(after: last)...]
            return whole.count > start.count + end.count && whole.hasPrefix(start) && whole.hasSuffix(end)
        }
    }

    static func isVarious(_ artist: String) -> Bool { Titles.normalized(artist) == "various artists" }
}

/// A song or an album of the catalog, as far as its original is found and placed by it.
public protocol CatalogLine {
    var number: Int { get }
    var title: String { get }
    var artist: String { get }
    var artistID: Int? { get }
    var edition: Edition? { get }
    var streamable: Bool { get }
    var isOnACompilation: Bool { get }
    /// All that names it, which a search finds it by.
    var names: [String] { get }
    /// How far this one is from the clean edition `clean`, whose original it can be. Nil when it can
    /// not: another song, or another album.
    func distance(toItsCleanEdition clean: Self) -> Double?
}

extension CatalogTrack: CatalogLine {
    public var number: Int { trackID }
    public var names: [String] { [title, artist, album] }
    public var isOnACompilation: Bool { albumArtist.map(Originals.isVarious) ?? false }

    /// The same title by the same artist, which a clean edition may have with stars in it: on the
    /// album of the same name, or anywhere where it is about as long, so that a concert's is not
    /// taken for the studio's. The nearest in length is the nearest.
    public func distance(toItsCleanEdition clean: CatalogTrack) -> Double? {
        guard artistID == clean.artistID || Titles.normalized(artist) == Titles.normalized(clean.artist),
              Originals.isTheTitle(clean.title, of: title) else { return nil }
        let apart: Double = if let duration, let other = clean.duration { abs(duration - other) } else { 0 }
        if Originals.isTheTitle(clean.album, of: album) { return apart }
        return apart <= 10 ? (isOnACompilation ? 2_000 : 1_000) + apart : nil
    }
}

extension CatalogAlbumSummary: CatalogLine {
    public var number: Int { albumID }
    public var streamable: Bool { true }
    public var isOnACompilation: Bool { false }
    public var names: [String] { [title, artist] }

    /// An album of the same name by the same artist. The nearest has the most nearly as many tracks.
    public func distance(toItsCleanEdition clean: CatalogAlbumSummary) -> Double? {
        guard artistID == clean.artistID || Titles.normalized(artist) == Titles.normalized(clean.artist),
              Originals.isTheTitle(clean.title, of: title) else { return nil }
        guard let trackCount, let other = clean.trackCount else { return 0 }
        return Double(abs(trackCount - other))
    }
}

/// The words somebody typed to search for, and what of the catalog they mean.
struct TypedText {
    /// Words that join others and that a title need not have: "what it is by whom", "one feat. two".
    private static let joining: Set<String> = ["by", "ft", "feat", "featuring", "and"]

    private let words: [Substring]
    /// The letters and figures of each word, without the article and what joins names.
    private let bare: [String]

    init(_ text: String) {
        let typed = LibraryIndex.words(text)
        let telling = typed.filter { !Self.letters($0).isEmpty && !Self.joining.contains(Self.letters($0)) }
        words = telling.isEmpty ? typed : telling
        bare = Self.parts(ofName: text)
    }

    /// True when each word typed begins a word of the names, in any order. A word is looked for with
    /// what it has besides letters and figures and without it, as in the library: "dont" is "Don't".
    func isHeld(by names: [String]) -> Bool {
        guard !words.isEmpty else { return false }
        let held = " " + LibraryIndex.searched(names)
        return words.allSatisfy { word in
            if held.contains(" " + word) { return true }
            let bare = Self.letters(word)
            return !bare.isEmpty && held.contains(" " + bare)
        }
    }

    /// True when the artist's whole name was typed, somewhere in the text: "ac dc" and "acdc" for
    /// "AC/DC", "offspring" for "The Offspring".
    func names(_ artist: String) -> Bool {
        let name = Self.parts(ofName: artist).joined()
        guard !name.isEmpty else { return false }
        return bare.indices.contains { start in
            var so = ""
            for word in bare[start...] {
                so += word
                if so.count >= name.count { break }
            }
            return so == name
        }
    }

    func isJustTheName(of artist: String) -> Bool { !bare.isEmpty && bare.joined() == Self.parts(ofName: artist).joined() }

    private static func letters(_ word: some StringProtocol) -> String { String(word.filter { $0.isLetter || $0.isNumber }) }

    private static func parts(ofName name: String) -> [String] {
        let parts = LibraryIndex.words(name).map { letters($0) }.filter { !$0.isEmpty }
        let telling = parts.filter { $0 != "the" && $0 != "and" }
        return telling.isEmpty ? parts : telling
    }
}
