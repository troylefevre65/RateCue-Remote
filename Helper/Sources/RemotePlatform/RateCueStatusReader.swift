// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import RemoteCore

/// Reads the snapshot RateCue's menu app writes. A snapshot is trusted only as RateCue's own
/// `menu-status` command trusts it: no more than five seconds old, and written by a process that is
/// a running application with RateCue's identifier.
///
/// The system's list of running applications leaves RateCue out for a moment now and then while it runs, as it does Music. Until
/// Dec 27, 2026 such a look had the remotes say that RateCue was not running, and show no format until the look after it. So a
/// process that the list has nobody for is asked about at the kernel before it is taken for gone.
public struct RateCueStatusReader {
    public static let bundleIdentifier = "org.ratecue.RateCue"

    public let url: URL
    /// The identifier that the list of running applications has for a process. Nil where the list has nobody for it.
    var listed: (Int32) -> String? = { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
    /// Whether a process runs RateCue's executable, by the kernel's word.
    var runsRateCue: (Int32) -> Bool = { RunningProgram.runs($0, "/RateCue.app/Contents/MacOS/RateCue") }

    public init(url: URL? = nil) {
        self.url = url ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/RateCue/menu-status.json")
    }

    /// The status, or nil when RateCue is not running or its snapshot cannot be trusted.
    public func read(now: Date = Date()) -> RateCueStatus? {
        guard let data = try? Data(contentsOf: url), let status = try? RateCueStatus.parse(data),
              status.isFresh(at: now), isRateCue(status.processIdentifier) else { return nil }
        return status
    }

    /// Whether a process is RateCue. An application of another name at that number is not, and nobody else is asked then.
    private func isRateCue(_ process: Int32) -> Bool {
        if let identifier = listed(process) { return identifier == Self.bundleIdentifier }
        return runsRateCue(process)
    }
}
