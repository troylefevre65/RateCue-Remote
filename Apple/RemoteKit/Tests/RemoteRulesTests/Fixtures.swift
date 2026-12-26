// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

/// The example messages in `Protocol/fixtures`, which the helper's tests and those of the app for
/// Android read too, so that the sides cannot drift apart unnoticed.
enum Fixtures {
    static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Protocol/fixtures")

    static func read(_ name: String) throws -> [String: JSONObject] {
        let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        return try #require(JSON(parsing: text)?.asObject).compactMapValues(\.asObject)
    }

    static func reply(_ name: String, in replies: [String: JSONObject], _ here: SourceLocation = #_sourceLocation) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: JSON.object(try #require(replies[name], "\(name)", sourceLocation: here)).written) else {
            throw NotAReply(name: name)
        }
        return reply
    }

    struct NotAReply: Error { let name: String }
}

/// A reference as the helper makes one.
func reference(_ fields: JSONObject) -> ItemReference { ItemReference(fields) }

extension JSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
    public init(stringLiteral value: String) { self = .text(value) }
    public init(integerLiteral value: Int) { self = .whole(value) }
}

/// A clock a test moves by hand. What is due is done in its order as the clock passes it.
final class HandClock: RunningClock {
    private final class Due: Pending {
        let at: Int
        let action: () -> Void
        var cancelled = false

        init(at: Int, action: @escaping () -> Void) {
            self.at = at
            self.action = action
        }

        func cancel() { cancelled = true }
    }

    private(set) var now = 1_000_000
    private var due: [Due] = []

    func tick() -> Int { now }

    func after(_ millis: Int, _ action: @escaping () -> Void) -> any Pending {
        let one = Due(at: now + millis, action: action)
        due.append(one)
        return one
    }

    /// Moves the clock on by so many milliseconds.
    func pass(_ millis: Int) {
        let until = now + millis
        while let next = due.filter({ !$0.cancelled && $0.at <= until }).min(by: { $0.at < $1.at }) {
            due.removeAll { $0 === next }
            now = max(now, next.at)
            next.action()
        }
        due.removeAll(where: \.cancelled)
        now = until
    }

    /// How many things are still to be done.
    var waiting: Int { due.filter { !$0.cancelled }.count }
}

/// A connection a test speaks for.
final class HandLine: Line {
    private(set) var opened = 0
    private(set) var closed = 0
    private(set) var sent: [String] = []
    var takes = true
    private var heard: ((LineEvent) -> Void)?

    func open(_ heard: @escaping (LineEvent) -> Void) {
        opened += 1
        self.heard = heard
    }

    func send(_ text: String) -> Bool {
        guard takes else { return false }
        sent.append(text)
        return true
    }

    func close() { closed += 1 }

    func hear(_ event: LineEvent) { heard?(event) }
    func hear(_ fields: JSONObject) { heard?(.text(JSON.object(fields).written)) }

    /// What the last message sent has in it.
    var last: JSONObject { sent.last.flatMap(JSON.init(parsing:))?.asObject ?? [:] }
    var lastID: Int { last.whole("id") ?? -1 }
}
