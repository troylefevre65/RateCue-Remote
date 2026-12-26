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
    private let changed: () -> Void
    private var browser: NWBrowser?
    /// What asks for the address of each helper seen, by the name it advertises.
    private var asking: [String: NWConnection] = [:]
    private var kept: [String: Sighting] = [:]

    /// The helpers seen now, in the order of their names.
    public var seen: [Sighting] { kept.values.sorted { $0.name < $1.name } }

    public init(changed: @escaping () -> Void) { self.changed = changed }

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
        guard !kept.isEmpty else { return }
        kept = [:]
        changed()
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        var here: Set<String> = []
        for result in results {
            guard case let .service(name, _, _, _) = result.endpoint else { continue }
            // A Mac on both the cable and the Wi-Fi is seen once on each.
            guard here.insert(name).inserted else { continue }
            var id: String?
            if case let .bonjour(record) = result.metadata { id = record["id"].flatMap { $0.isEmpty ? nil : $0 } }
            whereabouts(of: result.endpoint, name: name, id: id)
        }
        let gone = kept.keys.filter { !here.contains($0) }
        for name in asking.keys where !here.contains(name) { asking.removeValue(forKey: name)?.cancel() }
        guard !gone.isEmpty else { return }
        for name in gone { kept[name] = nil }
        changed()
    }

    /// Asks where a helper is. A connection of datagrams has the address looked up and sends nothing, so
    /// the helper is not disturbed by it. An IPv4 address is what is asked for: a home network is known by
    /// its private addresses, and an IPv6 address there may be one of the internet's.
    private func whereabouts(of endpoint: NWEndpoint, name: String, id: String?) {
        guard asking[name] == nil, kept[name]?.id != id || kept[name] == nil else { return }
        let parameters = NWParameters.udp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: endpoint, using: parameters)
        asking[name] = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, asking[name] === connection else { return }
            switch state {
            case .ready:
                if case let .hostPort(.ipv4(address), port)? = connection.currentPath?.remoteEndpoint {
                    keep(Sighting(name: name, host: "\(address)".components(separatedBy: "%")[0], port: Int(port.rawValue), id: id))
                }
                fallthrough
            case .failed, .cancelled:
                asking[name] = nil
                connection.cancel()
            default: break
            }
        }
        connection.start(queue: .main)
    }

    private func keep(_ sighting: Sighting) {
        guard kept[sighting.name] != sighting else { return }
        kept[sighting.name] = sighting
        changed()
    }
}
