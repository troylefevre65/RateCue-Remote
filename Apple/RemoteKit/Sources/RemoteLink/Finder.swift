// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules
import dnssd

/// Finds helpers on the home network by the service they advertise with Bonjour, so that no address is
/// typed. What it finds is only where to try: whether a helper is the paired one is decided by its
/// certificate, when the connection is made.
///
/// Everything here is on the main queue, and `changed` is called there.
public final class Finder {
    private let clock: any RunningClock
    private let type: String
    public var changed: (() -> Void)?
    private var browser: NWBrowser?
    /// What Bonjour shows now, by the name each advertises: the domain it does so in, and the helper's `id`.
    private var shown: [String: (domain: String, id: String?)] = [:]
    /// What asks for the address of each helper shown, by the same name.
    private var asking: [String: Lookup] = [:]
    private var kept: [String: Sighting] = [:]
    /// Set while a new look finds again what the one before it had seen. Until then nothing seen is
    /// forgotten.
    private var settling: (any Pending)?

    /// True while the system does not let the app look at the home network, which it asks the person about once.
    public private(set) var refused = false

    /// The helpers seen now, in the order of their names.
    public var seen: [Sighting] { kept.values.sorted { $0.name < $1.name } }

    /// How long after a question that failed the system is asked again.
    static let asksAgain = 2_000
    /// How long a new look has to find again what the one before had seen.
    static let settles = 10_000

    /// `type` is another than the helper's in the tests alone.
    public init(clock: any RunningClock, type: String = Wire.serviceType) {
        self.clock = clock
        self.type = type
    }

    public func start() { if browser == nil { look() } }

    /// Looks from the beginning. The system tells of a helper that comes, that goes and that has another
    /// address, so this is for when it failed to. What was seen stays while the new look finds it again, so
    /// that nobody's list of helpers empties.
    public func again() {
        guard browser != nil else { return }
        end()
        look()
        settling?.cancel()
        settling = clock.after(Self.settles) { [weak self] in
            guard let self else { return }
            settling = nil
            forgetWhatHasGone()
        }
    }

    private func look() {
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: NWParameters())
        self.browser = browser
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, changes in
            guard let self, browser === self.browser else { return }
            // One that went and is back in the same breath may be at another port.
            for case let .added(result) in changes {
                if case let .service(name, _, _, _) = result.endpoint { asking[name] = nil }
            }
            found(results)
        }
        browser.stateUpdateHandler = { [weak self, weak browser] state in
            guard let self, browser === self.browser else { return }
            if let refused = Self.refusal(state), refused != self.refused {
                self.refused = refused
                changed?()
            }
            // One that failed does not come back by itself. Another is begun after a while.
            guard case .failed = state else { return }
            _ = clock.after(Self.settles) { [weak self] in
                if let self, let browser, browser === self.browser { again() }
            }
        }
        browser.start(queue: .main)
    }

    /// Whether a look in this state was refused by the system. Nil where the state does not say. One that was refused waits, and
    /// Network.framework has it go on by itself once the person has allowed it. The app looks anew then all the same.
    static func refusal(_ state: NWBrowser.State) -> Bool? {
        switch state {
        case .ready: false
        case let .waiting(.dns(code)), let .failed(.dns(code)): code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) ? true : nil
        default: nil
        }
    }

    /// Ends the present look, and keeps what was seen.
    private func end() {
        browser?.cancel()
        browser = nil
        asking = [:]
        shown = [:]
    }

    public func stop() {
        end()
        settling?.cancel()
        settling = nil
        guard !kept.isEmpty else { return }
        kept = [:]
        changed?()
    }

    private func found(_ results: Set<NWBrowser.Result>) {
        var now: [String: (domain: String, id: String?)] = [:]
        for result in results {
            // A Mac on both the cable and the Wi-Fi may be seen once on each.
            guard case let .service(name, _, domain, _) = result.endpoint else { continue }
            var id: String?
            if case let .bonjour(record) = result.metadata { id = record["id"].flatMap { $0.isEmpty ? nil : $0 } }
            if now[name]?.id == nil { now[name] = (domain, id) }
        }
        shown = now
        asking = asking.filter { now[$0.key] != nil }
        for (name, one) in now {
            ask(name)
            // Its address is known already, and what it says of itself is another.
            if var seen = kept[name], seen.id != one.id {
                seen.id = one.id
                keep(seen)
            }
        }
        if settling == nil { forgetWhatHasGone() }
    }

    private func forgetWhatHasGone() {
        let gone = kept.keys.filter { shown[$0] == nil }
        guard !gone.isEmpty else { return }
        for name in gone { kept[name] = nil }
        changed?()
    }

    /// Asks where a helper is, and goes on being told for as long as it is shown.
    private func ask(_ name: String) {
        guard let one = shown[name], asking[name] == nil else { return }
        asking[name] = Lookup(name: name, type: type, domain: one.domain) { [weak self] host, port in
            guard let self else { return }
            keep(Sighting(name: name, host: host, port: port, id: shown[name]?.id))
        } failed: { [weak self] in
            guard let self else { return }
            asking[name] = nil
            _ = clock.after(Self.asksAgain) { [weak self] in self?.ask(name) }
        }
    }

    private func keep(_ sighting: Sighting) {
        guard kept[sighting.name] != sighting else { return }
        kept[sighting.name] = sighting
        changed?()
    }
}
