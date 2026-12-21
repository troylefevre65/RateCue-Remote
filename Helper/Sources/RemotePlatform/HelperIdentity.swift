// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import Security

/// The helper's own certificate and key, which every handset records at pairing and checks at each
/// connection after.
///
/// It is made once, by the system's own `openssl`, and kept in the helper's folder in files only the
/// helper's account can read. It is not in the keychain: a keychain item asks the person at the Mac
/// before a changed program may use it, and the helper has nobody at the Mac to ask.
public struct HelperIdentity {
    public let identity: SecIdentity
    /// The certificate, in DER.
    public let certificate: Data

    /// SHA-256 of the certificate, 64 hexadecimal digits: what a handset records.
    public var fingerprint: String { Fingerprint.sha256(certificate) }

    public enum Failure: Error, CustomStringConvertible {
        case couldNotMake(String)
        case couldNotRead(String)

        public var description: String {
            switch self {
            case let .couldNotMake(reason): "The helper's certificate could not be made: \(reason)"
            case let .couldNotRead(reason): "The helper's certificate could not be read: \(reason)"
            }
        }
    }

    /// The identity kept in `folder`, made first when there is none.
    public static func loadOrMake(in folder: URL = HelperFile.folder) throws -> HelperIdentity {
        let archive = folder.appendingPathComponent("identity.p12")
        let passphrase = folder.appendingPathComponent("identity.pass")
        if !FileManager.default.fileExists(atPath: archive.path) || !FileManager.default.fileExists(atPath: passphrase.path) {
            try make(archive: archive, passphrase: passphrase)
        }
        return try load(archive: archive, passphrase: passphrase)
    }

    static func load(archive: URL, passphrase: URL) throws -> HelperIdentity {
        let data = try Data(contentsOf: archive)
        let phrase = try String(contentsOf: passphrase, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        // Into this process's memory only. Nothing is added to the keychain.
        let options: [CFString: Any] = [kSecImportExportPassphrase: phrase, kSecImportToMemoryOnly: true]
        var items: CFArray?
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess, let first = (items as? [[CFString: Any]])?.first,
              let found = first[kSecImportItemIdentity] else {
            throw Failure.couldNotRead("the archive was refused (\(status))")
        }
        let identity = found as! SecIdentity
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else {
            throw Failure.couldNotRead("the archive holds no certificate")
        }
        return HelperIdentity(identity: identity, certificate: SecCertificateCopyData(certificate) as Data)
    }

    /// Makes a P-256 key and a certificate for it, good for ten years, and packs both into `archive`.
    /// The key is written nowhere but inside the helper's folder, and the loose copy is removed.
    static func make(archive: URL, passphrase: URL) throws {
        let folder = archive.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        let work = folder.appendingPathComponent(".making-\(ProcessInfo.processInfo.processIdentifier)")
        try? FileManager.default.removeItem(at: work)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: work) }

        let key = work.appendingPathComponent("key.pem").path
        let certificate = work.appendingPathComponent("certificate.pem").path
        let packed = work.appendingPathComponent("identity.p12")
        let phraseFile = work.appendingPathComponent("identity.pass")
        guard FileManager.default.createFile(atPath: phraseFile.path, contents: Data(try HelperFile.newToken().utf8), attributes: [.posixPermissions: 0o600]) else {
            throw Failure.couldNotMake("the folder could not be written")
        }
        try openssl(["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: key)
        try openssl(["req", "-x509", "-new", "-key", key, "-sha256", "-days", "3650", "-subj", "/CN=RateCue Remote helper", "-out", certificate])
        // The passphrase is read from its file, so that it is never among a command's arguments.
        try openssl(["pkcs12", "-export", "-inkey", key, "-in", certificate, "-name", "RateCue Remote helper", "-out", packed.path, "-passout", "file:\(phraseFile.path)"])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: packed.path)

        try? FileManager.default.removeItem(at: archive)
        try? FileManager.default.removeItem(at: passphrase)
        try FileManager.default.moveItem(at: phraseFile, to: passphrase)
        try FileManager.default.moveItem(at: packed, to: archive)
    }

    private static func openssl(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = arguments
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = Pipe()
        process.environment = ["PATH": "/usr/bin:/bin"]
        do {
            try process.run()
        } catch {
            throw Failure.couldNotMake("/usr/bin/openssl could not be run: \(error.localizedDescription)")
        }
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw Failure.couldNotMake("openssl \(arguments[0]) ended with \(process.terminationStatus): \(said.prefix(200))")
        }
    }
}

/// The paired handsets, kept in the helper's folder in a file only its account can read. The file
/// holds each handset's name and the SHA-256 of its token, and no token.
public enum HandsetFile {
    public static var url: URL { HelperFile.folder.appendingPathComponent("handsets.json") }

    public static func read(from url: URL = HandsetFile.url) -> HandsetList {
        load(from: url).list
    }

    /// The list, and what went wrong reading it, if anything did. A file that is there and cannot be
    /// read is moved aside under a name that says so, and not written over: the helper then starts
    /// with no handsets, and what the file held can still be looked at.
    public static func load(from url: URL = HandsetFile.url) -> (list: HandsetList, problem: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (HandsetList(), nil) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let data = try? Data(contentsOf: url), let list = try? decoder.decode(HandsetList.self, from: data) {
            return (list, nil)
        }
        let aside = url.deletingLastPathComponent().appendingPathComponent("handsets.unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        return (HandsetList(), "The list of handsets could not be read. It was kept as \(aside.lastPathComponent), and every handset has to pair again.")
    }

    public static func write(_ list: HandsetList, to url: URL = HandsetFile.url) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try HelperFile.writePrivately(try encoder.encode(list), to: url)
    }
}

/// This Mac's addresses on the home network, for the pairing's QR code.
public enum LocalAddresses {
    public static func ipv4() -> [String] {
        var found: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var entry = list
        while let current = entry {
            defer { entry = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, let address = current.pointee.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let text = String(cString: host)
            if PeerScope.classify(text) == .home, !found.contains(text) { found.append(text) }
        }
        return found
    }
}
