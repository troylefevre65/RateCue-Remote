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
}
