// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules

/// Finds helpers on the home network by the service they advertise with Bonjour, so that no address is
/// typed. What it finds is only where to try: whether a helper is the paired one is decided by its
/// certificate, when the connection is made.
///
/// Everything here is on the main queue, and `changed` is called there.
public final class Finder {
    private let clock: any RunningClock
    public var changed: (() -> Void)?
    private var browser: NWBrowser?
    /// What Bonjour shows now, by the name each advertises.
    private var shown: [String: (endpoint: NWEndpoint, id: String?)] = [:]
    /// What asks for the address of each helper seen, by the name it advertises.
    private var asking: [String: NWConnection] = [:]
    private var kept: [String: Sighting] = [:]

    /// The helpers seen now, in the order of their names.
    public var seen: [Sighting] { kept.values.sorted { $0.name < $1.name } }

    /// How long after a lookup that came to nothing the address is asked for again.
    static let asksAgain = 2_000

    public init(clock: any RunningClock) { self.clock = clock }

    public func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: Wire.serviceType, domain: nil), using: NWParameters())
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            guard let self, browser === self.browser else { return }
            found(results)
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            // One that failed is let go, and the next start begins another.
            if case .failed = state, let self, browser === self.browser { stop() }
        }
        browser.start(queue: .main)
    }

    public func stop() {
        browser?.cancel()
        browser = nil
        asking.values.forEach { $0.cancel() }
        asking = [:]
        shown = [:]
        guard !kept.isEmpty else { return }
        kept = [:]
        changed?()
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        shown = [:]
        for result in results {
            // A Mac on both the cable and the Wi-Fi may be seen once on each.
            guard case let .service(name, _, _, _) = result.endpoint, shown[name] == nil else { continue }
            var id: String?
            if case let .bonjour(record) = result.metadata { id = record["id"].flatMap { $0.isEmpty ? nil : $0 } }
            shown[name] = (result.endpoint, id)
        }
        for name in shown.keys { ask(name) }
        let gone = kept.keys.filter { shown[$0] == nil }
        for name in asking.keys where shown[name] == nil { asking.removeValue(forKey: name)?.cancel() }
        guard !gone.isEmpty else { return }
        for name in gone { kept[name] = nil }
        changed?()
    }

    /// Asks where a helper is. A connection of datagrams has the address looked up and sends nothing, so
    /// the helper is not disturbed by it. An IPv4 address is what is asked for: a home network is known by
    /// its private addresses, and an IPv6 address there may be one of the internet's. Left to itself the
    /// system gives the IPv6 one first.
    private func ask(_ name: String) {
        guard let (endpoint, id) = shown[name], asking[name] == nil, kept[name] == nil || kept[name]?.id != id else { return }
        let parameters = NWParameters.udp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: endpoint, using: parameters)
        asking[name] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, asking[name] === connection else { return }
            switch state {
            case .ready:
                asking[name] = nil
                if case let .hostPort(.ipv4(address), port)? = connection.currentPath?.remoteEndpoint {
                    keep(Sighting(name: name, host: "\(address)".components(separatedBy: "%")[0], port: Int(port.rawValue), id: id))
                } else {
                    askLater(name)
                }
                connection.cancel()
            case .failed, .waiting:
                asking[name] = nil
                connection.cancel()
                askLater(name)
            default: break
            }
        }
        connection.start(queue: .main)
    }

    /// The address did not come. It is asked for again while Bonjour still shows the helper.
    private func askLater(_ name: String) {
        _ = clock.after(Self.asksAgain) { [weak self] in self?.ask(name) }
    }

    private func keep(_ sighting: Sighting) {
        guard kept[sighting.name] != sighting else { return }
        kept[sighting.name] = sighting
        changed?()
    }
}
