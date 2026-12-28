// SPDX-License-Identifier: GPL-3.0-only

/// When Apple Music's Home is asked for, which answer counts, and what there is to show.
///
/// Home is asked for when it comes in front, which is when the Apple Music list has nothing searched
/// for. What came is kept for a minute, as a list of the library is, so that going to an album and
/// back asks nothing. How long the helper keeps what Apple gave it is the helper's own.
///
/// A helper built before the request says that it does not know it. It is then not asked again until
/// there is a new connection, behind which the helper may be another.
///
/// Home is off until it is turned on at the Mac, and the helper then answers `homeNotAllowed`, in
/// words that say how it is turned on. That is how every helper begins, and a listener may leave it
/// so. It is no fault, and is not said as a warning. The helper answers it without asking Apple, so
/// it is asked each time Home comes in front, and what was said stays in sight meanwhile. Turned on
/// at the Mac, Home is there the next time. A helper that Apple does not know yet answers the same.
///
/// Apple Music can also give the helper no Home: Music is signed in to no account, the account has no
/// subscription, or Apple does not answer. The helper then answers `homeUnavailable`, in words of its
/// own. Searching needs no Home, and searching is what the list is for. So these words are no warning
/// either, they stay in sight while the helper is asked again, and a tap on them asks.
///
/// The start page says how to search in one place and why there is no Home in another. `why` has the
/// second alone. `said` has the two together, or the words for a fault.
public final class HomeWatch {
    /// One asking of the helper.
    public struct Asking: Equatable, Sendable { let turn: Int }

    private let clock: any RunningClock
    private let send: (Asking) -> Void

    /// What the helper last gave. Nil until it has, after it has refused, and for a helper that has no
    /// Home.
    public private(set) var listing: HomeListing?
    /// True while an answer is on its way.
    public private(set) var asking = false
    /// Why there is nothing to show, or why what is shown was not read again. Nil with nothing to say.
    public private(set) var said: String?
    /// True when `said` tells of something that went wrong.
    public private(set) var failed = false
    /// True once the helper has said it does not know the request.
    public private(set) var older = false
    /// True when the helper last said that Home is not turned on at the Mac, or not allowed there.
    /// `said` has its words.
    public private(set) var notAllowed = false
    /// True when the helper last said that Apple Music gave it no Home. `said` has its words, after the
    /// words for searching.
    public private(set) var unavailable = false

    /// Why there is no Home to show, or why a part of it is missing, where that is no fault: the
    /// helper's words for a Home that is not turned on or that Apple Music did not give, its note
    /// beside the sections it does give, and the app's words for a helper built before Home and for a
    /// Home with nothing in it that the helper plays. It is `said` without the words for searching. Nil
    /// with a whole Home to show, with a fault, and while the helper is asked at a tap.
    public var why: String? { older ? Says.homeOlderHelper : reason }

    private var reason: String?
    private var turn = 0
    /// When `listing` came, by the running clock. Nil when it is to be asked for again whatever its age.
    private var cameAt: Int?

    public init(clock: any RunningClock, send: @escaping (Asking) -> Void) {
        self.clock = clock
        self.send = send
    }

    /// Home has come in front.
    public func wanted() {
        if asking || older { return }
        if listing != nil, let cameAt, clock.tick() - cameAt < Self.keptFor { return }
        // Of a Home that is not turned on, the words stay while the helper is asked whether it is now.
        // The same of one that Apple Music did not give, and of one that came with a note.
        ask(keep: notAllowed || unavailable || listing?.note != nil)
    }

    /// The listener asked for it again, with a tap on what says that it did not come.
    public func again() {
        if asking { return }
        older = false
        ask(keep: false)
    }

    private func ask(keep: Bool) {
        turn += 1
        asking = true
        // What is on show stays until the answer has come. What was said of the last asking goes,
        // unless it is to be kept.
        if !keep {
            reason = nil
            say(nil)
        }
        send(Asking(turn: turn))
    }

    /// How an asking ended. False when it is no longer the one that counts, and nothing has changed.
    @discardableResult
    public func answered(_ asking: Asking, _ outcome: Outcome) -> Bool {
        guard self.asking, asking.turn == turn else { return false }
        self.asking = false
        notAllowed = false
        unavailable = false
        reason = nil
        switch outcome {
        case let .done(reply): take(reply.home)
        case let .refused(error): refused(error)
        case let .lost(connected):
            cameAt = nil
            // With no connection, the line at the top of the screen already says so.
            if connected { say(Says.unanswered(connected: true), failed: true) } else { say(nil) }
        }
        return true
    }

    private func take(_ came: HomeListing?) {
        guard let came else {
            cameAt = nil
            say(Says.noList, failed: true)
            return
        }
        listing = came
        cameAt = clock.tick()
        // The helper's own words for what is missing come before the app's.
        reason = came.note ?? (came.sections.isEmpty ? Says.homeEmpty : nil)
        say(came.sections.isEmpty ? Self.noHome(reason) : nil)
    }

    private func refused(_ error: RemoteError) {
        // What the helper will not give is no longer shown as what it gives.
        listing = nil
        cameAt = nil
        if error.isUnknownRequest {
            older = true
            say(nil)
            return
        }
        notAllowed = error.code == Errors.homeNotAllowed
        unavailable = error.code == Errors.homeUnavailable
        guard notAllowed || unavailable else {
            say(error.message, failed: true)
            return
        }
        reason = error.message.trimmed.nonEmpty
        say(Self.noHome(reason))
    }

    /// A connection was made. The helper behind it may be another build than the one that had no Home.
    public func connected() { older = false }

    /// Home is another helper's, or nobody's. An answer still on its way is dropped.
    public func forget() {
        turn += 1
        asking = false
        listing = nil
        cameAt = nil
        older = false
        notAllowed = false
        unavailable = false
        reason = nil
        say(nil)
    }

    private func say(_ words: String?, failed: Bool = false) {
        said = words
        self.failed = failed
    }

    /// What the place for Home says when there is none to show: how to search, and after it why there
    /// is no Home, where there is something to say of that. The list is for searching then.
    static func noHome(_ why: String?) -> String { [Says.toSearch(.catalog), why?.trimmed.nonEmpty].compactMap { $0 }.joined(separator: " ") }

    /// How long what came answers before the helper is asked again, in milliseconds. A list of the
    /// library is kept as long.
    public static let keptFor = 60_000
}
