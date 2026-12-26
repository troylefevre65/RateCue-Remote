// SPDX-License-Identifier: GPL-3.0-only

/// The passcode on the screen, by which Music at the Mac comes to say what plays next.
///
/// Music tells its queue to the remotes it knows and to nobody else. It comes to know one when
/// somebody at the Mac types the four digits which that remote shows, and Apple's Remote is added so.
/// Here the helper makes the digits, and the helper is what Music comes to know. This remote shows
/// them. They are good for nothing but to be typed in Music at that Mac.
///
/// No event says that they were typed. So while they are shown the helper is asked every two seconds
/// how it stands, for the five minutes they count for at the most. Once Music has taken the helper,
/// `taken` is called.
///
/// An offer is never ended from here. To put the list away does not end it, nor does leaving the
/// screen: the device may be carried to the Mac dark, somebody may go there with the digits in mind,
/// and another remote may show the same ones. Nor does Music bear it well when an offer goes just as
/// somebody types: it has quit over that. So an offer is left to run out.
public final class PasscodeWatch {
    /// One asking of the helper. `open` is what the request has by that name: true to have the digits,
    /// and nil to hear how it stands.
    public struct Asking: Equatable, Sendable {
        let turn: Int
        public let open: Bool?
    }

    /// What there is to show.
    public enum Shown: Equatable, Sendable {
        /// Nobody has asked for the digits. It is not called `none`, which would read as nil where one
        /// of these is optional.
        case nothing
        /// They were asked for and have not come.
        case asked
        /// These are to be typed in Music, which lists the helper by this name, within so many minutes.
        case digits(String, name: String?, minutes: Int?)
        /// The helper waits no more and Music has not taken it: nobody typed the digits in time, or they
        /// were wrong too often.
        case ranOut
        /// There are none to be had, and why.
        case failed(String)
    }

    private let clock: any RunningClock
    private let send: (Asking) -> Void
    private let changed: () -> Void
    private let taken: () -> Void

    public private(set) var shown: Shown = .nothing
    /// True while the helper waits for digits this remote shows, or was asked for them.
    public var underWay: Bool { shown == .asked || hasDigits }
    private var hasDigits: Bool { if case .digits = shown { true } else { false } }

    private var turn = 0
    private var isConnected = false
    private var pending: (any Pending)?
    private var lookers: Set<AnyHashable> = []

    /// `send` asks the helper, and how that ended is handed to `answered`. `changed` is called when
    /// there is something else to show, and `taken` once Music has taken the helper.
    public init(clock: any RunningClock, send: @escaping (Asking) -> Void, changed: @escaping () -> Void, taken: @escaping () -> Void) {
        self.clock = clock
        self.send = send
        self.changed = changed
        self.taken = taken
    }

    /// The listener asked for the digits. Where the helper waits for some already, it gives the same
    /// ones.
    public func begin() {
        guard !underWay else { return }
        show(.asked)
        ask(open: true)
    }

    /// The listener put the list away. Digits that the helper waits for are there again when it is
    /// opened. Why there are none has been read, and is not said a second time.
    public func putAway() {
        if !underWay { show(.nothing) }
    }

    /// The screen the digits are on has come in sight. `by` stands for it.
    public func seen(by: AnyHashable) {
        if lookers.insert(by).inserted, lookers.count == 1 { resume() }
    }

    /// It has gone from sight. The digits count on meanwhile.
    public func unseen(by: AnyHashable) {
        lookers.remove(by)
        if lookers.isEmpty { stop() }
    }

    public func connected() {
        isConnected = true
        resume()
    }

    /// The connection is gone. The helper waits all the same, and is asked how it stands after the next
    /// hello.
    public func lost() {
        isConnected = false
        rest()
        if shown == .asked { show(.nothing) }
    }

    /// The helper is another, or there is none.
    public func forget() {
        lost()
        show(.nothing)
    }

    /// How an asking ended. An answer to an older one is dropped.
    public func answered(_ asking: Asking, _ outcome: Outcome) {
        guard asking.turn == turn else { return }
        switch outcome {
        case let .done(reply): took(reply.passcode)
        case let .refused(error): show(.failed(error.message.trimmed.nonEmpty ?? Says.noPasscode))
        // The digits on the screen are good all the same.
        case .lost where hasDigits: later()
        case .lost(connected: true): show(.failed(Says.unanswered(connected: true)))
        case .lost: show(.nothing)
        }
    }

    private func took(_ came: Passcode?) {
        guard let came else { return show(.failed(Says.noPasscode)) }
        if came.open, let digits = came.digits {
            show(.digits(digits, name: came.name, minutes: came.seconds.map { max(1, ($0 + 59) / 60) }))
            later()
        } else if came.added {
            show(.nothing)
            taken()
        } else {
            show(.ranOut)
        }
    }

    private func ask(open: Bool?) {
        stop()
        turn += 1
        send(Asking(turn: turn, open: open))
    }

    private func resume() {
        if hasDigits, isConnected, !lookers.isEmpty, pending == nil { ask(open: nil) }
    }

    private func later() {
        stop()
        guard isConnected, !lookers.isEmpty else { return }
        pending = clock.after(Self.asksAgain) { [weak self] in
            self?.pending = nil
            self?.ask(open: nil)
        }
    }

    private func stop() {
        pending?.cancel()
        pending = nil
    }

    /// What is still to be answered is of no matter any more.
    private func rest() {
        stop()
        turn += 1
    }

    private func show(_ now: Shown) {
        guard now != shown else { return }
        shown = now
        changed()
    }

    /// How long after an answer the helper is asked how it stands, while the digits are in sight, in
    /// milliseconds.
    public static let asksAgain = 2_000
}
