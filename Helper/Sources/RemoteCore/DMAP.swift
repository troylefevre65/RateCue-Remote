// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The form in which Music's own Remote service answers, known as DMAP: one item after another,
/// each a code of four letters, the length of what it holds in four bytes, and what it holds. An
/// item holds a text, a number or more items, and nothing in it says which: its code does.
///
/// Apple has not published it. What is here is the framing, which has been the same since the first
/// iTunes that shared its library.
public enum DMAP {
    public struct Item: Equatable, Sendable {
        public let code: String
        public let body: Data

        public init(code: String, body: Data) {
            self.code = code
            self.body = body
        }

        public var text: String { String(decoding: body, as: UTF8.self) }

        /// The number it holds, when it is as long as one: 1, 2, 4 or 8 bytes, the highest first.
        /// One of four bytes or fewer is read with its sign, which the places in a list have.
        public var number: Int64? {
            guard [1, 2, 4, 8].contains(body.count) else { return nil }
            let bits = body.reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            return switch body.count {
            case 1: Int64(Int8(truncatingIfNeeded: bits))
            case 2: Int64(Int16(truncatingIfNeeded: bits))
            case 4: Int64(Int32(truncatingIfNeeded: bits))
            default: Int64(bitPattern: bits)
            }
        }

        /// The items it holds. Nil when what it holds is not a row of whole items.
        public var items: [Item]? { DMAP.items(in: body) }
    }

    /// The items `data` is made of. Nil when it is not a row of whole items: a code that is no four
    /// letters or digits, or a length that goes past the end.
    public static func items(in data: Data) -> [Item]? {
        let bytes = [UInt8](data)
        var items: [Item] = []
        var at = 0
        while at < bytes.count {
            guard bytes.count - at >= 8, bytes[at..<at + 4].allSatisfy(isLetterOrDigit) else { return nil }
            let code = String(decoding: bytes[at..<at + 4], as: UTF8.self)
            let length = bytes[at + 4..<at + 8].reduce(0) { $0 << 8 | Int($1) }
            at += 8
            guard length <= bytes.count - at else { return nil }
            items.append(Item(code: code, body: Data(bytes[at..<at + length])))
            at += length
        }
        return items
    }

    /// One item, as it is sent.
    public static func item(_ code: String, _ body: Data) -> Data {
        var data = Data(code.utf8)
        withUnsafeBytes(of: UInt32(body.count).bigEndian) { data.append(contentsOf: $0) }
        data.append(body)
        return data
    }

    public static func item(_ code: String, _ text: String) -> Data { item(code, Data(text.utf8)) }

    public static func item(_ code: String, _ number: some FixedWidthInteger) -> Data {
        item(code, withUnsafeBytes(of: number.bigEndian) { Data($0) })
    }

    private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
        (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
    }
}

extension [DMAP.Item] {
    /// The first item with this code.
    public subscript(code: String) -> DMAP.Item? { first { $0.code == code } }
}
