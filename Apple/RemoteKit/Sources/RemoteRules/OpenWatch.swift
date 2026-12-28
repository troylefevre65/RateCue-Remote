// SPDX-License-Identifier: GPL-3.0-only

/// Music from a tap on "Open Music" until it is there, and a Music that was closed a moment ago.
///
/// The helper answers `openMusic` once macOS has been asked, and the state says that Music is open. So the button is closed from the
/// tap until a state has Music open, until the helper refuses or gives no answer, or until the connection goes. Where no state has it
/// by `waits` after the answer, that is said and the button is open again. A second request does no harm: the helper does nothing
/// about a Music that is open.
///
/// A Music that has just been opened runs before it answers. On the Hi-Fi Mac one that was opened again after a week's running answered
/// nothing for 66 seconds. That is no fault, so for a while after a state had Music closed it is said to be starting, whoever opened
/// it. The time goes on without a connection: a device that is put away after the tap has none.
public final class OpenWatch {
    private let clock: any RunningClock
    private let late: () -> Void
    private let changed: () -> Void

    /// True from the tap until the wait for Music has ended.
    public private(set) var opening = false
    private var waiting: (any Pending)?

    /// True while the state on show has Music closed.
    private var isClosed = false
    /// When the last state that had Music closed went from show. Nil once Music has answered after it.
    private var closedAt: Int?
    private var starting: (any Pending)?

    /// `late` is called when Music has not come in time, and `changed` when a Music that was starting is so no longer without a state
    /// that says it.
    public init(clock: any RunningClock, late: @escaping () -> Void, changed: @escaping () -> Void) {
        self.clock = clock
        self.late = late
        self.changed = changed
    }

    /// How long ago a state last had Music closed, in milliseconds. Nil when Music has answered since, and when none had.
    public var sinceClosed: Int? { isClosed ? 0 : closedAt.map { clock.tick() - $0 } }

    /// The button was tapped, and the helper is asked.
    public func asked() {
        stop()
        opening = true
    }

    /// The helper has answered: macOS was asked, or nothing came of it. A state that has Music open may have come before.
    public func answered(taken: Bool) {
        guard opening else { return }
        guard taken else { return stop() }
        waiting = clock.after(Self.waits) { [weak self] in
            self?.stop()
            self?.late()
        }
    }

    /// A state is shown. With nil there is no connection, and what was asked over the last one is not heard of again.
    public func state(_ state: RemoteState?) {
        starting?.cancel()
        starting = nil
        // The helper sends a state when something is another than it was. So Music was closed for as long as the one that had it so was
        // on show, which may be an hour, and not only as that came.
        if isClosed { closedAt = clock.tick() }
        isClosed = state?.music.running == false
        guard !isClosed else { return }
        stop()
        guard let state else { return }
        guard state.says(Notices.musicNotAnswering), let sinceClosed, Self.isStarting(sinceClosed) else { return closedAt = nil }
        // A Music that goes on not answering has the helper send no state by which the words would change.
        starting = clock.after(Self.starts - sinceClosed) { [weak self] in
            self?.starting = nil
            self?.closedAt = nil
            self?.changed()
        }
    }

    /// The helper is another, or there is none.
    public func forget() {
        stop()
        starting?.cancel()
        starting = nil
        isClosed = false
        closedAt = nil
    }

    private func stop() {
        waiting?.cancel()
        waiting = nil
        opening = false
    }

    /// How long after the helper's answer a state with Music open is waited for, in milliseconds.
    public static let waits = 20_000

    /// How long a Music that was closed may go without answering and is said to be starting, in milliseconds: nearly three times the
    /// longest that was seen.
    public static let starts = 180_000

    /// True for a Music that does not answer and was closed so many milliseconds ago.
    public static func isStarting(_ sinceClosed: Int?) -> Bool { sinceClosed.map { $0 < starts } ?? false }
}
