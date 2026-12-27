// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The numbers that the albums of the library's tracks have in Apple's store, which is where Apple
/// Music's catalog has them too. By such a number the cover is asked for, and no word of a track is.
///
/// Music's scripting has no such number for any track. Music's own Remote service gives them with the
/// tracks of the library's database, where they are asked for by name. At the Hi-Fi Mac on Dec 26,
/// 2026 that was the whole library in one answer of 56 KB, given within 7 milliseconds, and 252 of
/// its 255 tracks had one. A track that did not come from Apple has none.
public struct LibraryNumbers: Equatable, Sendable {
    /// The library's database, by Music's number for it.
    public let database: Int64
    /// How many tracks Music listed, and how many of them came with an album's number.
    public let tracks: Int
    public let numbered: Int
    /// The album's number for each track by the track's number in the database, with the title it was
    /// listed under. 0 stands for a track that has none, here and in `byWords`.
    private var byItem: [Int64: (title: String, albumID: Int)] = [:]
    /// The same by the track's words.
    private var byWords: [String: Int] = [:]

    /// What Music is asked to give of each track, by the names its service has for them.
    public static let fields = [
        "dmap.itemid", "dmap.itemname", "daap.songartist", "daap.songalbum", "com.apple.itunes.itms-playlistid"
    ].joined(separator: ",")

    /// The number of the library's database, from the answer to `/databases`. That is the one of the
    /// kind 1, `mdbk`, and where none says its kind, the first.
    public static func database(in data: Data) -> Int64? {
        let listed = DMAP.items(in: data)?["avdb"]?.items?["mlcl"]?.items?.filter { $0.code == "mlit" }.compactMap(\.items) ?? []
        let library = listed.first { $0["mdbk"]?.number == 1 } ?? listed.first
        return library?["miid"]?.number.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Reads the answer to `/databases/<database>/items`. Nil when it is no such answer.
    public init?(database: Int64, items data: Data) {
        guard let listing = DMAP.items(in: data)?["adbs"]?.items?["mlcl"]?.items else { return nil }
        self.database = database
        var (tracks, numbered) = (0, 0)
        for track in listing where track.code == "mlit" {
            guard let fields = track.items, let item = fields["miid"]?.number else { continue }
            tracks += 1
            // The store's numbers are counted up, and one of four bytes has no sign.
            let given = fields["aePI"].flatMap { field in field.number.map { field.body.count == 4 ? $0 & 0xFFFF_FFFF : $0 } } ?? 0
            let albumID = given > 0 ? Int(given) : 0
            if albumID > 0 { numbered += 1 }
            let title = fields["minm"]?.text ?? ""
            byItem[item] = (Titles.normalized(title), albumID)
            let words = Self.words(title: title, artist: fields["asar"]?.text ?? "", album: fields["asal"]?.text ?? "")
            if byWords[words] ?? 0 == 0 { byWords[words] = albumID }
        }
        self.tracks = tracks
        self.numbered = numbered
    }

    /// Whether a line of Up Next is a track of the library: by Music's numbers for it, or by its
    /// title, artist and album. A station can play a track that the listener has, and the line's
    /// numbers do not say so.
    public func has(_ line: UpNext.Line) -> Bool {
        if case .library = line.origin { return true }
        return byWords[Self.words(title: line.title, artist: line.artist, album: line.album)] != nil
    }

    /// Whether the track a line has Music's numbers of is among those listed. It is not when it came
    /// into the library since, and may not be when Music was opened again since. True for a line that
    /// is of no database.
    public func lists(_ line: UpNext.Line) -> Bool {
        guard case .library = line.origin else { return true }
        return entry(of: line) != nil
    }

    /// The number of the album the line's track is on. Nil when Music gave none for it.
    public func albumID(of line: UpNext.Line) -> Int? {
        entry(of: line).flatMap { $0 > 0 ? $0 : nil }
    }

    /// The playing track, one of the library, as a line to look its album's number up by. Music's
    /// scripting has other numbers for a track than the service that gave these, so the line is of a
    /// database that has none, and is found by its words.
    public static func line(ofTheLibrary track: TrackInfo) -> UpNext.Line {
        UpNext.Line(title: track.title, artist: track.artist, album: track.album, duration: track.duration, origin: .library(database: 0, item: 0))
    }

    /// What was listed for the line's track, by its number and else by its words. The number holds only
    /// with the title it was listed with: nothing says that Music counts its tracks the same way when
    /// it is opened again, and a wrong number would be a wrong cover.
    private func entry(of line: UpNext.Line) -> Int? {
        if case let .library(database, item) = line.origin, database == self.database, let listed = byItem[item],
           listed.title == Titles.normalized(line.title) { return listed.albumID }
        return byWords[Self.words(title: line.title, artist: line.artist, album: line.album)]
    }

    public static func == (one: Self, other: Self) -> Bool {
        one.database == other.database && one.tracks == other.tracks && one.numbered == other.numbered && one.byWords == other.byWords
            && one.byItem.mapValues(\.albumID) == other.byItem.mapValues(\.albumID)
    }

    private static func words(title: String, artist: String, album: String) -> String {
        [title, artist, album].map(Titles.normalized).joined(separator: "\u{1F}")
    }
}

/// What reads those numbers.
///
/// Music's scripting has none, so this is asked of the service that has Music's list of what comes
/// next. A large library can take Music long, so it is asked on a queue of its own. It is a question,
/// and changes nothing.
public protocol LibraryNumbering {
    func libraryNumbers() throws -> LibraryNumbers
}
