// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What reads the picture of the track that plays from Music's own Remote service, which Apple's
/// Remote app has its pictures from.
///
/// It is for a track of Apple Music's catalog whose cover Apple's search service does not give.
/// Music's scripting has a picture for such a track as well, and it can be the one of the track
/// before. That was known of a track that is put next. On Dec 25, 2026 it was so for a track of a
/// station too, and still so nearly three minutes into it, while the Remote service gave the
/// track's own cover.
public protocol PlayingPictureReading {
    /// The picture, when the track that plays is `track` before it is asked for and after. Where
    /// Music does not answer, it throws an `UpNextFailure`.
    func playingPicture(of track: TrackInfo) throws -> PictureTiming.Answer
}

extension TrackInfo {
    /// Whether what goes by `title` and `album` at Music's Remote service is this track: the title
    /// is the same, and so is the album where both have one, with case, accents and spacing set
    /// aside. The service numbers its tracks otherwise than Music's scripting does, so there is no
    /// number to go by.
    public func goes(by title: String, on album: String) -> Bool {
        let mine = (title: Titles.normalized(self.title), album: Titles.normalized(self.album))
        let its = (title: Titles.normalized(title), album: Titles.normalized(album))
        guard !mine.title.isEmpty, mine.title == its.title else { return false }
        return mine.album == its.album || mine.album.isEmpty || its.album.isEmpty
    }
}
