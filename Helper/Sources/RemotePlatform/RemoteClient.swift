// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// A client of the helper, as a handset is one: a WebSocket connection, `hello`, then requests and
/// events. `remotectl` and the tests use it.
public final class RemoteClient {
    public enum Failure: Error, CustomStringConvertible {
        case noHelper(String)
        case closed
        case timedOut
        case refused(code: String, message: String, fields: [String: Any])

        public var description: String {
            switch self {
            case let .noHelper(reason): "The helper could not be reached: \(reason)"
            case .closed: "The helper closed the connection."
            case .timedOut: "The helper did not answer in time."
            case let .refused(code, message, _): "\(message) (\(code))"
            }
        }
    }

    private let session = URLSession(configuration: .ephemeral)
    private let task: URLSessionWebSocketTask
    private let condition = NSCondition()
    private var inbox: [[String: Any]] = []
    private var closed = false
    private var nextID = 1

    /// `protocols` and `origin` are there for the tests, which try what the helper must refuse.
    public init(port: UInt16, protocols: [String] = [Wire.subprotocol], origin: String? = nil) {
        var request = URLRequest(url: URL(string: "ws://127.0.0.1:\(port)/")!)
        if !protocols.isEmpty { request.setValue(protocols.joined(separator: ", "), forHTTPHeaderField: "Sec-WebSocket-Protocol") }
        if let origin { request.setValue(origin, forHTTPHeaderField: "Origin") }
        task = session.webSocketTask(with: request)
        task.resume()
        receive()
    }

    /// Says hello and returns the helper's answer, which holds the state.
    @discardableResult
    public func hello(token: String, app: String = "remotectl") throws -> [String: Any] {
        try request(["type": "hello", "token": token, "protocol": Wire.version, "app": app], timeout: 10)
    }

    /// Sends a request and waits for its reply. Events that arrive meanwhile are handed to `onEvent`.
    @discardableResult
    public func request(_ fields: [String: Any], timeout: Double = 30, onEvent: ([String: Any]) -> Void = { _ in }) throws -> [String: Any] {
        var message = fields
        let id = nextID
        nextID += 1
        message["id"] = id
        send(Messages.text(message))
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            guard let received = next(until: deadline) else { throw closed ? Failure.closed : Failure.timedOut }
            guard (received["id"] as? Int) == id else {
                onEvent(received)
                continue
            }
            if received["ok"] as? Bool == true { return received }
            throw Failure.refused(
                code: received["error"] as? String ?? "unknown", message: received["message"] as? String ?? "", fields: received
            )
        }
    }

    /// The next message that is not a reply: an event. Nil when none came in time or the connection closed.
    public func nextEvent(timeout: Double) -> [String: Any]? {
        next(until: Date().addingTimeInterval(timeout))
    }

    public func send(_ text: String) {
        task.send(.string(text)) { _ in }
    }

    public func close() {
        task.cancel(with: .normalClosure, reason: nil)
        session.invalidateAndCancel()
    }

    private func next(until deadline: Date) -> [String: Any]? {
        condition.lock()
        defer { condition.unlock() }
        while inbox.isEmpty, !closed {
            if !condition.wait(until: deadline) { return nil }
        }
        return inbox.isEmpty ? nil : inbox.removeFirst()
    }

    private func receive() {
        task.receive { [weak self] result in
            guard let self else { return }
            self.condition.lock()
            switch result {
            case let .success(.string(text)):
                if let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] {
                    self.inbox.append(fields)
                }
            case .success: break
            case .failure: self.closed = true
            }
            self.condition.broadcast()
            let goOn = !self.closed
            self.condition.unlock()
            if goOn { self.receive() }
        }
    }
}
