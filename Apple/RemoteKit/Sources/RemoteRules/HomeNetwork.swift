// SPDX-License-Identifier: GPL-3.0-only

/// Where an address is, by the address alone. A remote connects only to its own device and to the
/// home network, as the helper serves only those: an address that is not private is not tried,
/// whatever named it, a QR code included.
///
/// It follows the helper's own rule, `PeerScope` in `RemoteCore`, so that the two agree on what the
/// home network is. A name is not an address, and no name is looked up here.
public enum HomeNetwork {
    public enum Scope: Sendable { case thisDevice, home, outside }

    /// Nil when `address` is not an address written in numbers.
    public static func scope(_ address: String) -> Scope? {
        // An IPv6 address may carry a zone ("fe80::1%en0"), and an IPv4 one may be mapped into IPv6. Anything else after
        // the mark makes the whole a name to the system, which it would look up.
        var text = address.trimmed.lowercased()
        if text.hasPrefix("["), text.hasSuffix("]") { text = String(text.dropFirst().dropLast()) }
        if let mark = text.firstIndex(of: "%") {
            let zone = text[text.index(after: mark)...].unicodeScalars
            guard text[..<mark].contains(":"), !zone.isEmpty, zone.allSatisfy({ ("0"..."9").contains($0) || ("a"..."z").contains($0) }) else { return nil }
            text = String(text[..<mark])
        }
        if text.hasPrefix("::ffff:"), text.contains(".") { text = String(text.dropFirst(7)) }

        guard text.contains(":") else {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false)
            guard parts.count == 4 else { return nil }
            var bytes: [Int] = []
            for part in parts {
                guard (1...3).contains(part.count), part.allSatisfy({ ("0"..."9").contains($0) }), let byte = Int(part), byte <= 255 else { return nil }
                // Some read a number with a zero before it by eights: 010 is 8 to them, and the address another.
                guard part.count == 1 || part.first != "0" else { return nil }
                bytes.append(byte)
            }
            return switch (bytes[0], bytes[1]) {
            case (127, _): .thisDevice
            case (10, _), (172, 16...31), (192, 168), (169, 254): .home
            default: .outside
            }
        }
        // By code points: as a character, a digit with a mark on it stands between two digits.
        guard text.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) || $0 == ":" }) else { return nil }
        let groups = text.split(separator: ":", omittingEmptySubsequences: false)
        guard (3...8).contains(groups.count), groups.allSatisfy({ $0.count <= 4 }) else { return nil }
        if text == "::1" { return .thisDevice }
        guard let first = Int(groups[0], radix: 16) else { return .outside }
        // Link-local fe80::/10 and unique local fc00::/7.
        return first & 0xFFC0 == 0xFE80 || first & 0xFE00 == 0xFC00 ? .home : .outside
    }

    /// True for an address this remote may connect to.
    public static func allows(_ address: String) -> Bool {
        let scope = scope(address)
        return scope == .home || scope == .thisDevice
    }
}
