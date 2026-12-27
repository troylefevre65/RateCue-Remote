// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Says when the helper has Music go on to the next track with nobody asking: once Music has paused for
/// an error of its own, and at no other time.
///
/// `Standstill` finds a Music that does not play a track by where it stands. Somebody who pauses at the
/// Mac just as a track begins looks the same. That will do for words on a remote, and not for music that
/// starts by itself. Music's log has the reason, and an ordinary pause has another one there. RateCue
/// reads that log, and its status has the time of such a pause for as long as Music stands there. The
/// owner allowed the helper to go by that on Dec 27, 2026, with no remote connected as well.
///
/// So without RateCue, or with one up to 0.11.2, which does not say it, nothing starts by itself.
public struct AfterAnError: Sendable {
    /// How long after the pause, in seconds, Music is looked at. RateCue gives the time in whole seconds,
    /// so it is four at the least. Of the pauses at the very beginning of a track that the Hi-Fi Mac had
    /// in a month, one went on by itself, after 2.7 seconds.
    public static let after = 5.0
    /// After how long, in seconds, Music is left where it is. The helper may have been kept from it, and
    /// music that begins long after it fell silent is nobody's wish.
    public static let notAfter = 30.0
    /// How often Music is told to go on within `within` seconds. Apple can refuse one track after
    /// another, and then somebody has to see to it.
    public static let most = 3
    static let within = 600.0
    /// How long a remote's pause holds, in seconds, for an error that comes after it.
    static let aPauseHolds = 3.0

    private var done: Date?
    private var wentOn: [Date] = []
    private var actedAt: Date?

    public init() {}

    /// A remote has had a say in what Music does. What Music paused for before or about then is not gone
    /// past by itself.
    public mutating func aRemoteActs(at now: Date) {
        actedAt = now
    }

    /// A remote has paused Music. In the last moment of a track that can find Music on its way to the next
    /// one, which it then has an error for. That it is silent there is what was asked for.
    public mutating func aRemotePauses(at now: Date) {
        actedAt = now.addingTimeInterval(Self.aPauseHolds)
    }

    /// Whether Music, which paused for an error at `pausedAt` by RateCue's word, is to be looked at now, and
    /// told to go on if it still stands there.
    public func isDue(_ pausedAt: Date, at now: Date) -> Bool {
        guard pausedAt != done, actedAt.map({ $0 < pausedAt }) ?? true else { return false }
        let age = now.timeIntervalSince(pausedAt)
        guard age >= Self.after, age <= Self.notAfter else { return false }
        return wentOn.filter { now.timeIntervalSince($0) < Self.within }.count < Self.most
    }

    /// Music was looked at for that pause. It is not looked at for it again.
    public mutating func isSeenTo(_ pausedAt: Date) {
        done = pausedAt
    }

    /// Music is told to go on.
    public mutating func goesOn(at now: Date) {
        wentOn = wentOn.filter { now.timeIntervalSince($0) < Self.within } + [now]
    }
}
