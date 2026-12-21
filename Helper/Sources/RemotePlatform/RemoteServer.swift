// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore

/// What the server hands on: everything but the connections themselves. Each method is called on
/// the server's queue.
public protocol RemoteBackend: AnyObject {
    func handle(_ request: Request, id: Int, client: Int, reply: @escaping (String) -> Void)
    /// Hands `reply` the state for the answer to `hello`, read afresh when none is at hand.
    func greet(reply: @escaping ([String: Any]) -> Void)
    func clientsChanged(count: Int)
}

/// The helper's listener: WebSocket connections that speak the protocol's subprotocol and begin
/// with a `hello` carrying the token.
///
/// It listens on the loopback address only, so that nothing but this Mac can reach it. That is the
/// specification's rule for a helper that has no pairing and no encryption yet.
public final class RemoteServer {
    public static let helperVersion = "0.1.0"
    static let mostClients = 8
    static let helloWithin = 5.0
    static let pingEvery = 15.0
    static let silentFor = 45.0

    private final class Session {
        let connection: NWConnection
        var authorized = false
        var lastHeard = ProcessInfo.processInfo.systemUptime
        let opened = ProcessInfo.processInfo.systemUptime
        init(_ connection: NWConnection) { self.connection = connection }
    }

    private let token: String
    private let queue: DispatchQueue
    public weak var backend: (any RemoteBackend)?
    private var listener: NWListener?
    private var sessions: [Int: Session] = [:]
    private var nextClient = 1
    private var timer: DispatchSourceTimer?
    /// Called on the queue with a line for the helper's own log. It carries no search text.
    public var log: (String) -> Void = { _ in }

    public init(token: String, queue: DispatchQueue) {
        self.token = token
        self.queue = queue
    }

    /// Starts listening on 127.0.0.1 and returns the port. Port 0 lets the system choose one.
    public func start(port: UInt16 = 0) throws -> UInt16 {
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        webSocket.maximumMessageSize = Wire.longestRequest
        webSocket.setClientRequestHandler(queue) { subprotocols, headers in
            // A web page is not a handset: a browser always sends Origin, and a handset never does.
            let fromBrowser = headers.contains { $0.name.lowercased() == "origin" }
            guard !fromBrowser, subprotocols.contains(Wire.subprotocol) else {
                return NWProtocolWebSocket.Response(status: .reject, subprotocol: nil)
            }
            return NWProtocolWebSocket.Response(status: .accept, subprotocol: Wire.subprotocol)
        }
        let parameters = NWParameters.tcp
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port) ?? .any)
        parameters.allowLocalEndpointReuse = true
        parameters.acceptLocalOnly = true

        let listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        var failure: NWError?
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: ready.signal()
            case let .failed(error):
                failure = error
                ready.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, failure == nil, let assigned = listener.port?.rawValue else {
            listener.cancel()
            throw failure ?? NWError.posix(.ETIMEDOUT)
        }
        self.listener = listener

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.tend() }
        timer.resume()
        self.timer = timer
        return assigned
    }

    /// Sends an event to every handset that has said hello.
    public func broadcast(_ text: String) {
        for (client, session) in sessions where session.authorized { send(text, to: client) }
    }

    public func send(_ text: String, to client: Int) {
        guard let session = sessions[client] else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        session.connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// Tells every handset the helper is going, and stops listening.
    public func stop(reason: String = "stopping") {
        broadcast(Messages.event("bye", ["reason": reason]))
        timer?.cancel()
        listener?.cancel()
        for client in Array(sessions.keys) { drop(client, after: 0.2) }
    }

    public var clientCount: Int { sessions.values.filter(\.authorized).count }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        guard sessions.count < Self.mostClients else {
            connection.cancel()
            return
        }
        let client = nextClient
        nextClient += 1
        sessions[client] = Session(connection)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.forget(client)
            default: break
            }
        }
        connection.start(queue: queue)
        receive(client)
    }

    private func receive(_ client: Int) {
        guard let session = sessions[client] else { return }
        session.connection.receiveMessage { [weak self] data, context, _, error in
            guard let self, let session = self.sessions[client] else { return }
            if error != nil {
                self.forget(client)
                return
            }
            session.lastHeard = ProcessInfo.processInfo.systemUptime
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            switch metadata?.opcode {
            case .text?:
                if let data { self.read(String(decoding: data, as: UTF8.self), from: client) }
            case .close?:
                self.forget(client)
                return
            default: break  // pings are answered by the framework; pongs only say the handset is there
            }
            self.receive(client)
        }
    }

    private func read(_ text: String, from client: Int) {
        guard let session = sessions[client] else { return }
        switch Messages.decode(text) {
        case let .failure(unreadable):
            send(Messages.failure(id: unreadable.id, unreadable.error), to: client)
            if !session.authorized { drop(client, after: 0.2) }
        case let .success((id, request)):
            if case let .hello(offered, version, app) = request {
                guard Self.same(offered, token) else {
                    send(Messages.failure(id: id, RemoteError(.unauthorized, "The helper does not know this handset.")), to: client)
                    drop(client, after: 0.2)
                    return
                }
                guard version == Wire.version else {
                    send(Messages.failure(id: id, RemoteError(.unsupportedProtocol, "The helper speaks protocol \(Wire.version).")), to: client)
                    drop(client, after: 0.2)
                    return
                }
                session.authorized = true
                log("A handset said hello (\(app.prefix(40))). \(clientCount) connected.")
                backend?.clientsChanged(count: clientCount)
                let answer: ([String: Any]) -> Void = { [weak self] state in
                    self?.queue.async {
                        self?.send(Messages.reply(id: id, [
                            "helper": Self.helperVersion, "protocols": [Wire.version], "state": state
                        ]), to: client)
                    }
                }
                if let backend { backend.greet(reply: answer) } else { answer([:]) }
                return
            }
            guard session.authorized else {
                send(Messages.failure(id: id, RemoteError(.unauthorized, "Say hello first.")), to: client)
                drop(client, after: 0.2)
                return
            }
            backend?.handle(request, id: id, client: client) { [weak self] answer in
                self?.queue.async { self?.send(answer, to: client) }
            }
        }
    }

    /// Once a second: close what has not said hello in time or has gone silent, and ping the rest.
    private func tend() {
        let now = ProcessInfo.processInfo.systemUptime
        for (client, session) in sessions {
            if !session.authorized, now - session.opened > Self.helloWithin {
                drop(client, after: 0)
            } else if now - session.lastHeard > Self.silentFor {
                drop(client, after: 0)
            } else if session.authorized, Int(now - session.opened) % Int(Self.pingEvery) == 0, now - session.opened >= 1 {
                let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
                let context = NWConnection.ContentContext(identifier: "ping", metadata: [metadata])
                session.connection.send(content: Data(), contentContext: context, isComplete: true, completion: .idempotent)
            }
        }
    }

    private func drop(_ client: Int, after delay: Double) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.sessions[client]?.connection.cancel()
            self?.forget(client)
        }
    }

    private func forget(_ client: Int) {
        guard let session = sessions.removeValue(forKey: client) else { return }
        session.connection.cancel()
        if session.authorized {
            log("A handset left. \(clientCount) connected.")
            backend?.clientsChanged(count: clientCount)
        }
    }

    /// Compares two tokens in a time that does not depend on where they differ.
    static func same(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count, !x.isEmpty else { return false }
        return zip(x, y).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
