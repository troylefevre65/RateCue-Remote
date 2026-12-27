// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Finds a Music that came to a track by itself and stands at its beginning, silent.
///
/// While a station's track plays, Music asks Apple for the next one. On Dec 27, 2026, at 12:26 PM on
/// the Hi-Fi Mac, Apple's server answered that with an error. Music played the track it had to its
/// end, went to the next one all the same, and paused there at 0:00. A play made by hand did not help:
/// Music stopped, and let go of the track. Nothing played until somebody chose something else, 43
/// seconds after the music had ended. StreamWatch's records of that Mac have the same twice more in a
/// month, for four minutes and for twenty-one.
///
/// Music's scripting does not say why Music stands still, so it is told by where. The track before was
/// heard a moment ago, and its end had come. Music is paused at the very beginning of another track,
/// where a pause of RateCue's does not leave it, and stands there for as long as `BetweenTracks` says.
/// And no remote has sent it anything since. In that month Music was found paused in the first second
/// of a track 26 times. Those three were so and no other was: somebody's pause and skip left most of
/// the track before, and each of RateCue's was over at the next look.
///
/// Nothing is started by it. The remotes are told, and a play or a skip of theirs then goes past the
/// track: `PlaySequence.runPast`. When Music goes on with nobody asking is for `AfterAnError` to say, and
/// what the remotes are told of that is here as well.
public struct Standstill: Sendable {
    /// How near its end, in seconds, the track before is to have come. Of 1,217 tracks that ran out on
    /// the Hi-Fi Mac in a month, 1,213 were that near by their length and Music's last word of them.
    static let end = 2.0
    /// How long ago, in seconds, a look may have found the track before. While a track plays Music is
    /// looked at every second, and a look can wait behind a command.
    static let since = 4.0

    /// What the remotes are told while Music stands there.
    public static let standsWords = "Music came to this track and does not play it. Play goes on to the next one."
    /// The same once Music has let go of the track, with nothing that a play could go on from.
    public static let stoppedWords = "Music did not play its next track, and has stopped. Choose something to play."
    /// What they are told when the helper had it go on by itself, and for how long, in seconds.
    public static let wentOnWords = "Music did not play a track. The helper went on to the next one."
    static let toldFor = 20.0

    private struct Played {
        let databaseID: Int
        /// Seconds from the look at which it is over, by its position then. Below 0 once it is.
        let left: Double
        let at: Double
    }

    private enum Place {
        /// Music plays, or stands still in a way that is somebody's.
        case elsewhere
        /// It stands at the beginning of this track since then.
        case standing(databaseID: Int, since: Double)
        /// It stood there and has stopped, with no track.
        case stopped
    }

    private var played: Played?
    private var place = Place.elsewhere
    private var wentOnAt: Double?

    public init() {}

    /// Whether Music stands paused at the very beginning of a track. RateCue's pause leaves it a part of
    /// a second in, or at the end of the track before.
    public static func isAtABeginning(_ now: NowPlaying) -> Bool {
        now.state == .paused && now.position == 0 && now.track != nil
    }

    /// Takes what a look at Music found, at `at` by the continuous clock.
    public mutating func take(_ now: NowPlaying, at: Double) {
        if now.state == .playing, let track = now.track {
            place = .elsewhere
            if let position = now.position, position > 0 {
                played = track.duration.flatMap { $0 > 0 ? Played(databaseID: track.databaseID, left: $0 - position, at: at) : nil }
            } else if let played, track.databaseID != played.databaseID {
                // Music says "playing" before a track is heard, and may yet stand still there.
                self.played = ended(by: at) ? Played(databaseID: played.databaseID, left: 0, at: at) : nil
            }
            return
        }
        let hasStopped = now.state == .stopped && now.track == nil
        switch place {
        case let .standing(databaseID, _):
            if Self.isAtABeginning(now), now.track?.databaseID == databaseID { return }
            if hasStopped {
                place = .stopped
                return
            }
        case .stopped:
            if hasStopped { return }
        case .elsewhere:
            guard now.state == .paused, let track = now.track, let played, ended(by: at) else { break }
            // RateCue's pause can fall into the last moment of the track before. It is not over with that.
            if track.databaseID == played.databaseID, (now.position ?? 0) > 0 { return }
            if track.databaseID != played.databaseID, Self.isAtABeginning(now) {
                place = .standing(databaseID: track.databaseID, since: at)
                self.played = nil
                return
            }
        }
        forget()
    }

    /// Whether the track that was heard a moment ago has come to its end by then.
    private func ended(by at: Double) -> Bool {
        guard let played, at - played.at <= Self.since else { return false }
        return played.left - (at - played.at) <= Self.end
    }

    /// A remote sent Music something: a standstill that begins after it is the listener's. One that has
    /// begun stays until a look finds Music elsewhere.
    public mutating func aRemoteActs() {
        played = nil
    }

    /// Something was chosen, or Music is not there: what is found next is that.
    public mutating func forget() {
        played = nil
        place = .elsewhere
        wentOnAt = nil
    }

    /// The helper had Music go on by itself, and it plays.
    public mutating func wentOn(at: Double) {
        forget()
        wentOnAt = at
    }

    /// Music was to go on, and does not play. `now` is what it was left at, at `at`.
    public mutating func didNotGoOn(_ now: NowPlaying, at: Double) {
        forget()
        if Self.isAtABeginning(now), let track = now.track {
            place = .standing(databaseID: track.databaseID, since: at - BetweenTracks.lasts)
        } else if now.state == .stopped, now.track == nil {
            place = .stopped
        }
    }

    /// The track that Music stands at, once the remotes are told of it. A remote's play and its skip go
    /// past it then.
    public func standsAt(_ at: Double) -> Int? {
        guard case let .standing(databaseID, since) = place, at - since >= BetweenTracks.lasts else { return nil }
        return databaseID
    }

    /// What the remotes are told of it, or nil while there is nothing to tell.
    public func told(at: Double) -> RemoteState.Standstill? {
        if case .stopped = place { return RemoteState.Standstill(text: Self.stoppedWords) }
        if standsAt(at) != nil { return RemoteState.Standstill(text: Self.standsWords) }
        guard let wentOnAt, at - wentOnAt < Self.toldFor else { return nil }
        return RemoteState.Standstill(text: Self.wentOnWords, over: true)
    }
}
