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
    /// The home folder, which has the account's name in it, as macOS writes it into an error about a file: as a path, and as
    /// an address, where a space is %20.
    private let home: [String]
    private let toTerminal = isatty(STDERR_FILENO) != 0
    private let stamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    public init(
        folder: URL = HelperLog.folder, largest: Int = HelperLog.largest, home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) {
        url = folder.appendingPathComponent("helper.log")
        previous = folder.appendingPathComponent("helper.previous.log")
        self.largest = largest
        let address = home.absoluteString.replacingOccurrences(of: "file://", with: "")
        self.home = [home.path, address.hasSuffix("/") ? String(address.dropLast()) : address].filter { $0.count > 1 }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    public func write(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        // One line to an entry, whatever was handed in, and the home folder as `~`.
        let said = home.reduce(line) { $0.replacingOccurrences(of: $1, with: "~") }.replacingOccurrences(of: "\n", with: " ")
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

    /// The time in the states that the remotes are told: the Mac's as the helper first gave it, and from there on by the clock
    /// above. A remote works out where the track is from these stamps and its own running clock, and holds them against no time of
    /// day. The Mac's own clock can be set back while a track plays, and stamps by that one have the track ahead of the music by as
    /// much, for as long as the connection holds.
    public static let told: @Sendable () -> Date = {
        let began = Date(), at = continuous()
        return { began.addingTimeInterval(continuous() - at) }
    }()
}
