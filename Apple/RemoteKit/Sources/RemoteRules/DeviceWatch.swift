// SPDX-License-Identifier: GPL-3.0-only

/// Whether the device has the playing track's format, and when it is said in plain view that it does not.
///
/// Both the answer and the words are RateCue's, and they stand behind the tap on the format. Where the device differs and RateCue does
/// not mean it to, they are said without a tap as well, once that has been so for `waits` without a break. At a change of track the
/// device may be at the other track's format for a moment, before the change or after it.
///
/// It is not said without a tap while Music does not play, nor where RateCue is not set to switch the device: whoever has that off has
/// chosen the device's format.
///
/// The helper sends a state when something is another than it was, so none comes because the time is up. `changed` is called then.
public final class DeviceWatch {
    private let clock: any RunningClock
    private let changed: () -> Void
    private var shown: RemoteState?
    private var waiting: (any Pending)?
    /// True once the device has differed for `waits`, and until it does not.
    private var isDue = false

    public init(clock: any RunningClock, changed: @escaping () -> Void) {
        self.clock = clock
        self.changed = changed
    }

    /// What is said in plain view, in RateCue's words. Nil while there is nothing to say.
    public var notice: String? { isDue ? Self.notice(shown, since: Self.waits) : nil }

    /// A state is on show. With nil there is no connection, and so none.
    public func state(_ state: RemoteState?) {
        shown = state
        guard Self.isAmiss(state) else {
            waiting?.cancel()
            waiting = nil
            isDue = false
            return
        }
        guard !isDue, waiting == nil else { return }
        waiting = clock.after(Self.waits) { [weak self] in
            self?.waiting = nil
            self?.isDue = true
            self?.changed()
        }
    }

    /// How long the device has to differ before it is said without a tap, in milliseconds.
    public static let waits = 5_000

    /// What is said in plain view of a device that has differed for `since` milliseconds. Nil where nothing is.
    public static func notice(_ state: RemoteState?, since: Int) -> String? {
        isAmiss(state) && since >= waits ? state?.device?.matchText : nil
    }

    private static func isAmiss(_ state: RemoteState?) -> Bool {
        guard let state, let device = state.device else { return false }
        return device.match == .differs && device.matchText != nil && device.switching && state.music.player == .playing
    }

    /// What stands of the device behind the tap: its format on a line of its own, RateCue's words, or both.
    public struct Said: Equatable, Sendable {
        public var format: String?
        public var match: String?
    }

    /// What is said of the device behind the tap on the format. RateCue's words for a difference have the device's format in them, and
    /// stand alone then. While they are `noticed`, which is said in plain view, they are not said here a second time.
    public static func behindTheTap(_ state: RemoteState, noticed: Bool) -> Said? {
        guard let device = state.device else { return nil }
        let format = FormatWords.device(device)
        guard !noticed, let match = device.matchText else { return Said(format: format) }
        return Said(format: match.contains(format) ? nil : format, match: match)
    }
}
