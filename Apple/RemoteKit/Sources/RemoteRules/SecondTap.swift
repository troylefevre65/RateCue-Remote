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
/// And things change with no tap at all. An answer comes in and a list has other lines, the words about a choice go and there is Pause, or
/// somebody else has paused the music and Pause is Play. The finger that was on its way comes down on something nobody has seen yet, so it
/// does nothing there for a moment either.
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

    /// Until when a tap is held back. One right after a tap that was held back belongs to it and is held back too, but for half a second longer
    /// at the most: what has come can be Pause, and whoever hits that again and again, since the music is too loud, is to get through.
    private struct Hold {
        private(set) var until: Int
        /// Nil where it goes on for as long as they come.
        private let most: Int?

        init(until: Int, endless: Bool = false) { (self.until, most) = (until, endless ? nil : until + SecondTap.seen) }

        /// The same, and not over before this.
        func lasting(until end: Int) -> Hold { Hold(until: max(until, end), endless: most == nil) }

        func isOver(at now: Int) -> Bool { most.map { now >= $0 } ?? false }

        /// Such a one was lifted now. It was this that held it back only where it has not ended long ago.
        mutating func kept(at now: Int) {
            if now < until + SecondTap.again { until = max(until, min(now + SecondTap.again, most ?? .max)) }
        }
    }

    /// A mark that turns into its own opposite: Play or Pause, the star of a favorite, and shuffle.
    public enum Mark { case player, star, shuffle }

    private var last: Tap?
    /// Until when another at its place is its second half. Nil while the last tap has put nothing else there.
    private var until: Hold?
    /// True where one more right after a second half belongs to it as well.
    private var joins = true
    /// True while the page that the last tap opened is on its way.
    private var comes = false
    /// The mark that was asked for last, and the tap that did, until it has turned. `isLast` is false once another tap has come. There is no
    /// tap where a key or VoiceOver asked.
    private var turning: (mark: Mark, tap: Tap?, isLast: Bool)?
    /// The mark that has turned under the last finger, which came down on what it was before.
    private var turnedUnderIt: Mark?
    /// The marks that have turned with no tap here, each with when, and whether it pauses now.
    private var byThemselves: [Mark: (at: Int, toPause: Bool)] = [:]
    /// A part of the screen where something has gone by itself, or is another now. Until then a finger there was on its way to what there was.
    private struct Place {
        let across, down: ClosedRange<Double>
        var hold: Hold
    }

    private var changed: [Place] = []
    /// When the app began to come in front, until it is there.
    public private(set) var arrived: Int?
    /// When something of the system's came to lie over the app, until it is gone.
    private var covered: Int?
    /// Until when a tap at any place from `unseenFrom` down is a second half, since what was tapped was not in the app.
    private var unseen: Hold?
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
        until = until?.lasting(until: now + Self.settles)
    }

    /// What was tapped opens another page, which takes a moment to be there. `came` tells when it is.
    public func opens() {
        guard let last else { return }
        until = Hold(until: last.at + Self.comesWithin)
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

    /// The keyboard goes, since one of its keys was tapped that has it go. It had the app's window from this place down. Or a question goes by
    /// itself, and had all of it.
    public func uncovered(from: Double = -.infinity, at now: Int) {
        // It can go in two steps, the second of which begins further down.
        let goes = unseen.map { now < $0.until } ?? false
        outside(until: now + Self.settles, from: goes ? min(from, unseenFrom) : from)
    }

    /// A page is there and can be tapped. That says something only where the last tap opened one, where the app itself has just come, or
    /// where something lay over it that was not tapped away in the app.
    public func came(at now: Int) {
        let (arrived, covered) = (self.arrived, self.covered)
        (self.arrived, self.covered) = (nil, nil)
        if let arrived {
            if now - arrived <= Self.comesWithin { unseen = Hold(until: max(arrived + Self.settles, now + Self.seen)) }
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
        joins = true
        // What comes about so long after a tap has not come of it.
        if now - last.at <= Self.comesWithin { until = Hold(until: max(last.at + Self.settles, now + Self.seen)) }
    }

    /// What was tapped is this mark, which turns into its opposite once Music has done what it is for. `turned` tells when it has.
    ///
    /// False where it is a second half after all, and is to do nothing: the mark has turned under its finger. That finger came down on what
    /// the mark was before, so it could not be known then. False too where the mark has just turned by itself: what it was tapped for is so
    /// already, and the tap would take it back.
    public func turns(_ mark: Mark, at now: Int) -> Bool {
        if turnedUnderIt == mark, let last, now - last.at < Self.again {
            kept(at: now)
            return false
        }
        if let turned = byThemselves[mark], now - turned.at < Self.seen {
            // Whoever taps Pause again means it, since the music that has just begun may be too loud. Any other mark is held a moment longer:
            // another tap right after this one would undo what somebody else has done.
            if turned.toPause { byThemselves[mark] = nil } else if let last { until = Hold(until: last.at + Self.settles, endless: true) }
            return false
        }
        turning = (mark, last, true)
        return true
    }

    /// This mark has turned into its opposite, however long that took. A second tap would take back what the first has done. Where nobody has
    /// tapped it here, it has turned by itself: somebody else did it, or it is another track's now.
    ///
    /// Where the mark pauses now, one that was held back does not hold back the one after it. Whoever taps it again and again, since the
    /// music is too loud, is to get through.
    public func turned(_ mark: Mark, toPause: Bool = false, at now: Int) {
        let before = byThemselves.removeValue(forKey: mark)
        if let turning, turning.mark == mark {
            self.turning = nil
            // A key or VoiceOver had it turn, and no finger is on its way back to it.
            guard let tap = turning.tap else { return }
            if let last, last.isNear(tap) {
                // Whoever has paused the music by the third of five taps on Pause does not start it by the last.
                until = Hold(until: max(tap.at + Self.settles, now + Self.seen), endless: true)
                joins = !toPause
                turnedUnderIt = turning.isLast ? nil : mark
                return
            }
            // Something else was tapped meanwhile, and that was meant. A finger that comes back to the mark finds it turned, as by itself.
        }
        // One that turns back so soon was seen by nobody as anything else: Music can stand still for a moment between two tracks.
        if before.map({ now - $0.at >= Self.seen }) ?? true { byThemselves[mark] = (now, toPause) }
    }

    /// True while what changes on the screen has come of the last tap: that was just now, or the page it opened is still on its way.
    public func isDoing(at now: Int) -> Bool { last.map { now - $0.at < (comes ? Self.comesWithin : Self.does) } ?? false }

    /// What was at this place has gone by itself, or is another now, and nobody has tapped it away.
    public func changed(across: ClosedRange<Double>, down: ClosedRange<Double>, at now: Int) {
        changed.removeAll { $0.hold.isOver(at: now) }
        changed.append(Place(across: across, down: down, hold: Hold(until: now + Self.seen)))
    }

    /// Something else lies over the screen than did at the last tap, as a menu does. The screen itself is not told of that.
    public func differs() { if until == nil, let last { until = Hold(until: last.at + Self.settles) } }

    /// True where a finger that comes down here now is at the second half of the last tap, or at something that has just come by itself.
    public func isSecond(x: Double, y: Double, at now: Int) -> Bool {
        let tap = Tap(x: x, y: y, at: now)
        if let unseen, now < unseen.until, y >= unseenFrom { return true }
        if changed.contains(where: { now < $0.hold.until && $0.across.contains(x) && $0.down.contains(y) }) { return true }
        guard let last, let until, now < until.until else { return false }
        return tap.isNear(last)
    }

    /// Such a one was lifted, and has done nothing. One more right after it belongs to it as well, whichever of these held it back.
    public func kept(at now: Int) {
        turnedUnderIt = nil
        unseen?.kept(at: now)
        for place in changed.indices { changed[place].hold.kept(at: now) }
        if joins { until?.kept(at: now) }
    }

    /// The last one was no tap, or the listener has gone on to something else.
    public func forget() {
        (last, until, joins, comes, turning, turnedUnderIt, unseen, changed) = (nil, nil, true, false, nil, nil, nil, [])
    }

    /// What was tapped was not in the app. Until then no tap counts from this place down.
    private func outside(until: Int, from: Double = -.infinity) {
        forget()
        (unseen, unseenFrom) = (Hold(until: until), from)
    }

    /// How far apart the two can be, in points: a little more than what a finger is given to hit. One that slides no further than that is
    /// still a tap: a button takes it for one.
    public static let near = 48.0

    /// How long after a tap another is its second half. Whoever taps again since nothing seemed to happen takes longer than for a double tap.
    public static let settles = 700

    /// How soon after a tap what it does is on the screen, where it need not ask the helper.
    static let does = 150

    /// How long something is there before a tap can be meant for it. Nobody has seen it and has a finger there sooner.
    public static let seen = 500

    /// How long a page is waited for that a tap has opened.
    public static let comesWithin = 2_000

    /// How soon after a second half one more is taken for a part of it.
    public static let again = 300
}
