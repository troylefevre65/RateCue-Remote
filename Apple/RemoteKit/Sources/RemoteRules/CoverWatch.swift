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
/// - no name twice on one connection once the helper has said that it has no picture for it.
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
    public enum Came: Sendable {
        /// A picture came.
        case picture
        /// The helper has none to give for that name. It is not asked again on this connection.
        case none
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
    /// When each asking of the last second was made.
    private var sent: [Int] = []
    private var later: (any Pending)?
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
        if flying.contains(of) { return true }
        leave(of)
        waiting.insert(of, at: 0)
        // What was wanted longest ago and never asked for is let go: its line has long gone by.
        if waiting.count > Self.held { waiting.removeLast() }
        next()
        return true
    }

    /// No line with this cover is on show any more. One not yet asked for is not asked for.
    public func leave(_ of: Of) { waiting.removeAll { $0 == of } }

    /// The helper's answer to an asking, or none. An answer to an asking of a connection before is
    /// passed over.
    public func answered(_ asking: Asking, _ came: Came) {
        guard asking.turn == turn else { return }
        flying.remove(asking.of)
        if came == .none { none.insert(asking.of) }
        next()
    }

    /// A new connection. What was being asked on the one before has no answer to come, and what the
    /// helper refused may be had from this one: a helper that could not reach Apple's image host may
    /// reach it now. What waits is asked for on this connection.
    public func anew() {
        turn += 1
        flying = []
        none = []
        next()
    }

    /// True while this cover waits to be asked for, or is being asked for.
    public func asks(_ of: Of) -> Bool { flying.contains(of) || waiting.contains(of) }

    private func next() {
        while !waiting.isEmpty, flying.count < Self.atOnce {
            let now = clock.tick()
            sent.removeAll { now - $0 >= Self.second }
            guard sent.count < Self.inASecond else {
                // The second's share is used. The rest goes when the oldest asking is a second old.
                if later == nil {
                    later = clock.after(Self.second - (now - sent[0])) { [weak self] in
                        self?.later = nil
                        self?.next()
                    }
                }
                return
            }
            let of = waiting.removeFirst()
            flying.insert(of)
            sent.append(now)
            ask(Asking(of: of, turn: turn))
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
