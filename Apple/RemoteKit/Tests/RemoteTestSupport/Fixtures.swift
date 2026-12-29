// SPDX-License-Identifier: GPL-3.0-only
import Foundation
@testable import RemoteRules

/// What `Protocol` has for the tests of every side, so that the sides cannot drift apart unnoticed:
/// in `fixtures` the example messages, which the helper's tests and those of the app for Android read
/// too, in `rules` the examples of the rules this package shares with that app, and in `replay` what a
/// remote is told while RateCue runs against made-up devices.
public enum Fixtures {
    public static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Protocol")

    /// The example messages of one file, each by its name.
    public static func read(_ name: String) throws -> [String: JSONObject] {
        try whole("fixtures/\(name)").compactMapValues(\.asObject)
    }

    /// The examples of one rule.
    public static func rule(_ name: String) throws -> JSONObject { try whole("rules/\(name).json") }

    /// The objects of a file that has one on each line.
    public static func lines(_ path: String) throws -> [JSONObject] {
        try text(path).split(separator: "\n").map { line in
            guard let one = JSON(parsing: String(line))?.asObject else { throw NotThere(name: "\(path): \(line.prefix(80))") }
            return one
        }
    }

    private static func whole(_ path: String) throws -> JSONObject {
        guard let all = JSON(parsing: try text(path))?.asObject else { throw NotThere(name: path) }
        return all
    }

    private static func text(_ path: String) throws -> String { try String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8) }

    public static func reply(_ name: String, in replies: [String: JSONObject]) throws -> Reply {
        guard let fields = replies[name], case let .reply(reply) = Incoming(reading: JSON.object(fields).written) else { throw NotThere(name: name) }
        return reply
    }

    public struct NotThere: Error {
        public let name: String
        public init(name: String) { self.name = name }
    }
}

extension JSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
    public init(stringLiteral value: String) { self = .text(value) }
    public init(integerLiteral value: Int) { self = .whole(value) }
}

/// A clock a test moves by hand. What is due is done in its order as the clock passes it.
public final class HandClock: RunningClock {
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

    public private(set) var now = 1_000_000
    private var due: [Due] = []

    public init() {}

    public func tick() -> Int { now }

    public func after(_ millis: Int, _ action: @escaping () -> Void) -> any Pending {
        let one = Due(at: now + millis, action: action)
        due.append(one)
        return one
    }

    /// Moves the clock on by so many milliseconds.
    public func pass(_ millis: Int) {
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
    public var waiting: Int { due.filter { !$0.cancelled }.count }
}

/// A connection a test speaks for.
public final class HandLine: Line {
    public private(set) var opened = 0
    public private(set) var closed = 0
    public private(set) var sent: [String] = []
    public var takes = true
    /// Whether the helper's certificate was seen over it, as it is in making the connection. A test says so of one that is ended
    /// after that and before it is made.
    public var hasSeenTheHelper = false
    private var heard: ((LineEvent) -> Void)?

    public init() {}

    public func open(_ heard: @escaping (LineEvent) -> Void) {
        opened += 1
        hasSeenTheHelper = false
        self.heard = heard
    }

    public func send(_ text: String) -> Bool {
        guard takes else { return false }
        sent.append(text)
        return true
    }

    public func close() { closed += 1 }

    public func hear(_ event: LineEvent) {
        if case .opened = event { hasSeenTheHelper = true }
        heard?(event)
    }
    public func hear(_ fields: JSONObject) { heard?(.text(JSON.object(fields).written)) }

    /// What the last message sent has in it.
    public var last: JSONObject { sent.last.flatMap(JSON.init(parsing:))?.asObject ?? [:] }
    public var lastID: Int { last.whole("id") ?? -1 }
}
