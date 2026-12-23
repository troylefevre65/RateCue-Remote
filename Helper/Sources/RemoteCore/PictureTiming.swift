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
/// is a margin and not a finding. Whether Music stops in the same way when asked that far in for a
/// picture that is slower still to come is not known.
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
    /// How close to its end a track is left alone, in seconds.
    public static let beforeTheEnd = 2.0

    /// `position` is how far into the track Music says it is, and `duration` how long the track is.
    /// A track with no position has not begun. One with no duration has no end to keep clear of.
    public static func verdict(position: Double?, duration: Double?, after: Double = PictureTiming.after) -> Verdict {
        let position = position ?? 0
        if position < after { return .wait(after - position) }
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
