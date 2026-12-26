// SPDX-License-Identifier: GPL-3.0-only

/// When a search is sent, and which answer still counts.
///
/// The protocol asks that a search is not sent for every key pressed: one is sent when the listener
/// submits, or when typing has paused for 400 ms. The helper passes a search of the catalog on to
/// Apple's search service, which allows about twenty a minute, so a search already asked is not asked
/// again, and when the helper says to wait, the search is sent once the wait is over. The library is
/// searched meanwhile: the limit is Apple's, and holds for the catalog alone.
///
/// An answer counts while its search is the last one sent. What comes for an earlier one is dropped.
///
/// It holds no results. It says when to ask, and whether what came is to be shown.
public final class SearchWatch {
    /// What is searched for, and where.
    public struct Query: Equatable, Sendable {
        public var text: String
        public var scope: SearchScope
        public var kind: SearchKind

        public init(_ text: String, _ scope: SearchScope, _ kind: SearchKind) {
            self.text = text
            self.scope = scope
            self.kind = kind
        }
    }

    /// One search sent to the helper.
    public struct Asking: Equatable, Sendable {
        public let query: Query
        let turn: Int
    }

    private let clock: any RunningClock
    private let send: (Asking) -> Void

    private var turn = 0
    /// The search last sent, while its answer is the one on show or on its way.
    private var sent: Query?
    /// The search that waits to be sent, and what it waits on.
    private var next: Query?
    private var pending: (any Pending)?
    /// When the helper's limit has passed, by the running clock, for the place where a search was told to
    /// wait.
    private var notBefore: [SearchScope: Int] = [:]

    public init(clock: any RunningClock, send: @escaping (Asking) -> Void) {
        self.clock = clock
        self.send = send
    }

    /// True while a search waits to be sent: for the pause in typing, or for the helper's limit to
    /// pass.
    public var waiting: Bool { pending != nil }

    /// The words in the field changed. False when there is too little to search for: nothing is sent,
    /// and what was found before is no longer wanted.
    @discardableResult
    public func typed(_ query: Query) -> Bool { want(query, after: Self.pause, shortest: Self.shortestTyped) }

    /// The listener submitted, or chose another place or kind to search. False when the field is empty.
    @discardableResult
    public func submitted(_ query: Query) -> Bool { want(query, after: 0, shortest: 1) }

    private func want(_ query: Query, after wait: Int, shortest: Int) -> Bool {
        pending?.cancel()
        pending = nil
        var wanted = query
        wanted.text = Self.words(query.text)
        guard wanted.text.utf16.count >= shortest else {
            forget()
            return false
        }
        if wanted != sent { go(wanted, after: max(wait, (notBefore[wanted.scope] ?? 0) - clock.tick())) }
        return true
    }

    /// Sends the search, now or when so many milliseconds have passed, in place of any that waits.
    private func go(_ query: Query, after wait: Int = 0) {
        pending?.cancel()
        pending = nil
        guard wait <= 0 else {
            next = query
            pending = clock.after(wait) { [weak self] in self?.go(query) }
            return
        }
        turn += 1
        sent = query
        send(Asking(query: query, turn: turn))
    }

    /// True when the answer is to the search last sent.
    public func counts(_ asking: Asking) -> Bool { asking.turn == turn }

    /// The helper said to wait so many seconds. The same search is sent again when they have passed,
    /// unless the listener has asked for another by then. That one waits as long, also when it was only
    /// waiting for a pause in the typing, and does not wait when it is for another place.
    public func limited(_ asking: Asking, seconds: Int?) {
        guard counts(asking) else { return }
        let wait = min(max(seconds ?? Self.usualWait, 1), Self.longestWait) * 1_000
        notBefore[asking.query.scope] = clock.tick() + wait
        sent = nil
        let typed = pending == nil ? nil : next
        if typed == nil || typed?.scope == asking.query.scope { go(typed ?? asking.query, after: wait) }
    }

    /// The search came to nothing for a reason that may pass. Asked for again, it is sent again.
    public func failed(_ asking: Asking) {
        if counts(asking) { sent = nil }
    }

    /// The listener has gone to another list. A search that waits to be sent is not, and one that was sent still counts.
    public func rest() {
        pending?.cancel()
        pending = nil
    }

    /// Nothing is searched for any more. An answer still on its way is dropped.
    public func forget() {
        pending?.cancel()
        pending = nil
        turn += 1
        sent = nil
    }

    /// What the helper is sent of the words in the field: without the space around them, and cut to the longest it takes, though
    /// never through the middle of a character.
    public static func words(_ text: String) -> String {
        var length = 0
        return String(text.trimmed.prefix { character in
            length += character.utf16.count
            return length <= longest
        })
    }

    /// How long typing has to pause before a search is sent, in milliseconds. The protocol's figure.
    public static let pause = 400

    /// The fewest characters that are searched for as they are typed. One alone is searched for when
    /// submitted. Lengths are counted in UTF-16, as the protocol was written with.
    public static let shortestTyped = 2

    /// The longest text the helper takes.
    public static let longest = 200

    /// Seconds to wait when the helper says to wait and not how long, and the longest wait it is
    /// believed about.
    public static let usualWait = 5
    public static let longestWait = 60
}
