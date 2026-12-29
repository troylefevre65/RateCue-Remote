// SPDX-License-Identifier: GPL-3.0-only

/// Tells the second of two taps from a tap of its own, where the first has put something else under the finger.
///
/// Whoever taps twice, by habit or since nothing seemed to happen, means what was there at first. By the second tap something else is at
/// that place. Where a list has an album, the album has its songs, and under "Play next" and "Cancel" there is a song of the list. So a
/// second tap paused the music or played a song, and nobody had asked for that.
///
/// Only a tap at the same place is a second half, and only for a moment. One anywhere else is meant for what has come, however soon it is.
/// And where a tap leaves everything in its place, as one on the mark for the next track does, two of them are two.
///
/// A mark can also turn into its own opposite, once Music has done what it is for. Play is Pause then, so two taps on it started the music
/// and paused it again, and two on Pause let it play on.
///
/// A click of an Apple TV's remote has no place: it is for what has the focus. Every click is told with the same one there, and a listener
/// who moves the focus is at something else, so the click before is forgotten then.
///
/// And the first of the two may not have been in the app at all: on its icon, on a key of the keyboard that lay over it, or beside the
/// system's Control Center. Where that was is not known here, so for a moment no tap counts at any place, or at any that the keyboard had.
///
/// Places are in points, and times are the ticks of the running clock, in milliseconds. The app for Android has the same rule, and
/// `Protocol/rules/second-tap.json` holds both to it.
public final class SecondTap {
    private struct Tap {
        var x, y: Double, at: Int

        func isNear(_ other: Tap) -> Bool {
            let (across, down) = (x - other.x, y - other.y)
            return across * across + down * down <= SecondTap.near * SecondTap.near
        }
    }

    /// A mark that turns into its own opposite: Play or Pause, the star of a favorite, and shuffle.
    public enum Mark { case player, star, shuffle }

    private var last: Tap?
    /// Until when another at its place is its second half. Nil while the last tap has put nothing else there.
    private var until: Int?
    /// True where one more right after a second half belongs to it as well.
    private var joins = true
    /// True while the page that the last tap opened is on its way.
    private var comes = false
    /// The mark that was tapped last, and the tap, until it has turned. `isLast` is false once another tap has come.
    private var turning: (mark: Mark, tap: Tap, isLast: Bool)?
    /// The mark that has turned under the last finger, which came down on what it was before.
    private var turnedUnderIt: Mark?
    /// When the app began to come in front, until it is there.
    public private(set) var arrived: Int?
    /// When something of the system's came to lie over the app, until it is gone.
    private var covered: Int?
    /// Until when a tap at any place from `unseenFrom` down is a second half, since what was tapped was not in the app.
    private var unseen: Int?
    private var unseenFrom = -Double.infinity

    public init() {}

    /// A tap of its own, at this place. It is told here as the finger comes down: what it does can be done before its lifting is told.
    public func tapped(x: Double, y: Double, at now: Int) {
        last = Tap(x: x, y: y, at: now)
        (until, joins, comes, turnedUnderIt, unseen) = (nil, true, false, nil, nil)
        turning?.isLast = false
    }

    /// Its finger was lifted, here. It can have slid a little. The time runs from now.
    public func lifted(x: Double, y: Double, at now: Int) {
        guard last != nil else { return }
        let tap = Tap(x: x, y: y, at: now)
        last = tap
        if turning?.isLast == true { turning?.tap = tap }
        if let until { self.until = max(until, now + Self.settles) }
    }

    /// What was tapped opens another page, which takes a moment to be there. `came` tells when it is.
    public func opens() {
        guard let last else { return }
        until = last.at + Self.comesWithin
        comes = true
    }

    /// The app is coming in front of another, or back as the device wakes. What was tapped for that was not in the app. `came` tells when
    /// it is there.
    public func arrives(at now: Int) {
        outside(until: now + Self.comesWithin)
        arrived = now
    }

    /// Something of the system's lies over the app now. `came` tells when it is gone.
    public func covered(at now: Int) { covered = now }

    /// The keyboard goes, since one of its keys was tapped that has it go. It had the app's window from this place down.
    public func uncovered(from: Double, at now: Int) {
        // It can go in two steps, the second of which begins further down.
        let goes = unseen.map { now < $0 } ?? false
        outside(until: now + Self.settles, from: goes ? min(from, unseenFrom) : from)
    }

    /// A page is there and can be tapped. That says something only where the last tap opened one, where the app itself has just come, or
    /// where something lay over it that was not tapped away in the app.
    public func came(at now: Int) {
        let (arrived, covered) = (self.arrived, self.covered)
        (self.arrived, self.covered) = (nil, nil)
        if let arrived {
            if now - arrived <= Self.comesWithin { unseen = max(arrived + Self.settles, now + Self.seen) }
        } else if comes {
            comes = false
            did(at: now)
        } else if let covered, last.map({ $0.at < covered }) ?? true {
            // Whoever puts it away knows what is beneath, and can be at it soon. So this is no longer than two taps take.
            outside(until: now + Self.again)
        }
    }

    /// What was tapped has done what it is for: something else is at its place now, or a song was asked for. Where it has opened a page
    /// that is still on its way, this says nothing of when that is there.
    public func did(at now: Int) {
        guard let last, !comes else { return }
        // What comes about so long after a tap has not come of it.
        if now - last.at <= Self.comesWithin { until = max(last.at + Self.settles, now + Self.seen) }
    }

    /// What was tapped is this mark, which turns into its opposite once Music has done what it is for. `turned` tells when it has.
    ///
    /// False where it is a second half after all, and is to do nothing: the mark has turned under its finger. That finger came down on what
    /// the mark was before, so it could not be known then.
    public func turns(_ mark: Mark, at now: Int) -> Bool {
        if turnedUnderIt == mark, let last, now - last.at < Self.again {
            kept(at: now)
            return false
        }
        turning = last.map { (mark, $0, true) }
        return true
    }

    /// This mark has turned into its opposite, however long that took. A second tap would take back what the first has done.
    ///
    /// Where the mark pauses now, one that was held back does not hold back the one after it. Whoever taps it again and again, since the
    /// music is too loud, is to get through.
    public func turned(_ mark: Mark, toPause: Bool = false, at now: Int) {
        guard let turning, turning.mark == mark else { return }
        self.turning = nil
        // Something else was tapped after it, and that was meant. One at the same place is the second half, and may be on its way still.
        guard let last, last.isNear(turning.tap) else { return }
        until = max(turning.tap.at + Self.settles, now + Self.seen)
        joins = !toPause
        turnedUnderIt = turning.isLast ? nil : mark
    }

    /// Something else lies over the screen than did at the last tap, as a menu does. The screen itself is not told of that.
    public func differs() { if until == nil, let last { until = last.at + Self.settles } }

    /// True where a finger that comes down here now is at the second half of the last tap.
    public func isSecond(x: Double, y: Double, at now: Int) -> Bool {
        if let unseen, now < unseen, y >= unseenFrom { return true }
        guard let last, let until, now < until else { return false }
        return Tap(x: x, y: y, at: now).isNear(last)
    }

    /// Such a one was lifted, and has done nothing. One more right after it belongs to it as well.
    public func kept(at now: Int) {
        turnedUnderIt = nil
        // Nothing of the app's was tapped yet, so it was the second half of one that was not in the app.
        if last == nil { unseen = max(unseen ?? now, now + Self.again) } else if joins { until = max(until ?? now, now + Self.again) }
    }

    /// The last one was no tap, or the listener has gone on to something else.
    public func forget() {
        (last, until, joins, comes, turning, turnedUnderIt, unseen) = (nil, nil, true, false, nil, nil, nil)
    }

    /// What was tapped was not in the app. Until then no tap counts from this place down.
    private func outside(until: Int, from: Double = -.infinity) {
        forget()
        (unseen, unseenFrom) = (until, from)
    }

    /// How far apart the two can be, in points: a little more than what a finger is given to hit. One that slides no further than that is
    /// still a tap: a button takes it for one.
    public static let near = 48.0

    /// How long after a tap another is its second half. Whoever taps again since nothing seemed to happen takes longer than for a double tap.
    public static let settles = 700

    /// How long something is there before a tap can be meant for it. Nobody has seen it and has a finger there sooner.
    public static let seen = 500

    /// How long a page is waited for that a tap has opened.
    public static let comesWithin = 2_000

    /// How soon after a second half one more is taken for a part of it.
    public static let again = 300
}
