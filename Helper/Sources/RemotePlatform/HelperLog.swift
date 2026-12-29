// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The helper's own log: what it did, with the time. It holds no token, no search text and no name of the listener's:
/// a report that everybody can read asks for it.
///
/// The helper keeps the file itself, so that it can keep it small: when the file passes one
/// megabyte it becomes `helper.previous.log` and a new one is begun. So the two together never hold
/// more than about two megabytes, however long the helper runs. Lines also go to the terminal when
/// there is one.
public final class HelperLog {
    public static let largest = 1_000_000

    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/RateCueRemote")
    }

    private let url: URL
    private let previous: URL
    private let largest: Int
    private let lock = NSLock()
    /// The path of the home folder, which has the account's name in it. macOS puts the whole path of a file into an error.
    private let home = FileManager.default.homeDirectoryForCurrentUser.path
    private let toTerminal = isatty(STDERR_FILENO) != 0
    private let stamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    public init(folder: URL = HelperLog.folder, largest: Int = HelperLog.largest) {
        url = folder.appendingPathComponent("helper.log")
        previous = folder.appendingPathComponent("helper.previous.log")
        self.largest = largest
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    public func write(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        // One line to an entry, whatever was handed in, and the home folder as `~`.
        let said = (home.count > 1 ? line.replacingOccurrences(of: home, with: "~") : line).replacingOccurrences(of: "\n", with: " ")
        let text = "\(stamp.string(from: Date()))  \(said)\n"
        if toTerminal { FileHandle.standardError.write(Data(text.utf8)) }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size + text.utf8.count > largest {
            try? FileManager.default.removeItem(at: previous)
            try? FileManager.default.moveItem(at: url, to: previous)
        }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: Data(text.utf8))
    }
}

/// Seconds on a clock that goes on counting while the Mac sleeps. The pairing's two minutes and a
/// connection's silence are measured on it, so that neither outlasts a night's sleep.
public enum Clocks {
    public static func continuous() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }
}
