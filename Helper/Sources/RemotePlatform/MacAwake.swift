// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import Foundation
import IOKit.pwr_mgt

/// What macOS says of the Mac's sleep, and what it is told.
public enum MacAwake {
    /// When the Mac last woke, also where it woke with its screen off, in seconds since 1970. 0 when it has
    /// not slept since it was started, or when macOS does not say. `man 3 sysctl` has the name.
    public static func lastWake() -> Double {
        var time = timeval()
        var size = MemoryLayout<timeval>.size
        guard sysctlbyname("kern.waketime", &time, &size, nil, 0) == 0 else { return 0 }
        return Double(time.tv_sec) + Double(time.tv_usec) / 1_000_000
    }

    private static let lock = NSLock()
    private nonisolated(unsafe) static var assertion = IOPMAssertionID(0)

    /// Tells macOS that a user is active, which wakes a Mac fully and turns its screen on. It holds for as
    /// long as the Mac's settings leave the screen on. Music that plays keeps the Mac awake after that.
    /// False when macOS did not take it.
    public static func saySomebodyIsThere() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return IOPMAssertionDeclareUserActivity(
            "RateCue Remote: a remote starts music" as CFString, kIOPMUserActiveLocal, &assertion
        ) == kIOReturnSuccess
    }
}
