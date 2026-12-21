// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import RemoteCore

/// Reads the snapshot RateCue's menu app writes. A snapshot is trusted only as RateCue's own
/// `menu-status` command trusts it: no more than five seconds old, and written by a process that is
/// a running application with RateCue's identifier.
public struct RateCueStatusReader {
    public static let bundleIdentifier = "org.ratecue.RateCue"

    public let url: URL

    public init(url: URL? = nil) {
        self.url = url ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/RateCue/menu-status.json")
    }

    /// The status, or nil when RateCue is not running or its snapshot cannot be trusted.
    public func read(now: Date = Date()) -> RateCueStatus? {
        guard let data = try? Data(contentsOf: url), let status = try? RateCueStatus.parse(data),
              status.isFresh(at: now),
              NSRunningApplication(processIdentifier: status.processIdentifier)?.bundleIdentifier == Self.bundleIdentifier
        else { return nil }
        return status
    }
}
