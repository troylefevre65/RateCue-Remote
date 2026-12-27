// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore
import Security

/// A client of the helper, as a handset is one: a TLS connection that checks the helper's
/// certificate, the WebSocket subprotocol, `pair` or `hello`, then requests and events. `remotectl`,
/// the helper's own commands and the tests use it.
public final class RemoteClient {
    public enum Failure: Error, CustomStringConvertible {
        case closed
        case timedOut
        case refused(code: String, message: String, fields: [String: Any])

        public var description: String {
            switch self {
            case .closed: "The helper closed the connection, or could not be reached."
            case .timedOut: "The helper did not answer in time."
            case let .refused(code, message, _): "\(message) (\(code))"
            }
        }
    }

    /// Which certificate the client accepts.
    public enum Trust {
        /// The one with this SHA-256, recorded at pairing. Any other ends the connection.
        case pinned(String)
        /// The one that the twelve typed digits name. Any other ends the connection before anything
        /// is sent, and `seenCertificate` says which it was.
        case named(TypedCode)
        /// Any, for a pairing by six typed digits. The person then compares the check number, and
        /// `seenCertificate` is what gets recorded.
        case anyToBeCompared
    }

    /// When another connection is opened in place of one that macOS did not open, and how often.
    ///
    /// macOS chooses the port a connection goes out from, and refuses the connection with "Address
    /// already in use" when it chose one that is held. By the logs of a run of the helper's tests
    /// that is a port at which another helper of that run listens. It is no helper that is gone, and
    /// a connection from another port gets through. On Dec 25, 2026 it failed a run of the helper's
    /// check at the development Mac, and two at the Hi-Fi Mac, by ten tests and by four, as often as
    /// macOS had refused.
    ///
    /// macOS chooses the same port again for as long as it is refused, for a connection that is
    /// started once more and for a new one alike. It was left to choose until Dec 26, 2026, when 22
    /// connections of a run were refused eleven times each at ports that stayed held. So another
    /// connection goes out from a port this client chooses. That can be a held one as well, so it is
    /// done more than once.
    ///
    /// A connection that waits for any other reason, as for a helper that does not listen, is ended
    /// at once, as it always was: a command at the Mac is to say so without delay.
    struct Again {
        /// How often another is opened. All of it takes half a second.
        var most = 10
        /// How long after the refusal, in seconds.
        var after = 0.05
        var when: (NWError) -> Bool = { if case .posix(.EADDRINUSE) = $0 { true } else { false } }
        /// The port to go out from, the first time and each time after it, from 0. Nil where macOS
        /// is to choose. After the first time it is any of the ports macOS chooses from itself.
        var from: (_ time: Int) -> UInt16? = { $0 == 0 ? nil : .random(in: 49_152 ... .max) }
    }

    private let queue = DispatchQueue(label: "org.ratecue.remote.client")
    private let again: Again
    /// Makes the connection for the first time and for each time after it, and does not start it.
    private let make: (_ time: Int) -> NWConnection
    /// How often another was opened. Owned by the queue.
    private var opened = 0
    var timesOpenedAgain: Int { queue.sync { opened } }
    /// Guards everything from here to `closing`.
    private let condition = NSCondition()
    private var connection: NWConnection
    /// True once the handshakes are done.
    private var isOpen = false
    /// What was sent before that, in its order. A connection that is not opened takes what it was
    /// handed with it.
    private var unsent: [String] = []
    private var inbox: [[String: Any]] = []
    private var closed = false
    /// True once `close` has been called, so that the close is said once.
    private var closing = false
    private var nextID = 1
    private let seen = Seen()

    /// What the TLS handshake saw, kept apart from the client so that the check can be set up
    /// before the connection exists.
    private final class Seen {
        private let lock = NSLock()
        private var value: String?
        var certificate: String? {
            get {
                lock.lock()
                defer { lock.unlock() }
                return value
            }
            set {
                lock.lock()
                value = newValue
                lock.unlock()
            }
        }
    }

    /// SHA-256 of the certificate the helper presented, once the handshake has got that far.
    public var seenCertificate: String? { seen.certificate }

    /// `protocols` and `origin` are there for the tests, which try what the helper must refuse.
    ///
    /// The address is handed to the system as a `wss://` link: its WebSocket client makes no
    /// handshake for a bare host and port.
    public convenience init(host: String = "127.0.0.1", port: UInt16, trust: Trust, protocols: [String] = [Wire.subprotocol], origin: String? = nil) {
        self.init(host: host, port: port, trust: trust, protocols: protocols, origin: origin, again: Again())
    }

    /// The tests hand it an `again` that names a port that is held, by which macOS refuses the
    /// connection as it does by its own choice.
    init(
        host: String = "127.0.0.1", port: UInt16, trust: Trust, protocols: [String] = [Wire.subprotocol], origin: String? = nil,
        again: Again
    ) {
        self.again = again
        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.port = Int(port)
        components.path = "/"
        let endpoint = NWEndpoint.url(components.url ?? URL(string: "wss://127.0.0.1:\(port)/")!)
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        webSocket.setSubprotocols(protocols)
        if let origin { webSocket.setAdditionalHeaders([("Origin", origin)]) }

        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        // The helper's certificate is its own, signed by nobody: it is known by its SHA-256 alone.
        // This has to be set before the options are handed to the connection, which copies them.
        let seen = self.seen
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, trustRef, complete in
            let secTrust = sec_trust_copy_ref(trustRef).takeRetainedValue()
            guard let leaf = (SecTrustCopyCertificateChain(secTrust) as? [SecCertificate])?.first else {
                complete(false)
                return
            }
            let presented = Fingerprint.sha256(SecCertificateCopyData(leaf) as Data)
            seen.certificate = presented
            if ProcessInfo.processInfo.environment["RATECUE_REMOTE_DEBUG"] == "1" {
                FileHandle.standardError.write(Data("remote client: the helper presented the certificate \(presented.prefix(16))…\n".utf8))
            }
            switch trust {
            case let .pinned(expected): complete(Fingerprint.same(presented, expected))
            case let .named(typed): complete(typed.fits(presented))
            case .anyToBeCompared: complete(true)
            }
        }, queue)
        make = { time in
            let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
            parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
            // The port is named with the address it is a port of, which is known for this Mac alone.
            if host == "127.0.0.1", let from = again.from(time).flatMap(NWEndpoint.Port.init(rawValue:)) {
                parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: from)
            }
            return NWConnection(to: endpoint, using: parameters)
        }
        connection = make(0)
        begin(connection)
    }

    private func begin(_ connection: NWConnection) {
        let debug = ProcessInfo.processInfo.environment["RATECUE_REMOTE_DEBUG"] == "1"
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            if debug { FileHandle.standardError.write(Data("remote client: \(state)\n".utf8)) }
            switch state {
            // Reading starts once the handshakes are done. Asked for earlier, the connection answers
            // at once with nothing, which is not the helper going away.
            case .ready:
                self?.sendWhatWaited()
                if let connection { self?.receive(from: connection) }
            case let .waiting(error): self?.waited(error)
            case .failed, .cancelled: self?.markClosed()
            default: break
            }
        }
        connection.start(queue: queue)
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
            guard let received = next(until: deadline) else { throw isClosed ? Failure.closed : Failure.timedOut }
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

    /// Sends `text`, or keeps it until the handshakes are done.
    public func send(_ text: String) {
        condition.lock()
        defer { condition.unlock() }
        guard isOpen else { return unsent.append(text) }
        Self.send(text, on: connection)
    }

    private func sendWhatWaited() {
        condition.lock()
        defer { condition.unlock() }
        isOpen = true
        for text in unsent { Self.send(text, on: connection) }
        unsent = []
    }

    private static func send(_ text: String, on connection: NWConnection) {
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// How long `close` waits for its close to be handed to the network, in seconds.
    public static let closeWithin = 0.5

    /// Ends the connection by saying so first: a WebSocket close, which the helper logs as a
    /// client that closed its connection. Until Dec 24, 2026 the connection was cut with nothing
    /// said, and the helper's log had every command run at the Mac as a connection that was lost.
    ///
    /// It waits for the close to be handed to the network, `closeWithin` at most, because most
    /// callers end the program straight after. A program that ends with `exit` runs no `defer`,
    /// so it calls this before it does.
    public func close() {
        condition.lock()
        let already = closing
        closing = true
        let connection = connection
        // What still waits for the handshakes goes out before the close, if they are done in time.
        for text in unsent { Self.send(text, on: connection) }
        unsent = []
        condition.unlock()
        guard !already else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        metadata.closeCode = .protocolCode(.normalClosure)
        let context = NWConnection.ContentContext(identifier: "close", metadata: [metadata])
        let handedOver = DispatchSemaphore(value: 0)
        connection.send(content: nil, contentContext: context, isComplete: true, completion: .contentProcessed { _ in
            connection.cancel()
            handedOver.signal()
        })
        if handedOver.wait(timeout: .now() + Self.closeWithin) == .timedOut { connection.cancel() }
    }

    private var isClosed: Bool {
        condition.lock()
        defer { condition.unlock() }
        return closed
    }

    /// The connection waits, which it does when macOS could not open it. Another is opened in its
    /// place where `again` says so, and the client is closed otherwise. On the queue.
    private func waited(_ error: NWError) {
        guard again.when(error), opened < again.most else { return markClosed() }
        opened += 1
        queue.asyncAfter(deadline: .now() + again.after) { [weak self] in self?.openAnother() }
    }

    /// Opens another connection in place of the one that macOS did not open, unless the client has
    /// been closed meanwhile. On the queue.
    private func openAnother() {
        condition.lock()
        guard !closing else { return condition.unlock() }
        let refused = connection
        let another = make(opened)
        connection = another
        condition.unlock()
        // What becomes of the one that was refused says nothing about the client any more.
        refused.stateUpdateHandler = nil
        refused.cancel()
        begin(another)
    }

    private func markClosed() {
        condition.lock()
        closed = true
        condition.broadcast()
        condition.unlock()
    }

    private func next(until deadline: Date) -> [String: Any]? {
        condition.lock()
        defer { condition.unlock() }
        while inbox.isEmpty, !closed {
            if !condition.wait(until: deadline) { return nil }
        }
        return inbox.isEmpty ? nil : inbox.removeFirst()
    }

    private func receive(from connection: NWConnection) {
        connection.receiveMessage { [weak self, weak connection] data, context, isComplete, error in
            guard let self else { return }
            if error != nil || (data == nil && context == nil && isComplete) {
                self.markClosed()
                return
            }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            switch metadata?.opcode {
            case .text?:
                if let data, let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                    self.condition.lock()
                    self.inbox.append(fields)
                    self.condition.broadcast()
                    self.condition.unlock()
                }
            case .close?:
                self.markClosed()
                return
            default: break
            }
            if let connection { self.receive(from: connection) }
        }
    }
}

/// Finds helpers on the local network by Bonjour.
public enum HelperBrowser {
    public struct Found: Equatable {
        public let name: String
        /// The first 16 digits of the SHA-256 of the helper's certificate, from its TXT record.
        public let id: String
        public let endpoint: NWEndpoint
    }

    /// Looks for `seconds` and returns what answered.
    public static func find(for seconds: Double = 1.5) -> [Found] {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: RemoteServer.serviceType, domain: nil), using: .tcp)
        let lock = NSLock()
        var found: [Found] = []
        browser.browseResultsChangedHandler = { results, _ in
            lock.lock()
            found = results.compactMap { result in
                guard case let .service(name, _, _, _) = result.endpoint else { return nil }
                var id = ""
                if case let .bonjour(record) = result.metadata { id = record["id"] ?? "" }
                return Found(name: name, id: id, endpoint: result.endpoint)
            }
            lock.unlock()
        }
        browser.start(queue: DispatchQueue(label: "org.ratecue.remote.browse"))
        Thread.sleep(forTimeInterval: seconds)
        browser.cancel()
        lock.lock()
        defer { lock.unlock() }
        return found
    }

    /// The address and port behind a helper that was found, for the connection to be made to.
    /// It is learned by opening a plain connection to the service and closing it unused.
    public static func resolve(_ helper: Found, within seconds: Double = 3) -> (host: String, port: UInt16)? {
        let connection = NWConnection(to: helper.endpoint, using: .tcp)
        let done = DispatchSemaphore(value: 0)
        let lock = NSLock()
        var answer: (host: String, port: UInt16)?
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if case let .hostPort(host, port)? = connection.currentPath?.remoteEndpoint {
                    var text = "\(host)"
                    if let zone = text.firstIndex(of: "%") { text = String(text[..<zone]) }
                    lock.lock()
                    answer = (text, port.rawValue)
                    lock.unlock()
                }
                done.signal()
            case .failed, .waiting: done.signal()
            default: break
            }
        }
        connection.start(queue: DispatchQueue(label: "org.ratecue.remote.resolve"))
        _ = done.wait(timeout: .now() + seconds)
        connection.cancel()
        lock.lock()
        defer { lock.unlock() }
        return answer
    }
}

/// A helper this Mac's `remotectl` has paired with, kept as a handset keeps it: the helper's
/// certificate and this client's token, in a file only this account can read.
public struct ClientPairing: Codable, Equatable {
    public let helper: String
    public let certificate: String
    public let token: String
    public let host: String
    public let port: Int

    public init(helper: String, certificate: String, token: String, host: String, port: Int) {
        self.helper = helper
        self.certificate = certificate
        self.token = token
        self.host = host
        self.port = port
    }

    public static var url: URL { HelperFile.folder.appendingPathComponent("remotectl-pairing.json") }

    public static func read(from url: URL = ClientPairing.url) -> ClientPairing? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(ClientPairing.self, from: $0) }
    }

    public func write(to url: URL = ClientPairing.url) throws {
        try HelperFile.writePrivately(try JSONEncoder().encode(self), to: url)
    }
}
