// SPDX-License-Identifier: GPL-3.0-only

/// Whether a state the helper sent is shown at once.
///
/// One look at Music that gets no answer makes a state with no track in it, and the look after it, often a quarter of a second
/// later, has the track again. Shown as they come, all that is on the screen would go and come back, and what the listener had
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
        if let state, state.says(Notices.musicNotAnswering), shown?.track != nil {
            held = state
            if pending == nil { pending = clock.after(Self.waits) { [weak self] in if let self { put(on: held) } } }
        } else {
            put(on: state)
        }
    }

    private func put(on state: RemoteState?) {
        pending?.cancel()
        pending = nil
        held = nil
        shown = state
        show(state)
    }

    /// How long the state before stays on show, in milliseconds. The helper asks Music again within a second of a look that got no
    /// answer.
    public static let waits = 4_000
}
