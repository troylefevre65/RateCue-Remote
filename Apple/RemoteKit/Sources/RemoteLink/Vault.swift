// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules
import Security

/// The helper a remote is paired with, and what lets it act as that remote.
public struct Pairing: Equatable, Sendable {
    /// The helper's name, as it gave it at pairing.
    public var helper: String
    public var certificate: Fingerprint
    public var host: String
    public var port: Int
    public var token: String
    /// What the Mac's list calls this remote: its name, and its eight-digit identifier.
    public var handsetName: String
    public var handsetID: String

    public init(helper: String, certificate: Fingerprint, host: String, port: Int, token: String, handsetName: String, handsetID: String) {
        self.helper = helper
        self.certificate = certificate
        self.host = host
        self.port = port
        self.token = token
        self.handsetName = handsetName
        self.handsetID = handsetID
    }

    /// Whose the files are that are kept for a helper: as much of its certificate as names it.
    public var mark: String { certificate.id }
}

/// Where the pairing is kept between two starts of the app.
public protocol PairingStore: AnyObject {
    /// The pairing, or nil when there is none that can be read now.
    func read() -> Pairing?
    /// Keeps a pairing in place of any other. False when the device would not.
    func keep(_ pairing: Pairing) -> Bool
    func forget()
}

/// A place for a few bytes.
protocol Place {
    func read() -> Data?
    func write(_ data: Data) -> Bool
    func remove()
}

/// The device's keychain. The token is what lets a device act as this remote, so the pairing is kept there whole, for
/// this device alone: it is in no backup and goes to no other device.
///
/// The keychain outlives the app: what an app that was removed had kept is there for the next one. Removing the app is
/// to forget the pairing, as it does everything else. So the pairing has a word with it that was made up as it was
/// kept, the app keeps the same word where it goes with the app, and a pairing with another word is passed over. Nothing
/// is deleted at a start: iOS may start an app before the device was first unlocked, when neither can be read, and that
/// is not to look like an app that was just installed.
public final class Vault: PairingStore {
    private struct Kept: Codable {
        var word: String?
        var helper: String
        var certificate: String
        var host: String
        var port: Int
        var token: String
        var handsetName: String
        var handsetID: String
    }

    private let item: any Place
    private let word: any Place

    public convenience init() { self.init(item: KeychainItem(), word: InstallWord()) }

    init(item: any Place, word: any Place) {
        self.item = item
        self.word = word
    }

    public func read() -> Pairing? {
        guard let mine = word.read(), !mine.isEmpty, let data = item.read(), let kept = try? JSONDecoder().decode(Kept.self, from: data),
              kept.word.map({ Data($0.utf8) }) == mine, let certificate = Fingerprint(parsing: kept.certificate), (1...65_535).contains(kept.port),
              !kept.token.isEmpty else { return nil }
        return Pairing(
            helper: kept.helper, certificate: certificate, host: kept.host, port: kept.port, token: kept.token, handsetName: kept.handsetName,
            handsetID: kept.handsetID
        )
    }

    public func keep(_ pairing: Pairing) -> Bool {
        // The word stays the same for as long as the app is installed, so that a pairing kept with it is good also where only
        // one of the two could be written.
        let mine = word.read().flatMap { $0.isEmpty ? nil : String(decoding: $0, as: UTF8.self) } ?? UUID().uuidString
        let kept = Kept(
            word: mine, helper: pairing.helper, certificate: pairing.certificate.hex, host: pairing.host, port: pairing.port, token: pairing.token,
            handsetName: pairing.handsetName, handsetID: pairing.handsetID
        )
        guard let data = try? JSONEncoder().encode(kept) else { return false }
        return word.write(Data(mine.utf8)) && item.write(data)
    }

    public func forget() { item.remove() }
}

/// The app's one item in the keychain.
private struct KeychainItem: Place {
    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "org.ratecue.remote", kSecAttrAccount: "pairing", kSecUseDataProtectionKeychain: true]
    }

    func read() -> Data? {
        var item: CFTypeRef?
        let query = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }

    func write(_ data: Data) -> Bool {
        let changed = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        guard changed == errSecItemNotFound else { return changed == errSecSuccess }
        let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func remove() { SecItemDelete(query as CFDictionary) }
}

/// The word that goes with the app. It is no secret.
private struct InstallWord: Place {
    #if os(tvOS)
    // An Apple TV keeps no file of an app for good, and is never locked.
    private static let key = "pairing.word"

    func read() -> Data? { UserDefaults.standard.string(forKey: Self.key).map { Data($0.utf8) } }
    func write(_ data: Data) -> Bool {
        UserDefaults.standard.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
        return true
    }
    func remove() { UserDefaults.standard.removeObject(forKey: Self.key) }
    #else
    // A file, and not the app's defaults: those are empty before the first unlock, and may stay so in an app that was
    // started then.
    private var file: URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("pairing.word")
    }

    func read() -> Data? { file.flatMap { try? Data(contentsOf: $0) } }
    func write(_ data: Data) -> Bool {
        guard let file, (try? data.write(to: file, options: .atomic)) != nil else { return false }
        return true
    }
    func remove() { if let file { try? FileManager.default.removeItem(at: file) } }
    #endif
}
