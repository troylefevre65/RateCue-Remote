// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules

/// The device's running clock, which calls back on the main queue. The rules, the session and the
/// connection are all used from there.
public final class MainClock: RunningClock {
    private struct Later: Pending {
        let work: DispatchWorkItem
        func cancel() { work.cancel() }
    }

    public init() {}

    /// It runs while the device sleeps, as the time a list was read does not stand still meanwhile.
    public func tick() -> Int { Int(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) / 1_000_000) }

    public func after(_ millis: Int, _ action: @escaping () -> Void) -> any Pending {
        let work = DispatchWorkItem(block: action)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(millis), execute: work)
        return Later(work: work)
    }
}
