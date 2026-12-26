// SPDX-License-Identifier: GPL-3.0-only

/// Whether a state the helper sent is shown at once.
///
/// One look at Music that comes to nothing makes a state with no track in it, and the look after it has the track again, often a
/// quarter of a second later. Shown as they come, all that is on the screen would go and come back, and what the listener had
/// opened for that track would be closed. So the state before stays on show for a while, and the one without the track is shown
/// when Music has not answered by then.
///
/// Every other state is shown as it comes: that Music was closed, that nothing plays, and that there is no connection.
public final class StateWatch {
    private let clock: any RunningClock
    private let show: (RemoteState?) -> Void
    private var shown: RemoteState?
    /// The state that waits to be shown, and what it waits on.
    private var held: RemoteState?
    private var pending: (any Pending)?

    public init(clock: any RunningClock, show: @escaping (RemoteState?) -> Void) {
        self.clock = clock
        self.show = show
    }

    /// The helper sent a state. With nil there is no connection, and so none.
    public func came(_ state: RemoteState?) {
        guard Self.stays(shown, though: state, since: 0) else { return put(on: state) }
        held = state
        // Another such look has it wait no longer, and the newest is the one that is shown.
        if pending == nil { pending = clock.after(Self.waits) { [weak self] in if let self { put(on: held) } } }
    }

    private func put(on state: RemoteState?) {
        pending?.cancel()
        pending = nil
        held = nil
        shown = state
        show(state)
    }

    /// How long the state before stays on show, in milliseconds. The helper looks again within a second at a Music that left it
    /// without an answer. At one that answered with an error, helpers up to 0.3.11 look again at the fifth second, unless a command
    /// brings a look before that.
    public static let waits = 6_000

    /// True while `shown` stays on show though `came` was sent after it. `since` is how long ago the first such state was sent, in
    /// milliseconds.
    public static func stays(_ shown: RemoteState?, though came: RemoteState?, since: Int) -> Bool {
        guard let came, came.says(Notices.musicNotAnswering), shown?.track != nil else { return false }
        return since < waits
    }
}
