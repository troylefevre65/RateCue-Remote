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
///
/// **One key in 256 makes an archive that macOS cannot use.** The key is a number of 32 bytes. Where
/// it begins with a zero byte, macOS's `openssl`, LibreSSL 3.3.6, writes it a byte shorter, and
/// macOS's import then says that all went well and gives nothing. It is so each time such an
/// archive is read, and never with another: of 1,500 made at the development Mac on Dec 25, 2026,
/// five could not be used, and those were the five with such a key. A helper up to 0.3.9 kept what
/// it had made without looking at it, and with such a key could not start, at that Mac, ever. So
/// an archive is read before it is kept, and one that an earlier helper left is made anew.
public struct HelperIdentity {
    public let identity: SecIdentity
    /// The certificate, in DER.
    public let certificate: Data

    /// SHA-256 of the certificate, 64 hexadecimal digits: what a handset records.
    public var fingerprint: String { Fingerprint.sha256(certificate) }

    public enum Failure: Error, CustomStringConvertible {
        case couldNotMake(String)
        case couldNotRead(String)
        /// The archive was opened and macOS found nothing in it that it can use, now or later.
        case holdsNothing

        public var description: String {
            switch self {
            case let .couldNotMake(reason): "The helper's certificate could not be made: \(reason)"
            case let .couldNotRead(reason): "The helper's certificate could not be read: \(reason)"
            case .holdsNothing: "The helper's certificate could not be read: macOS found nothing it can use in the archive"
            }
        }
    }

    /// The identity kept in `folder`, made first when there is none that macOS can use.
    ///
    /// Only an archive that macOS opens and finds nothing in is made anew. No handset can have
    /// paired with a helper that had it, since that helper never started. One that cannot be read
    /// for any other reason is left as it is: with another certificate every handset would have to
    /// be paired again. `log` is told when one is made in the place of another.
    public static func loadOrMake(in folder: URL = HelperFile.folder, log: (String) -> Void = { _ in }) throws -> HelperIdentity {
        let archive = folder.appendingPathComponent("identity.p12")
        let passphrase = folder.appendingPathComponent("identity.pass")
        if FileManager.default.fileExists(atPath: archive.path), FileManager.default.fileExists(atPath: passphrase.path) {
            do {
                return try load(archive: archive, passphrase: passphrase)
            } catch Failure.holdsNothing {
                log("The certificate in the helper's folder is one macOS can use nothing of, and another is made in its place.")
            }
        }
        try make(archive: archive, passphrase: passphrase)
        return try load(archive: archive, passphrase: passphrase)
    }

    static func load(archive: URL, passphrase: URL) throws -> HelperIdentity {
        let data = try Data(contentsOf: archive)
        let phrase = try String(contentsOf: passphrase, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        // Into this process's memory only. Nothing is added to the keychain.
        let options: [CFString: Any] = [kSecImportExportPassphrase: phrase, kSecImportToMemoryOnly: true]
        var items: CFArray?
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &items)
        guard status == errSecSuccess else { throw Failure.couldNotRead("the archive was refused (\(status))") }
        guard let found = (items as? [[CFString: Any]])?.first?[kSecImportItemIdentity] else { throw Failure.holdsNothing }
        let identity = found as! SecIdentity
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else {
            throw Failure.couldNotRead("the archive holds no certificate")
        }
        return HelperIdentity(identity: identity, certificate: SecCertificateCopyData(certificate) as Data)
    }

    /// Makes a P-256 key and a certificate for it, good for ten years, and packs both into `archive`.
    /// The key is written nowhere but inside the helper's folder, and the loose copy is removed.
    ///
    /// What was made is read, as the helper reads it at every start, before it takes the place of
    /// what was there. One in 256 cannot be, and another is made then. Eight in a row would be
    /// another fault than that one. `newKey` writes a key to the path it is given; the tests have it
    /// write one that begins with a zero byte.
    static func make(
        archive: URL, passphrase: URL,
        newKey: (String) throws -> Void = { try openssl(["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", $0]) }
    ) throws {
        for _ in 1...8 {
            if try makeOnce(archive: archive, passphrase: passphrase, newKey: newKey) { return }
        }
        throw Failure.couldNotMake("macOS could use none of eight that were made")
    }

    /// Makes one, and puts it in its place when macOS can use it. False when macOS cannot.
    private static func makeOnce(archive: URL, passphrase: URL, newKey: (String) throws -> Void) throws -> Bool {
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
        try newKey(key)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: key)
        try openssl(["req", "-x509", "-new", "-key", key, "-sha256", "-days", "3650", "-subj", "/CN=RateCue Remote helper", "-out", certificate])
        // The passphrase is read from its file, so that it is never among a command's arguments.
        try openssl(["pkcs12", "-export", "-inkey", key, "-in", certificate, "-name", "RateCue Remote helper", "-out", packed.path, "-passout", "file:\(phraseFile.path)"])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: packed.path)
        do {
            _ = try load(archive: packed, passphrase: phraseFile)
        } catch Failure.holdsNothing {
            return false
        }

        try? FileManager.default.removeItem(at: archive)
        try? FileManager.default.removeItem(at: passphrase)
        try FileManager.default.moveItem(at: phraseFile, to: passphrase)
        try FileManager.default.moveItem(at: packed, to: archive)
        return true
    }

    static func openssl(_ arguments: [String]) throws {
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

    /// The list as the file has it, and empty where there is no file. Nil for a file that is there and
    /// cannot be read, or is damaged, which is not the same as a list with nobody on it. It changes nothing,
    /// and is for whoever only wants to know: until Dec 28, 2026 the command `status` moved such a file aside,
    /// and said that no remote was paired.
    public static func look(at url: URL = HandsetFile.url) -> HandsetList? { (try? bytes(of: url)).flatMap(list) }

    /// The list for a helper that starts, and what went wrong reading it, if anything did.
    ///
    /// Without a list the helper knows no remote, which is another thing than a list with nobody on it. That
    /// is so for a file that is there and cannot be read: what it holds may be whole, so it is left where it
    /// is, to be read later. One that is read and is damaged has nothing that could be read later. It is moved
    /// aside under a name that says so, and the helper starts with no remotes.
    public static func load(from url: URL = HandsetFile.url) -> (list: HandsetList?, problem: String?) {
        let data: Data
        do {
            data = try bytes(of: url)
        } catch {
            return (nil, "The list of remotes cannot be read: \(error). No remote is let in until it can be, and it is tried again each time one asks.")
        }
        if let list = list(data) { return (list, nil) }
        let aside = url.deletingLastPathComponent().appendingPathComponent("handsets.unreadable-\(Int(Date().timeIntervalSince1970)).json")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
        } catch {
            return (nil, "The list of remotes is damaged, and could not be moved aside: \(error). No remote is let in until it can be, and it is tried again each time one asks.")
        }
        return (HandsetList(), "The list of remotes is damaged. It was kept as \(aside.lastPathComponent), and every remote has to pair again.")
    }

    /// What the file holds. Where there is no file that is an empty list, as before the first pairing.
    private static func bytes(of url: URL) throws -> Data {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return try JSONEncoder().encode(HandsetList())
        }
    }

    private static func list(_ data: Data) -> HandsetList? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(HandsetList.self, from: data)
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
