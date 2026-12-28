// SPDX-License-Identifier: GPL-3.0-only
import CryptoKit
import Foundation

/// SHA-256 as lowercase hexadecimal: of a certificate, to identify the helper, and of a token, which
/// is all the helper keeps of it.
public enum Fingerprint {
    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func sha256(_ text: String) -> String { sha256(Data(text.utf8)) }

    public static func isSHA256(_ text: String) -> Bool {
        text.count == 64 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    /// The six digits two screens show for a person to compare, when an app paired by the first six
    /// of the typed digits alone, and so could not know the helper by itself. It is the same for
    /// every pairing. An app that takes all twelve asks for no such comparison: `TypedCode`.
    public static func checkNumber(forCertificate fingerprint: String) -> String { sixDigits(of: fingerprint) }

    /// Six decimal digits from the first eight of `hexadecimal`.
    static func sixDigits(of hexadecimal: String) -> String {
        let value = hexadecimal.prefix(8).unicodeScalars.reduce(UInt32(0)) { ($0 << 4) | UInt32(Int(String($1), radix: 16) ?? 0) }
        return String(format: "%06d", value % 1_000_000)
    }

    /// Compares two strings in a time that does not depend on where they differ.
    public static func same(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count, !x.isEmpty else { return false }
        return zip(x, y).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}

/// Where a connection comes from, by its address. The helper serves this Mac and the home network,
/// and nothing else: an address that is not private is refused, which is what a connection routed in
/// from outside would have.
public enum PeerScope: Equatable, Sendable {
    case thisMac
    case home
    case outside

    public static func classify(_ address: String) -> PeerScope {
        // An IPv6 address may carry a zone ("fe80::1%en0"), and an IPv4 one may be mapped into IPv6.
        var text = address.lowercased()
        if let zone = text.firstIndex(of: "%") { text = String(text[..<zone]) }
        if text.hasPrefix("::ffff:"), text.contains(".") { text = String(text.dropFirst(7)) }

        if text.contains(".") {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false).map { UInt8($0) }
            guard parts.count == 4, !parts.contains(nil) else { return .outside }
            let (a, b) = (parts[0]!, parts[1]!)
            if a == 127 { return .thisMac }
            if a == 10 || (a == 172 && (16...31).contains(b)) || (a == 192 && b == 168) || (a == 169 && b == 254) { return .home }
            return .outside
        }
        if text == "::1" { return .thisMac }
        // Link-local fe80::/10 and unique local fc00::/7.
        guard let first = text.split(separator: ":", omittingEmptySubsequences: false).first, let group = UInt16(first, radix: 16) else {
            return .outside
        }
        if group & 0xFFC0 == 0xFE80 || group & 0xFE00 == 0xFC00 { return .home }
        return .outside
    }
}

/// What the QR code of a pairing holds: where the helper is, which certificate is its own, and a
/// secret that works once.
public struct PairingLink: Equatable, Sendable {
    public let host: String
    public let port: Int
    /// SHA-256 of the helper's certificate, 64 hexadecimal digits.
    public let certificate: String
    public let secret: String

    public init(host: String, port: Int, certificate: String, secret: String) {
        self.host = host
        self.port = port
        self.certificate = certificate
        self.secret = secret
    }

    public var text: String {
        var components = URLComponents()
        components.scheme = "ratecue-remote"
        components.host = "pair"
        components.queryItems = [
            URLQueryItem(name: "host", value: host), URLQueryItem(name: "port", value: String(port)),
            URLQueryItem(name: "cert", value: certificate), URLQueryItem(name: "secret", value: secret)
        ]
        return components.string ?? ""
    }

    public init?(text: String) {
        guard let components = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme == "ratecue-remote", components.host == "pair" else { return nil }
        func value(_ name: String) -> String? { components.queryItems?.first { $0.name == name }?.value }
        guard let host = value("host"), !host.isEmpty, host.count <= 255,
              let port = value("port").flatMap(Int.init), (1...65_535).contains(port),
              let certificate = value("cert"), Fingerprint.isSHA256(certificate),
              let secret = value("secret"), PairingWindow.isSecret(secret) else { return nil }
        self.init(host: host, port: port, certificate: certificate, secret: secret)
    }
}

/// What a person types where no camera reads the QR code: the twelve digits the Mac shows.
///
/// The first six are the pairing's code, and are what the helper is sent. The last six say which
/// certificate the helper has, so that an app sends nothing to another that answers in its place.
/// They are worked out from the certificate and the code together. The code is new for each pairing
/// and is on the Mac's screen alone, so nobody can have a certificate ready that fits: whoever tries
/// has one chance in a million each time somebody types.
public struct TypedCode: Equatable, Sendable {
    /// The first six digits.
    public let code: String
    /// The last six. Nil where only six were typed, which is all that a helper up to 0.3.16 shows.
    let proof: String?

    /// What the helper with this certificate shows for the pairing with this code.
    public init(code: String, certificate fingerprint: String) {
        self.code = code
        proof = Self.proof(code, fingerprint)
    }

    /// What a person typed, with the spaces it is shown with or without them. Nil for anything but
    /// twelve digits or six.
    public init?(typed text: String) {
        let digits = text.filter { !$0.isWhitespace }
        code = String(digits.prefix(6))
        let rest = String(digits.dropFirst(6))
        proof = rest.isEmpty ? nil : rest
        guard PairingWindow.isCode(code), rest.isEmpty || PairingWindow.isCode(rest) else { return nil }
    }

    private static func proof(_ code: String, _ fingerprint: String) -> String { Fingerprint.sixDigits(of: Fingerprint.sha256(fingerprint + code)) }

    /// All of them, without a space.
    public var digits: String { code + (proof ?? "") }

    /// In groups of three, as a person reads them out.
    public var spaced: String {
        let digits = Array(digits)
        return stride(from: 0, to: digits.count, by: 3).map { String(digits[$0..<min($0 + 3, digits.count)]) }.joined(separator: " ")
    }

    /// True where the digits say which certificate the helper has. Without that a person has to
    /// compare the check number once the pairing is made.
    public var namesTheHelper: Bool { proof != nil }

    /// Whether the helper with this certificate is the one that shows these digits. Never true for
    /// six digits, which name none.
    public func fits(_ fingerprint: String) -> Bool { proof.map { Fingerprint.same($0, Self.proof(code, fingerprint)) } ?? false }
}

/// A pairing that the person at the Mac has opened. It is good for two minutes, for one handset,
/// and five wrong tries end it.
public struct PairingWindow: Equatable, Sendable {
    public static let lifetime = 120.0
    public static let mostWrongTries = 5

    /// Six digits, for typing.
    public let code: String
    /// 128 bits as 32 hexadecimal digits, for the QR code.
    public let secret: String
    public let opened: Double
    public private(set) var wrongTries = 0
    public private(set) var used = false

    public init(code: String, secret: String, opened: Double) {
        self.code = code
        self.secret = secret
        self.opened = opened
    }

    public static func isSecret(_ text: String) -> Bool {
        text.count == 32 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    public static func isCode(_ text: String) -> Bool {
        text.count == 6 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) }
    }

    public func isOpen(at now: Double) -> Bool {
        !used && wrongTries < Self.mostWrongTries && now - opened < Self.lifetime
    }

    public func secondsLeft(at now: Double) -> Int {
        isOpen(at: now) ? max(0, Int((Self.lifetime - (now - opened)).rounded(.up))) : 0
    }

    /// True when `offered` is this window's secret or its code, and the window is then used up.
    /// A wrong try is counted, and the fifth ends the window.
    public mutating func accept(_ offered: String, at now: Double) -> Bool {
        guard isOpen(at: now) else { return false }
        // Both are compared whatever was offered, so that the time taken says nothing.
        let matches = Fingerprint.same(offered, secret) || Fingerprint.same(offered, code)
        if matches {
            used = true
        } else {
            wrongTries += 1
        }
        return matches
    }
}

/// A handset the helper has paired with. The helper keeps the SHA-256 of the handset's token and
/// never the token.
public struct Handset: Codable, Equatable, Sendable {
    /// Eight hexadecimal digits, for the list at the Mac and for removing one.
    public let id: String
    public let name: String
    public let tokenHash: String
    public let pairedAt: Date

    public init(id: String, name: String, tokenHash: String, pairedAt: Date) {
        self.id = id
        self.name = name
        self.tokenHash = tokenHash
        self.pairedAt = pairedAt
    }
}

/// The paired handsets.
public struct HandsetList: Codable, Equatable, Sendable {
    public static let most = 16

    public private(set) var handsets: [Handset] = []

    public init(handsets: [Handset] = []) {
        self.handsets = handsets
    }

    /// The handset whose token this is, or nil.
    public func handset(forToken token: String) -> Handset? {
        let hash = Fingerprint.sha256(token)
        // Every entry is compared, so that the time taken does not say which matched.
        var found: Handset?
        for handset in handsets where Fingerprint.same(handset.tokenHash, hash) { found = handset }
        return found
    }

    /// Adds a handset with this token and returns it. Nil when the list is full.
    public mutating func add(name: String, token: String, at date: Date) -> Handset? {
        guard handsets.count < Self.most else { return nil }
        let hash = Fingerprint.sha256(token)
        let cleaned = String(name.trimmingCharacters(in: .whitespacesAndNewlines).filter { !$0.isNewline }.prefix(60))
        let handset = Handset(id: String(hash.prefix(8)), name: cleaned.isEmpty ? "A remote" : cleaned, tokenHash: hash, pairedAt: date)
        handsets.append(handset)
        return handset
    }

    /// Removes the handset with this identifier and says whether there was one.
    public mutating func remove(id: String) -> Bool {
        let before = handsets.count
        handsets.removeAll { $0.id == id }
        return handsets.count < before
    }
}

/// Who may speak to the helper, and how a handset becomes one that may. It holds no clock and makes
/// no random numbers of its own: the helper hands those in, and the tests hand in theirs.
public struct Gatekeeper: Sendable {
    public enum Who: Equatable, Sendable {
        /// `remotectl` or the helper's own commands, on the helper's Mac.
        case thisMac
        case handset(Handset)
    }

    /// The token the helper wrote to its own file, which only its account can read.
    public let localToken: String
    public private(set) var handsets: HandsetList
    public private(set) var window: PairingWindow?
    /// The handset the last pairing made, for the person at the Mac to see.
    public private(set) var lastPaired: Handset?
    /// Why the last pairing made none although a remote had its code, for the same person.
    public private(set) var lastProblem: String?

    public init(localToken: String, handsets: HandsetList = HandsetList()) {
        self.localToken = localToken
        self.handsets = handsets
    }

    /// Who a `hello` with this token is. The helper's own token counts only from the helper's own
    /// Mac, and nothing counts from outside the home network.
    public func admit(token: String, from scope: PeerScope) -> Who? {
        guard scope != .outside else { return nil }
        let isLocal = Fingerprint.same(token, localToken)
        let handset = handsets.handset(forToken: token)
        if isLocal { return scope == .thisMac ? .thisMac : nil }
        return handset.map(Who.handset)
    }

    /// Opens a pairing, replacing one that was open.
    public mutating func openPairing(code: String, secret: String, at now: Double) -> PairingWindow {
        let window = PairingWindow(code: code, secret: secret, opened: now)
        self.window = window
        lastPaired = nil
        lastProblem = nil
        return window
    }

    /// Goes by the list the helper has kept.
    public mutating func know(_ handsets: HandsetList) { self.handsets = handsets }

    /// Ends the pairing that is open, for a reason the person at the Mac is told.
    public mutating func endPairing(because problem: String) {
        window = nil
        lastProblem = problem
    }

    public func pairingIsOpen(at now: Double) -> Bool { window?.isOpen(at: now) ?? false }

    /// Pairs a handset that offered the open pairing's secret or code, and gives it `token`.
    /// Anything else is refused in the same words, so that a guess learns nothing from the answer.
    public mutating func pair(offered: String, name: String, token: String, from scope: PeerScope, at now: Double, date: Date) -> Result<Handset, RemoteError> {
        let refusal = RemoteError(.unauthorized, "No pairing is open for this.")
        guard scope != .outside, var open = window, open.isOpen(at: now) else { return .failure(refusal) }
        let accepted = open.accept(offered, at: now)
        window = open
        guard accepted else { return .failure(refusal) }
        guard let handset = handsets.add(name: name, token: token, at: date) else {
            return .failure(RemoteError(.tooManyHandsets, "The helper has \(HandsetList.most) remotes paired already. Remove one at the Mac."))
        }
        lastPaired = handset
        return .success(handset)
    }

    public mutating func forget(id: String) -> Bool {
        handsets.remove(id: id)
    }
}
