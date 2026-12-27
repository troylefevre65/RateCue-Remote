// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// When Music may be asked for the picture of the track it plays.
///
/// Asked for the picture of a track it has only just begun, Music stops answering everyone for a
/// minute. On the Hi-Fi Mac that happened on Dec 22, 2026 and again on Dec 23, each time with a
/// handset connected at a track's change, which asks for the new picture at once. macOS's log has
/// both. Music's main thread took the question for `raw data of artwork 1 of current track` half a
/// second into the track on the second day, and a second or two in on the first, and wrote nothing
/// more for 62 and for 71 seconds. On the second day it had written "no artwork yet" for that track
/// 2.6 seconds before and again 0.4 seconds before. The helper's own questions went unanswered for
/// that minute, and so did RateCue's, whose Apple events Music took up all at once when it came
/// back. Music's other threads went on, the player's among them.
///
/// At a track's change with nobody asking, the same morning, Music sent on what it was holding back
/// for the picture 0.12 seconds after it wrote that it had none. That is one change: macOS keeps
/// those lines for hours and not for days. So how long Music can need is not measured, and `after`
/// is a margin and not a finding.
///
/// For one kind of track that margin was too short: a track of the library that Music streams from
/// the account's cloud library. With the margin in the helper, Music stopped answering for a minute
/// twice more, on the evening of Dec 23 and on the morning of Dec 24, each time asked for the
/// picture of such a track some five seconds after it had begun. They were two of the 24 such
/// tracks that began with a handset connected from then until Dec 25. None of 78 tracks of the
/// catalog did it, whose pictures Music was asked for in the same way until the covers of those
/// came from Apple. So such a track is given `afterFromTheCloud`, which is a margin again.
///
/// The fifth time was on Dec 25, for such a track that had stood paused for twelve hours. A handset
/// had connected a second before, and the two plays its listener then tapped were not sent. So Music
/// is not asked for the picture of such a track while it does not play. And what counts is how long
/// the track has played, and not where it stands: one that was moved along, or paused and taken up
/// again, has a position far from its start and has only just begun for Music.
///
/// Since that night such a track has its album's cover from Apple, by the number that the album has
/// in Apple's store, and Music is asked for its picture only where that gives none.
///
/// Nor is the picture asked for when the track is about to end. The question would reach Music
/// with the next track begun.
public enum PictureTiming {
    public enum Verdict: Equatable, Sendable {
        /// The track is far enough in, and not at its end.
        case ask
        /// Too soon. In this many seconds the track is far enough in, if it goes on playing.
        case wait(Double)
        /// The track is about to end.
        case ending
    }

    /// How far into a track Music is before the helper asks it for the track's picture, in seconds.
    public static let after = 5.0
    /// The same for a track that Music streams from the account's cloud library.
    public static let afterFromTheCloud = 15.0
    /// How close to its end a track is left alone, in seconds.
    public static let beforeTheEnd = 2.0

    /// `position` is how far into the track Music says it is, and `duration` how long the track is.
    /// A track with no position has not begun. One with no duration has no end to keep clear of.
    /// `playedFor` is how long the track has played without a break, where that is known, and
    /// `quietFor` how much longer Music is to be left alone for the listener's sake.
    public static func verdict(
        position: Double?, duration: Double?, after: Double = PictureTiming.after, playedFor: Double? = nil, quietFor: Double = 0
    ) -> Verdict {
        let position = position ?? 0
        let wait = max(after - min(position, playedFor ?? position), quietFor)
        if wait > 0 { return .wait(wait) }
        if let duration, duration > 0, duration - position < beforeTheEnd { return .ending }
        return .ask
    }

    /// What Music gave when it was asked for the picture of its track.
    public enum Answer: Equatable, Sendable {
        case picture(Data)
        /// The track has no artwork, as Music counts it.
        case none
        /// Music is on another track by now than the one asked about. It was not asked for a picture.
        case otherTrack
        /// Music answered with an error of its own, which has this number.
        case failed(Int)
    }

    /// The database identifier in the name the state gives a track's picture, "track-13976".
    public static func databaseID(inRef ref: String) -> Int? {
        guard ref.hasPrefix("track-") else { return nil }
        return Int(ref.dropFirst("track-".count))
    }
}
