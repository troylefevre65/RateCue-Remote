// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Security

/// Where a running helper says how to reach it from its own Mac: the port it listens on and the
/// token a client must present. Only the account that runs the helper can read the file.
///
/// This is how `remotectl` finds the helper before pairing exists. A handset on the network never
/// reads it.
public struct HelperFile: Codable, Equatable {
    public let port: UInt16
    public let token: String
    public let processIdentifier: Int32
    /// SHA-256 of the helper's certificate, which a client on this Mac checks as a handset does.
    public let certificate: String

    public init(port: UInt16, token: String, certificate: String, processIdentifier: Int32 = ProcessInfo.processInfo.processIdentifier) {
        self.port = port
        self.token = token
        self.certificate = certificate
        self.processIdentifier = processIdentifier
    }

    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/RateCueRemote")
    }

    public static var url: URL { folder.appendingPathComponent("helper.json") }

    /// 256 random bits from the system, as 64 hexadecimal digits.
    public static func newToken() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw CocoaError(.featureUnsupported)
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    public func write(to url: URL = HelperFile.url) throws {
        try Self.writePrivately(try JSONEncoder().encode(self), to: url)
    }

    /// Writes a file only this account can read, in a folder only this account can open. The file
    /// is made with its permissions already narrow, and then moved into place.
    public static func writePrivately(_ data: Data, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let temporary = folder.appendingPathComponent(".\(url.lastPathComponent)-\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.removeItem(at: temporary)
        guard FileManager.default.createFile(atPath: temporary.path, contents: data, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        _ = try FileManager.default.replaceItemAt(url, withItemAt: temporary)
    }

    public static func read(from url: URL = HelperFile.url) throws -> HelperFile {
        try JSONDecoder().decode(HelperFile.self, from: Data(contentsOf: url))
    }

    /// Takes the lock that says a helper is running for this account, and keeps it for as long as the
    /// process lives. False when another helper holds it.
    ///
    /// The system lets the lock go when its holder dies, however it dies. A process identifier in a
    /// file does not: after a power cut the file would name a number that some other program may
    /// since have been given, and the helper would refuse to start for as long as that program ran.
    public static func takeLock(in folder: URL = HelperFile.folder) throws -> Bool {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let descriptor = open(folder.appendingPathComponent("helper.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            heldLock = descriptor
            return true
        }
        close(descriptor)
        return false
    }

    /// True when a helper holds the lock: one is running for this account.
    public static func isRunning(in folder: URL = HelperFile.folder) -> Bool {
        let descriptor = open(folder.appendingPathComponent("helper.lock").path, O_RDWR | O_CLOEXEC)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 {
            flock(descriptor, LOCK_UN)
            return false
        }
        return true
    }

    nonisolated(unsafe) private static var heldLock: Int32 = -1

    /// Removes the file if it is this process's own.
    public static func remove(at url: URL = HelperFile.url) {
        guard let file = try? read(from: url), file.processIdentifier == ProcessInfo.processInfo.processIdentifier else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
