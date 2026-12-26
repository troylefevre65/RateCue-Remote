// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules
import Security
import Testing

/// Waits until something is so, and says whether it came to be.
@MainActor func comes(within seconds: Double = 15, _ isSo: () -> Bool) async -> Bool {
    let until = Date().addingTimeInterval(seconds)
    while Date() < until {
        if isSo() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return isSo()
}

/// A certificate of a test's own, made by the system's `openssl` as the helper makes its own.
final class TestIdentity: @unchecked Sendable {
    let identity: SecIdentity
    let fingerprint: Fingerprint

    static let one = TestIdentity()
    static let another = TestIdentity()

    private init() {
        // One key in 256 begins with a zero byte, and macOS can use nothing of what openssl packs of it.
        for _ in 0..<8 {
            if let made = Self.make() {
                (identity, fingerprint) = made
                return
            }
        }
        fatalError("no certificate could be made")
    }

    private static func make() -> (SecIdentity, Fingerprint)? {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("remotekit-tests-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func path(_ name: String) -> String { folder.appendingPathComponent(name).path }
        openssl("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", path("key"))
        openssl("req", "-x509", "-new", "-key", path("key"), "-sha256", "-days", "30", "-subj", "/CN=A test", "-out", path("certificate"))
        openssl("pkcs12", "-export", "-inkey", path("key"), "-in", path("certificate"), "-out", path("p12"), "-passout", "pass:a test")
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path("p12"))) else { return nil }
        var items: CFArray?
        guard SecPKCS12Import(data as CFData, [kSecImportExportPassphrase: "a test", kSecImportToMemoryOnly: true] as CFDictionary, &items) == errSecSuccess,
              let found = (items as? [[CFString: Any]])?.first?[kSecImportItemIdentity] else { return nil }
        let identity = found as! SecIdentity
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else { return nil }
        return (identity, Fingerprint(of: SecCertificateCopyData(certificate) as Data))
    }

    private static func openssl(_ arguments: String...) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}

/// What a helper is to a connection: a WebSocket over TLS on this Mac alone. A test says what it answers.
final class MiniHelper: @unchecked Sendable {
    private let queue = DispatchQueue(label: "mini-helper")
    private var listener: NWListener?
    private var connections: [NWConnection] = []
    private let lock = NSLock()
    private var texts: [String] = []
    private var goodbyes = 0
    let port: Int

    /// What was heard, in its order.
    var heard: [String] { lock.withLock { texts } }
    /// How many clients said that they leave.
    var left: Int { lock.withLock { goodbyes } }

    /// `answer` is given each text and says what is sent back. Without `names` it takes a connection and does not say in
    /// which protocol.
    init(_ identity: TestIdentity, takes: Bool = true, names: Bool = true, answersPings: Bool = true, answer: @escaping @Sendable (String) -> [String] = { _ in [] }) throws {
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = answersPings
        webSocket.setClientRequestHandler(queue) { subprotocols, _ in
            takes && subprotocols.contains(Wire.subprotocol) ? .init(status: .accept, subprotocol: names ? Wire.subprotocol : nil) : .init(status: .reject, subprotocol: nil)
        }
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, try #require(sec_identity_create(identity.identity)))
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
        nonisolated(unsafe) var this: MiniHelper?
        listener.newConnectionHandler = { connection in this?.take(connection, answer) }
        listener.start(queue: queue)
        _ = ready.wait(timeout: .now() + 10)
        port = Int(listener.port?.rawValue ?? 0)
        self.listener = listener
        this = self
    }

    private func take(_ connection: NWConnection, _ answer: @escaping @Sendable (String) -> [String]) {
        connections.append(connection)
        connection.start(queue: queue)
        read(connection, answer)
    }

    private func read(_ connection: NWConnection, _ answer: @escaping @Sendable (String) -> [String]) {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self, error == nil else { return }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close {
                lock.withLock { self.goodbyes += 1 }
                return
            }
            if metadata?.opcode == .text, let data {
                let text = String(decoding: data, as: UTF8.self)
                lock.withLock { self.texts.append(text) }
                for reply in answer(text) { send(reply, on: connection) }
            }
            read(connection, answer)
        }
    }

    private func send(_ text: String, on connection: NWConnection) {
        let context = NWConnection.ContentContext(identifier: "text", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// Ends without a word, as a Mac does whose power goes.
    func stop() {
        queue.sync {
            listener?.cancel()
            connections.forEach { $0.forceCancel() }
            connections = []
        }
    }

    deinit { listener?.cancel() }
}
