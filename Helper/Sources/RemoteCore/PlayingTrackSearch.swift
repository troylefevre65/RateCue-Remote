// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Finds the track Music plays among the songs Apple's search service gives for its words.
///
/// The helper knows the cover of a track of the catalog from the album it looked up to list it, to
/// play it or to put it next, and it keeps that in memory alone. A helper that was started again
/// has forgotten it, and a track chosen at the Mac was never looked up. On Dec 24, 2026 a track put
/// next at 3:05 PM played at 3:09 PM with another album's cover, because the helper had been
/// replaced at 3:07 PM: it asked Music, and Music gives a track put next the cover of what played
/// as it was put in. Music's scripting names nothing of the catalog for such a track, no number
/// and no address. So the track is asked for by its words, which the owner allowed that afternoon.
public enum PlayingTrackSearch {
    /// The longest text the search service is sent, as for a search a handset asks for.
    public static let longestText = 200

    /// What the search service is asked: the track's title, its artist and its album, as Music has
    /// them. Nil for a track Music has no title or no album for, which no answer could be held to.
    public static func text(for track: TrackInfo) -> String? {
        let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let album = track.album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !album.isEmpty else { return nil }
        let words = [title, track.artist.trimmingCharacters(in: .whitespacesAndNewlines), album].filter { !$0.isEmpty }
        return String(words.joined(separator: " ").prefix(longestText))
    }

    /// The song that is the track: one with the same title on an album of the same name, with case,
    /// accents and spacing set aside, and with a cover named. Of several, one by the same artist is
    /// taken before one by another, and then the one nearest in length. Nil when there is none: a
    /// song of the same title on another album has another cover.
    public static func match(_ track: TrackInfo, among found: [CatalogTrack]) -> CatalogTrack? {
        let title = Titles.normalized(track.title)
        let album = Titles.normalized(track.album)
        guard !title.isEmpty, !album.isEmpty else { return nil }
        var same = found.filter {
            $0.artworkURL != nil && Titles.normalized($0.title) == title && Titles.normalized($0.album) == album
        }
        let artist = Titles.normalized(track.artist)
        let bySameArtist = same.filter { Titles.normalized($0.artist) == artist }
        if !artist.isEmpty, !bySameArtist.isEmpty { same = bySameArtist }
        guard let length = track.duration else { return same.first }
        // The first of those equally near stays first, as the service ranked them.
        return same.enumerated().min { one, other in
            let near = (abs((one.element.duration ?? .infinity) - length), abs((other.element.duration ?? .infinity) - length))
            return near.0 == near.1 ? one.offset < other.offset : near.0 < near.1
        }?.element
    }

    /// What the search service is asked when none of the songs it gave is the track: the artist and
    /// the album. The cover wanted is the album's, and the service may have the track's title in
    /// other words. On Dec 25, 2026 it gave six songs for "Freddie Freeloader (feat. John Coltrane)"
    /// with its artist and its album, and none was it, and it had the album for the artist and the
    /// album alone. Nil for a track with no artist or no album, which no album could be held to.
    public static func albumText(for track: TrackInfo) -> String? {
        let words = [track.artist, track.album].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard words.allSatisfy({ !$0.isEmpty }) else { return nil }
        return String(words.joined(separator: " ").prefix(longestText))
    }

    /// The album the track is on: one of the same name and by the same artist, with a cover named.
    /// Where none is by just that artist, one by an artist who is named among the track's is taken:
    /// a track by two is mostly on the album of one of them. An album of the same name by somebody
    /// else is another album, as with "Greatest Hits", and is not taken.
    public static func album(of track: TrackInfo, among found: [CatalogAlbumSummary]) -> CatalogAlbumSummary? {
        let artist = Titles.normalized(track.artist)
        let album = Titles.normalized(track.album)
        guard !artist.isEmpty, !album.isEmpty else { return nil }
        let same = found.filter { $0.artworkURL != nil && Titles.normalized($0.title) == album }
        return same.first { Titles.normalized($0.artist) == artist }
            ?? same.first { stands(Titles.normalized($0.artist), in: artist) }
    }

    /// The albums of a name whoever they are by, as the service gave them, and five at most: their
    /// songs are asked for in one question, which gives 200.
    public static func albumsByAnybody(named name: String, among found: [CatalogAlbumSummary]) -> [Int] {
        let name = Titles.normalized(name)
        guard !name.isEmpty else { return [] }
        return Array(found.lazy.filter { Titles.normalized($0.title) == name }.map(\.albumID).prefix(5))
    }

    /// The song that is the track among those of such albums: one of the same title by the same artist.
    /// One by anybody else may be on an album that only has the other's name.
    public static func song(_ track: TrackInfo, on albums: [CatalogTrack]) -> CatalogTrack? {
        let artist = Titles.normalized(track.artist)
        guard !artist.isEmpty else { return nil }
        return match(track, among: albums.filter { Titles.normalized($0.artist) == artist })
    }

    /// Whether the service gave another album of that name by the same artist. Which of the two has a
    /// track is then not to be told from the artist and the album.
    public static func hasNamesake(_ album: CatalogAlbumSummary, among found: [CatalogAlbumSummary]) -> Bool {
        let (title, artist) = (Titles.normalized(album.title), Titles.normalized(album.artist))
        return found.contains { $0.albumID != album.albumID && Titles.normalized($0.title) == title && Titles.normalized($0.artist) == artist }
    }

    /// The artist of the track among those the service found for the artist's name, whose own list
    /// of albums has the album where no search gives it. The service leaves out of its searches
    /// some albums that it has. On Dec 25, 2026 it gave eleven songs for a track with its artist and
    /// its album, and none was it, and no album at all for the artist and the album, and the album
    /// was in the artist's list, with its cover. An artist of just that name is taken first, and
    /// then one who is named among the track's, as for an album.
    public static func artist(of track: TrackInfo, among found: [CatalogArtistSummary]) -> CatalogArtistSummary? {
        let artist = Titles.normalized(track.artist)
        guard !artist.isEmpty else { return nil }
        return found.first { Titles.normalized($0.name) == artist } ?? found.first { stands(Titles.normalized($0.name), in: artist) }
    }

    /// Whether `name` stands in `line` by itself: with no letter and no digit right before it or
    /// after it, so that a band called "Air" is not found in "Fairport Convention".
    private static func stands(_ name: String, in line: String) -> Bool {
        guard !name.isEmpty else { return false }
        var from = line.startIndex
        while let range = line.range(of: name, range: from..<line.endIndex) {
            let before = range.lowerBound == line.startIndex ? nil : line[line.index(before: range.lowerBound)]
            let after = range.upperBound == line.endIndex ? nil : line[range.upperBound]
            if ![before, after].contains(where: { $0.map { $0.isLetter || $0.isNumber } ?? false }) { return true }
            from = line.index(after: range.lowerBound)
        }
        return false
    }
}
