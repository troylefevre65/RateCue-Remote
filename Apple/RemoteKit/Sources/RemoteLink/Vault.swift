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
    /// The pairing, or nil when there is none that can be read.
    func read() -> Pairing?
    /// Keeps a pairing in place of any other. False when the device would not.
    func keep(_ pairing: Pairing) -> Bool
    func forget()
}

/// The device's keychain. The token is what lets a device act as this remote, so the pairing is kept
/// there whole, for this device alone: it is in no backup and goes to no other device.
public final class Vault: PairingStore {
    private struct Kept: Codable {
        var helper: String
        var certificate: String
        var host: String
        var port: Int
        var token: String
        var handsetName: String
        var handsetID: String
    }

    private let service: String
    private let options: UserDefaults
    private static let begun = "pairing.begun"

    /// The keychain outlives the app: what an app that was removed had kept is there for the next one.
    /// Removing the app is to forget the pairing, as it does everything else, so an app that has kept
    /// nothing yet puts away what it finds.
    public init(service: String = "org.ratecue.remote", options: UserDefaults = .standard) {
        self.service = service
        self.options = options
        if !options.bool(forKey: Self.begun) { forget() }
    }

    private var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "pairing", kSecUseDataProtectionKeychain: true]
    }

    public func read() -> Pairing? {
        var item: CFTypeRef?
        let query = query.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data,
              let kept = try? JSONDecoder().decode(Kept.self, from: data), let certificate = Fingerprint(parsing: kept.certificate),
              (1...65_535).contains(kept.port), !kept.token.isEmpty else { return nil }
        return Pairing(
            helper: kept.helper, certificate: certificate, host: kept.host, port: kept.port, token: kept.token, handsetName: kept.handsetName,
            handsetID: kept.handsetID
        )
    }

    public func keep(_ pairing: Pairing) -> Bool {
        let kept = Kept(
            helper: pairing.helper, certificate: pairing.certificate.hex, host: pairing.host, port: pairing.port, token: pairing.token,
            handsetName: pairing.handsetName, handsetID: pairing.handsetID
        )
        guard let data = try? JSONEncoder().encode(kept) else { return false }
        let changed = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if changed == errSecItemNotFound {
            let item = query.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
            guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
        } else if changed != errSecSuccess {
            return false
        }
        options.set(true, forKey: Self.begun)
        return true
    }

    public func forget() { SecItemDelete(query as CFDictionary) }
}
