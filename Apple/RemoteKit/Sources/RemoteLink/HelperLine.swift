// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules
import Security

/// Where the helper is, and which certificate is its own.
public struct Endpoint: Equatable, Sendable {
    /// Which certificate the connection takes. With any other it ends before anything is sent.
    public enum Certificate: Equatable, Sendable {
        /// The one a pairing recorded, or a QR code named.
        case only(Fingerprint)
        /// The one that the twelve typed digits name.
        case named(TypedCode)
        /// Whatever it is shown, for a pairing by six typed digits. `HelperLine.shown` says which that was, for a person to
        /// compare before the pairing is kept.
        case any

        func takes(_ shown: Fingerprint) -> Bool {
            switch self {
            case let .only(one): one == shown
            case let .named(typed): typed.fits(shown)
            case .any: true
            }
        }
    }

    public var host: String
    public var port: Int
    public var certificate: Certificate

    public init(host: String, port: Int, certificate: Certificate) {
        self.host = host
        self.port = port
        self.certificate = certificate
    }

    /// For a helper that shows what was typed.
    public init(host: String, port: Int, typed: TypedCode) {
        self.init(host: host, port: port, certificate: typed.namesTheHelper ? .named(typed) : .any)
    }

    /// The address as a `wss` link, which Apple's WebSocket client wants: it makes no handshake for a
    /// bare host and port. Nil for what is no address of the home network, and for what the system would take for a
    /// name: no name is looked up.
    var url: URL? {
        guard HomeNetwork.allows(host), IPv4Address(host) != nil || IPv6Address(host) != nil, (1...65_535).contains(port) else { return nil }
        var parts = URLComponents()
        parts.scheme = "wss"
        parts.host = host.contains(":") ? "[\(host)]" : host
        parts.port = port
        parts.path = "/"
        return parts.url
    }
}

/// A connection that can say which certificate it was shown.
public protocol CertificateShowing: AnyObject {
    /// The certificate the last connection was shown and took. Nil until there was one.
    var shown: Fingerprint? { get }
}

/// The connection to the helper: a WebSocket that names the protocol as its subprotocol, over TLS that
/// accepts the helper's certificate and no other. Nothing is sent in the clear, and there is no way to
/// ask for that.
///
/// `endpoint` is asked at every new connection, so that a helper whose address has changed is found
/// where it is now. Everything here is on the main queue.
public final class HelperLine: Line, CertificateShowing {
    private let endpoint: () -> Endpoint?
    /// True where the device is on no network that the helper could be on.
    private let away: () -> Bool
    private let clock: any RunningClock
    private var connection: NWConnection?
    private var heard: ((LineEvent) -> Void)?
    private var due: (any Pending)?
    private var pinging: (any Pending)?
    private var pongIsDue = false
    private let judge = Judge()

    /// What the present connection's certificate was found to be. It is written in the handshake.
    private final class Judge {
        var expected = Endpoint.Certificate.any
        var shown: Fingerprint?
        var isAnother = false
    }

    public init(clock: any RunningClock, away: @escaping () -> Bool = { false }, endpoint: @escaping () -> Endpoint?) {
        self.clock = clock
        self.away = away
        self.endpoint = endpoint
    }

    /// It is kept when the connection is closed, since a pairing is over by then, and goes when another is opened.
    public var shown: Fingerprint? { judge.isAnother ? nil : judge.shown }

    public func open(_ heard: @escaping (LineEvent) -> Void) {
        close()
        self.heard = heard
        guard let to = endpoint(), let url = to.url else {
            // Told in its turn, as every other end is, and not from within the call.
            due = clock.after(0) { [weak self] in self?.end(Self.addressNotKnown) }
            return
        }
        judge.expected = to.certificate
        judge.shown = nil
        judge.isAnother = false
        let connection = NWConnection(to: .url(url), using: parameters())
        self.connection = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, connection === self.connection else { return }
            changed(state, of: connection)
        }
        due = clock.after(Self.connectWithin) { [weak self] in self?.end(self?.why(nil)) }
        connection.start(queue: .main)
    }

    private func parameters() -> NWParameters {
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        webSocket.setSubprotocols([Wire.subprotocol])
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        // A session that is taken up again shows no certificate, and there would be nothing to judge. Every connection
        // begins from nothing, which costs nothing that is felt on a home network.
        sec_protocol_options_set_tls_resumption_enabled(tls.securityProtocolOptions, false)
        sec_protocol_options_set_tls_tickets_enabled(tls.securityProtocolOptions, false)
        // The helper's certificate is its own, signed by nobody: it is known by its SHA-256 alone. This
        // has to be set before the options are handed to the connection, which copies them.
        let judge = judge
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, trust, complete in
            let trust = sec_trust_copy_ref(trust).takeRetainedValue()
            guard let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first else { return complete(false) }
            let shown = Fingerprint(of: SecCertificateCopyData(leaf) as Data)
            judge.shown = shown
            judge.isAnother = !judge.expected.takes(shown)
            complete(!judge.isAnother)
        }, .main)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        let parameters = NWParameters(tls: tls, tcp: tcp)
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        // The home network is no place for a relay that hides addresses, and a phone's own network is
        // not the way to a Mac at home.
        parameters.preferNoProxies = true
        parameters.prohibitedInterfaceTypes = [.cellular]
        return parameters
    }

    private func changed(_ state: NWConnection.State, of connection: NWConnection) {
        switch state {
        case .ready:
            // With no certificate seen, nothing says who answered. And what takes a connection without naming the
            // protocol speaks another one.
            guard judge.shown != nil else { return end(Self.notSecure) }
            let metadata = connection.metadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            guard metadata?.selectedSubprotocol == Wire.subprotocol else { return end(Self.anotherProtocol) }
            due?.cancel()
            due = nil
            receive(on: connection)
            ping()
            heard?(.opened)
        case let .failed(error): end(why(error))
        // It waits where there is no way to the address now. The session tries again by its own rule.
        case let .waiting(error): end(why(error))
        case .cancelled: end(nil)
        default: break
        }
    }

    public func send(_ text: String) -> Bool {
        guard let connection, connection.state == .ready else { return false }
        send(.text, Data(text.utf8), on: connection)
        return true
    }

    private func send(_ opcode: NWProtocolWebSocket.Opcode, _ data: Data?, on connection: NWConnection) {
        let context = NWConnection.ContentContext(identifier: "\(opcode)", metadata: [NWProtocolWebSocket.Metadata(opcode: opcode)])
        connection.send(content: data, contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// Lets the connection go. Nothing more is heard of it. The helper is told first, so that its log has
    /// a remote that left and not one that was lost.
    public func close() {
        heard = nil
        due?.cancel()
        due = nil
        pinging?.cancel()
        pinging = nil
        pongIsDue = false
        guard let connection else { return }
        self.connection = nil
        connection.stateUpdateHandler = nil
        guard connection.state == .ready else { return connection.cancel() }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .close)
        metadata.closeCode = .protocolCode(.normalClosure)
        let context = NWConnection.ContentContext(identifier: "close", metadata: [metadata])
        connection.send(content: nil, contentContext: context, isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
    }

    /// The connection is over, and whoever opened it is told once.
    private func end(_ why: String?) {
        let heard = heard
        close()
        heard?(.closed(why))
    }

    private func receive(on connection: NWConnection) {
        connection.receiveMessage { [weak self, weak connection] data, context, isComplete, error in
            guard let self, let connection, connection === self.connection else { return }
            if let error { return end(why(error)) }
            switch (context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata)?.opcode {
            case .text?: if let data { heard?(.text(String(decoding: data, as: UTF8.self))) }
            case .close?: return end(nil)
            case nil: if data == nil, isComplete { return end(nil) }
            default: break
            }
            // What was heard may have closed this connection, or opened another.
            if connection === self.connection { receive(on: connection) }
        }
    }

    /// A helper that has gone without a word is noticed by the pings it no longer answers.
    private func ping() {
        pinging = clock.after(Self.pingEvery) { [weak self] in
            guard let self, let connection else { return }
            guard !pongIsDue else { return end(nobody) }
            pongIsDue = true
            let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
            metadata.setPongHandler(.main) { [weak self] error in if error == nil { self?.pongIsDue = false } }
            let context = NWConnection.ContentContext(identifier: "ping", metadata: [metadata])
            connection.send(content: Data(), contentContext: context, isComplete: true, completion: .idempotent)
            ping()
        }
    }

    // MARK: Why there is no connection, in words for the screen

    static let connectWithin = 4_000
    static let pingEvery = 5_000

    public static let addressNotKnown = "The helper's address is not known."
    public static let cannotBeReached = "The helper cannot be reached."
    /// Said in place of it where the device's own network is why, in the words of the app for Android.
    public static let notOnWifi = "The helper cannot be reached: this device is not on Wi-Fi."
    public static let notThePairedHelper = "The Mac that answered is not the helper this remote is paired with."
    public static let notSecure = "No encrypted connection to the helper could be made."
    public static let refusedTheConnection = "The helper refused the connection."
    public static let anotherProtocol = "What answered does not speak this app's protocol."
    /// What the device asks once, and the listener may have refused. Only Settings mends it.
    public static let localNetworkNotAllowed =
        "This device does not let the app use the local network. Allow it in Settings, under Privacy & Security, Local Network."

    private func why(_ error: NWError?) -> String {
        if judge.isAnother { return Self.notThePairedHelper }
        #if os(iOS)
        if connection?.currentPath?.unsatisfiedReason == .localNetworkDenied { return Self.localNetworkNotAllowed }
        #endif
        return switch error {
        case .tls?: Self.notSecure
        // The helper answers a handshake it does not take with a refusal, which comes as this.
        case .posix(.ECONNABORTED)?, .posix(.EPROTO)?: Self.refusedTheConnection
        default: nobody
        }
    }

    /// Nobody answers.
    private var nobody: String { away() ? Self.notOnWifi : Self.cannotBeReached }
}
