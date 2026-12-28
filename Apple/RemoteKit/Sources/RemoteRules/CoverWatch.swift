// SPDX-License-Identifier: GPL-3.0-only

/// Says when the helper is asked for the covers of a list's lines.
///
/// A line of Apple Music's catalog names its cover, and `artwork` gives the cover by that name. A list
/// has many lines, and the helper closes a connection that sends more than forty requests in two
/// seconds, so the covers are asked for at a pace:
///
/// - only for the lines on show, which is the screen's to say with `want` and `leave`;
/// - the line that came on show last is asked about first, since that is where the listener is;
/// - a few at a time, and no more than a few in a second;
/// - no name twice on one connection once the helper has said that it has no picture for it;
/// - one the helper cannot look for just now again after the wait it gives, and the rest meanwhile.
///
/// What comes is the screen's to keep. This holds no picture, and asks for one again only when it is
/// wanted again.
public final class CoverWatch {
    /// A cover by the helper's name for it, in the size it is wanted at.
    public struct Of: Hashable, Sendable {
        public var name: String
        public var size: Int

        public init(name: String, size: Int = Wire.lineArtwork) {
            self.name = name
            self.size = size
        }
    }

    /// One asking of the helper.
    public struct Asking: Equatable, Sendable {
        public let of: Of
        let turn: Int
    }

    /// What became of an asking.
    public enum Came: Equatable, Sendable {
        /// A picture came.
        case picture
        /// The helper has none to give for that name. It is not asked again on this connection.
        case none
        /// The helper would have to look for it, and has made too many searches a moment ago. It is asked again by itself after
        /// so many seconds, if a line with this cover is on show then.
        case later(seconds: Int?)
        /// No answer, or no connection. It is asked again when it is wanted again.
        case lost
    }

    private let clock: any RunningClock
    private let ask: (Asking) -> Void

    /// What is wanted and not yet asked for, the one wanted last at the front.
    private var waiting: [Of] = []
    /// What is asked for and not yet answered.
    private var flying: Set<Of> = []
    private var none: Set<Of> = []
    /// The covers being asked for whose lines have gone out of sight meanwhile.
    private var left: Set<Of> = []
    /// The covers the helper put off, each with the time from which it is asked for again.
    private var putOff: [Of: Int] = [:]
    /// When each asking of the last second was made.
    private var sent: [Int] = []
    /// What goes on with those that wait, and when it does.
    private var later: (any Pending)?
    private var laterAt = 0
    private var turn = 0

    public init(clock: any RunningClock, ask: @escaping (Asking) -> Void) {
        self.clock = clock
        self.ask = ask
    }

    /// A line with this cover is on show and has no picture yet. False when the helper has said on this
    /// connection that there is none, and nothing is asked.
    @discardableResult
    public func want(_ of: Of) -> Bool {
        if none.contains(of) { return false }
        if flying.contains(of) {
            left.remove(of)
            return true
        }
        waiting.removeAll { $0 == of }
        waiting.insert(of, at: 0)
        // What was wanted longest ago and never asked for is let go: its line has long gone by.
        if waiting.count > Self.held { waiting.removeLast() }
        next()
        return true
    }

    /// No line with this cover is on show any more. One not yet asked for is not asked for.
    public func leave(_ of: Of) {
        waiting.removeAll { $0 == of }
        if flying.contains(of) { left.insert(of) }
    }

    /// The helper's answer to an asking, or none. An answer to an asking of a connection before is
    /// passed over.
    public func answered(_ asking: Asking, _ came: Came) {
        guard asking.turn == turn else { return }
        let of = asking.of
        flying.remove(of)
        let gone = left.remove(of) != nil
        switch came {
        case .none: none.insert(of)
        case let .later(seconds):
            putOff[of] = clock.tick() + min(max(seconds ?? SearchWatch.usualWait, 1), SearchWatch.longestWait) * Self.second
            // It goes behind those that wait for their first asking.
            if !gone { waiting.append(of) }
        case .picture, .lost: break
        }
        next()
    }

    /// A new connection. What was being asked on the one before has no answer to come, and what the
    /// helper refused may be had from this one: a helper that could not reach Apple's image host may
    /// reach it now. What waits is asked for on this connection.
    public func anew() {
        turn += 1
        flying = []
        none = []
        left = []
        putOff = [:]
        next()
    }

    /// True while this cover waits to be asked for, or is being asked for.
    public func asks(_ of: Of) -> Bool { flying.contains(of) || waiting.contains(of) }

    private func next() {
        while !waiting.isEmpty, flying.count < Self.atOnce {
            let now = clock.tick()
            putOff = putOff.filter { $0.value > now }
            // What was put off does not keep the others waiting: the helper may have those already.
            guard let place = waiting.firstIndex(where: { putOff[$0] == nil }) else {
                return goOn(at: waiting.compactMap { putOff[$0] }.min() ?? now, now)
            }
            sent.removeAll { now - $0 >= Self.second }
            // When the second's share is used, the rest goes when the oldest asking is a second old.
            guard sent.count < Self.inASecond else { return goOn(at: sent[0] + Self.second, now) }
            let of = waiting.remove(at: place)
            flying.insert(of)
            sent.append(now)
            ask(Asking(of: of, turn: turn))
        }
    }

    /// Goes on with those that wait at that time, or sooner where it is to go on sooner already.
    private func goOn(at time: Int, _ now: Int) {
        if later != nil, laterAt <= time { return }
        later?.cancel()
        laterAt = time
        later = clock.after(time - now) { [weak self] in
            self?.later = nil
            self?.next()
        }
    }

    /// What the outcome of an asking comes to. `picture` is whether there was one in the answer.
    public static func came(_ outcome: Outcome, picture: Bool) -> Came {
        switch outcome {
        case .done: picture ? .picture : .none
        case let .refused(error): error.code == Errors.searchLimited ? .later(seconds: error.retryAfter) : .none
        case .lost: .lost
        }
    }

    /// How many covers are asked for at one time. The helper fetches four at a time at most.
    public static let atOnce = 3

    /// How many are asked for in one second, at most. Twice that in two seconds is well under the forty
    /// requests at which the helper closes a connection, and leaves room for a search typed meanwhile,
    /// the pages of a list, and the state.
    public static let inASecond = 8

    /// How many wait to be asked for, at most. It is more than any screen shows at once, an iPad's list
    /// with Up Next beside it among them. Those wanted first are let go beyond it, and `asks` is then
    /// false of them.
    public static let held = 100

    private static let second = 1_000
}
