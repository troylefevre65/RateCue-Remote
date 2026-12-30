// SPDX-License-Identifier: GPL-3.0-only
import CryptoKit
import Foundation

/// The SHA-256 of the helper's certificate. It is what identifies the helper: a paired remote talks
/// to the helper whose certificate has this fingerprint and to no other.
public struct Fingerprint: Hashable, Sendable, CustomStringConvertible {
    private let bytes: [UInt8]

    /// The fingerprint of a certificate in its DER encoding.
    public init(of certificate: Data) { bytes = Array(SHA256.hash(data: certificate)) }

    /// Reads a fingerprint as the protocol writes it: 64 hexadecimal digits. Capital letters are read
    /// too, since they name the same bytes. Nil for anything else.
    public init?(parsing text: String) {
        let digits = Array(text.utf8)
        guard digits.count == 64 else { return nil }
        var read: [UInt8] = []
        for at in stride(from: 0, to: 64, by: 2) {
            guard let high = Self.value(digits[at]), let low = Self.value(digits[at + 1]) else { return nil }
            read.append(high << 4 | low)
        }
        bytes = read
    }

    private static func value(_ digit: UInt8) -> UInt8? {
        switch digit {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): digit - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"): digit - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"): digit - UInt8(ascii: "A") + 10
        default: nil
        }
    }

    /// All 64 hexadecimal digits, in lower case.
    public var hex: String { bytes.map { String(format: "%02x", $0) }.joined() }

    /// The first 16 hexadecimal digits, which the helper advertises as its `id`.
    public var id: String { String(hex.prefix(16)) }

    public var description: String { hex }

    /// True when `certificate`, in its DER encoding, is the one this fingerprint was taken from.
    public func matches(_ certificate: Data) -> Bool { self == Fingerprint(of: certificate) }

    /// Compared without telling by its time how much was the same.
    public static func == (one: Fingerprint, other: Fingerprint) -> Bool {
        zip(one.bytes, other.bytes).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// The six digits that two screens show for a person to compare, when the remote paired by six
    /// typed digits alone and so had no way of its own to know the helper's certificate: the first
    /// eight hexadecimal digits of the fingerprint, read as a number, modulo 1,000,000.
    public var checkNumber: String {
        let value = bytes.prefix(4).reduce(0) { $0 << 8 | Int($1) } % 1_000_000
        return String(format: "%06d", value)
    }
}

/// What a person types where no camera reads the QR code: the twelve digits the Mac shows.
///
/// The first six are the pairing's code, which the helper is sent. The last six say which
/// certificate the helper has, so nothing is sent to another that answers in its place. They are
/// worked out from the certificate and the code together. The code is new for each pairing and is on
/// the Mac's screen alone, so nobody can have a certificate ready that fits.
public struct TypedCode: Equatable, Sendable {
    /// The first six digits.
    public let code: String
    /// The last six. Nil where only six were typed, which is all that a helper up to 0.3.16 shows.
    private let proof: String?

    /// Reads what was typed, with the spaces it is shown with or without them. Nil for anything but
    /// twelve digits or six.
    public init?(typed text: String) {
        let digits = text.unicodeScalars.filter { !$0.properties.isWhitespace }.map(String.init)
        code = digits.prefix(6).joined()
        let rest = digits.dropFirst(6).joined()
        proof = rest.isEmpty ? nil : rest
        guard Proof.isCode(code), rest.isEmpty || Proof.isCode(rest) else { return nil }
    }

    /// What the helper with this certificate shows for the pairing with this code.
    init(code: String, certificate: Fingerprint) {
        self.code = code
        proof = Self.proof(code, certificate)
    }

    private static func proof(_ code: String, _ certificate: Fingerprint) -> String { Fingerprint(of: Data((certificate.hex + code).utf8)).checkNumber }

    /// All of them, without a space.
    var digits: String { code + (proof ?? "") }

    /// True where the digits say which certificate the helper has. Without that a person has to
    /// compare the check numbers once the pairing is made.
    public var namesTheHelper: Bool { proof != nil }

    /// Whether the helper with this certificate is the one that shows these digits. Never true for
    /// six digits, which name none.
    public func fits(_ certificate: Fingerprint) -> Bool { proof == Self.proof(code, certificate) }

    /// Digits as they are typed, in groups of three as the Mac shows them, and no more than twelve.
    public static func spaced(_ text: String) -> String {
        let digits = text.unicodeScalars.filter { ("0"..."9").contains($0) }.prefix(12).map(String.init)
        return stride(from: 0, to: digits.count, by: 3).map { digits[$0..<min($0 + 3, digits.count)].joined() }.joined(separator: " ")
    }
}

/// What a remote offers to be paired: what the person at the Mac was shown.
public enum Proof: Equatable, Sendable {
    /// The one-time secret the camera read from the QR code: 32 hexadecimal digits.
    case secret(String)
    /// The first six of the digits a person typed.
    case code(String)

    /// Read by code points: as a character, a digit with a mark on it stands between two digits.
    public static func isSecret(_ text: String) -> Bool {
        text.unicodeScalars.count == 32 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    public static func isCode(_ text: String) -> Bool { text.unicodeScalars.count == 6 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) } }
}

/// What a pairing QR code holds: where the helper is, which certificate is its own, and a secret
/// that is good once and for two minutes.
///
/// `ratecue-remote://pair?host=192.168.1.20&port=47826&cert=<64 digits>&secret=<32 digits>`
public struct PairingLink: Equatable, Sendable {
    public let host: String
    public let port: Int
    public let certificate: Fingerprint
    public let secret: String

    /// Nil when `text` is not a pairing link, or lacks any of its four parts.
    public init?(parsing text: String) {
        guard let link = URLComponents(string: text.trimmed),
              link.scheme?.lowercased() == Wire.pairingScheme, link.host?.lowercased() == "pair" else { return nil }
        // Percent-escapes are undone and nothing else is. A `+` stays a `+`: the helper writes the
        // link as a URL and not as a web form.
        var fields: [String: String] = [:]
        for pair in (link.percentEncodedQuery ?? "").split(separator: "&") {
            guard let cut = pair.firstIndex(of: "="), cut != pair.startIndex else { continue }
            guard let value = String(pair[pair.index(after: cut)...]).removingPercentEncoding else { return nil }
            guard fields.updateValue(value, forKey: String(pair[..<cut])) == nil else { return nil }
        }
        var host = fields["host"]?.trimmed ?? ""
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        guard !host.isEmpty, host.utf16.count <= 255,
              !host.unicodeScalars.contains(where: { $0.properties.isWhitespace || "/@?#".unicodeScalars.contains($0) }),
              let port = fields["port"].flatMap(Int.init), (1...65_535).contains(port),
              let certificate = fields["cert"].flatMap(Fingerprint.init(parsing:)),
              let secret = fields["secret"], Proof.isSecret(secret) else { return nil }
        self.host = host
        self.port = port
        self.certificate = certificate
        self.secret = secret
    }

    /// Whether a pairing by this link takes the place of the one with the helper of the certificate `paired`. The same helper, paired anew,
    /// takes nobody's place.
    public func replaces(_ paired: Fingerprint?) -> Bool { paired != nil && paired != certificate }
}
