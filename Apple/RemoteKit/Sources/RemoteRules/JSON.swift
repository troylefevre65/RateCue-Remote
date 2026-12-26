// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// A value of a message, as it was sent. What the helper made to stand for something is kept as one
/// of these and handed back unchanged.
public enum JSON: Hashable, Sendable {
    case null
    case flag(Bool)
    case whole(Int)
    case number(Double)
    case text(String)
    case list([JSON])
    case object(JSONObject)

    /// Nil when `text` is no JSON.
    public init?(parsing text: String) {
        guard let value = try? JSONSerialization.jsonObject(with: Data(text.utf8), options: .fragmentsAllowed) else { return nil }
        self.init(value)
    }

    private init(_ value: Any) {
        switch value {
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .flag(number.boolValue)
            } else if let whole = Int(exactly: number.doubleValue), whole.magnitude < 1 << 53 {
                self = .whole(whole)
            } else if !CFNumberIsFloatType(number), let whole = Int(exactly: number) {
                self = .whole(whole)
            } else {
                self = .number(number.doubleValue)
            }
        case let text as String: self = .text(text)
        case let list as [Any]: self = .list(list.map(JSON.init))
        case let object as [String: Any]: self = .object(object.mapValues(JSON.init))
        default: self = .null
        }
    }

    private var plain: Any {
        switch self {
        case .null: NSNull()
        case let .flag(value): value
        case let .whole(value): value
        // JSON has no word for a number that is not finite, and Foundation ends the program at one.
        case let .number(value): value.isFinite ? value : NSNull()
        case let .text(value): value
        case let .list(values): values.map(\.plain)
        case let .object(fields): fields.mapValues(\.plain)
        }
    }

    /// The value as the text of a message.
    public var written: String {
        let data = try? JSONSerialization.data(withJSONObject: plain, options: [.fragmentsAllowed, .sortedKeys, .withoutEscapingSlashes])
        return data.map { String(decoding: $0, as: UTF8.self) } ?? "null"
    }
}

public typealias JSONObject = [String: JSON]

// How a field of a message is read. A field of the wrong kind reads as absent, so that a message
// from a later helper is read as far as this build understands it and no further.

extension JSON {
    var asText: String? { if case let .text(value) = self { value } else { nil } }
    var asFlag: Bool? { if case let .flag(value) = self { value } else { nil } }
    var asObject: JSONObject? { if case let .object(value) = self { value } else { nil } }

    /// A number from JSON. A string and a Boolean are not one.
    var asNumber: Double? {
        switch self {
        case let .whole(value): Double(value)
        case let .number(value): value.isFinite ? value : nil
        default: nil
        }
    }

    /// A whole number from JSON. A fraction is not one, and neither is one too large to be meant.
    var asWhole: Int? {
        guard case let .whole(value) = self, value.magnitude <= Int32.max else { return nil }
        return value
    }
}

extension JSONObject {
    func text(_ key: String) -> String? { self[key]?.asText }
    func flag(_ key: String) -> Bool? { self[key]?.asFlag }
    func number(_ key: String) -> Double? { self[key]?.asNumber }
    func whole(_ key: String) -> Int? { self[key]?.asWhole }
    func part(_ key: String) -> JSONObject? { self[key]?.asObject }
    func list(_ key: String) -> [JSON]? { if case let .list(values)? = self[key] { values } else { nil } }

    /// A text with something in it, without the space around it.
    func words(_ key: String) -> String? { text(key)?.trimmed.nonEmpty }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var nonEmpty: String? { isEmpty ? nil : self }
    var isBlank: Bool { allSatisfy(\.isWhitespace) }

    /// True for a text with a space or a control character in it, which no word of the protocol has.
    var hasSpaceOrControl: Bool {
        unicodeScalars.contains { $0.properties.isWhitespace || $0.properties.generalCategory == .control }
    }
}
