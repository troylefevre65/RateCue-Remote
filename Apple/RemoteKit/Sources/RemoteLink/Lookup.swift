// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules
import dnssd

/// Asks the system where one advertised helper is, and goes on being told: a Mac may be given another
/// address at any time, and announces it.
///
/// It is the system's own question and not a connection's. Network.framework looks a service's address up
/// once and gives the same one for a while after, though the system has been told of the new one.
///
/// Everything here is on the main queue. Only IPv4 addresses are asked for: a home network is known by its
/// private addresses, and an IPv6 address there may be one of the internet's.
final class Lookup {
    /// The address and the port, each time either is another.
    private let found: (_ host: String, _ port: Int) -> Void
    /// The system does not answer this question any more, and has to be asked again.
    private let failed: () -> Void
    private var question: DNSServiceRef?
    private var port = 0
    /// The addresses the host has now, in the order they were told.
    private var addresses: [String] = []
    private var told: String?

    init(name: String, type: String, domain: String, found: @escaping (_ host: String, _ port: Int) -> Void, failed: @escaping () -> Void) {
        self.found = found
        self.failed = failed
        let error = DNSServiceResolve(
            &question, 0, 0, name, type, domain,
            { _, _, _, error, _, target, port, _, _, context in
                guard let context else { return }
                let this = Unmanaged<Lookup>.fromOpaque(context).takeUnretainedValue()
                this.resolved(error, target.map { String(cString: $0) }, Int(UInt16(bigEndian: port)))
            }, Unmanaged.passUnretained(self).toOpaque()
        )
        begin(error)
    }

    deinit { end() }

    /// Ends the question. Nothing is told after it.
    func end() {
        if let question { DNSServiceRefDeallocate(question) }
        question = nil
    }

    private func begin(_ error: DNSServiceErrorType) {
        guard error == kDNSServiceErr_NoError, let question, DNSServiceSetDispatchQueue(question, .main) == kDNSServiceErr_NoError else { return fail() }
    }

    /// In its turn, so that whoever asks has the question in hand before it hears that it failed.
    private func fail() {
        end()
        DispatchQueue.main.async { [weak self] in self?.failed() }
    }

    /// Where the service is, by the name of its host. That much is asked once, as the system wants it. A
    /// helper at another port advertises itself anew.
    private func resolved(_ error: DNSServiceErrorType, _ host: String?, _ port: Int) {
        guard error == kDNSServiceErr_NoError, let host else { return fail() }
        end()
        self.port = port
        let error = DNSServiceGetAddrInfo(
            &question, 0, 0, DNSServiceProtocol(kDNSServiceProtocol_IPv4), host,
            { _, flags, _, error, _, address, _, context in
                guard let context else { return }
                let this = Unmanaged<Lookup>.fromOpaque(context).takeUnretainedValue()
                this.told(error, address, there: flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0)
            }, Unmanaged.passUnretained(self).toOpaque()
        )
        begin(error)
    }

    private func told(_ error: DNSServiceErrorType, _ address: UnsafePointer<sockaddr>?, there: Bool) {
        // A host that says it has no such address may come to have one, and is still being asked.
        if error == kDNSServiceErr_NoSuchRecord { return }
        guard error == kDNSServiceErr_NoError else { return fail() }
        guard let address, let text = Self.text(address) else { return }
        addresses.removeAll { $0 == text }
        if there { addresses.append(text) }
        // With none left the last one stands: a Mac takes its old address back before it gives the new one.
        guard let best = addresses.first(where: { !Self.isMadeUp($0) }) ?? addresses.first, best != told else { return }
        told = best
        found(best, port)
    }

    /// An address a device gives itself when nobody gives it one. Any other is better.
    private static func isMadeUp(_ address: String) -> Bool { address.hasPrefix("169.254.") }

    private static func text(_ address: UnsafePointer<sockaddr>) -> String? {
        guard address.pointee.sa_family == sa_family_t(AF_INET) else { return nil }
        return address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { four in
            var number = four.pointee.sin_addr
            var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            return inet_ntop(AF_INET, &number, &text, socklen_t(text.count)).map { String(cString: $0) }
        }
    }
}
