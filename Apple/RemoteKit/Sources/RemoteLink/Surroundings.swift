// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules

/// What shows the helpers on the home network.
public protocol HelperFinding: AnyObject {
    /// The helpers seen now.
    var seen: [Sighting] { get }
    /// True while the device does not let the app look for any.
    var refused: Bool { get }
    /// True once it has looked for a while and seen none.
    var late: Bool { get }
    /// Called on the main queue when a helper has come or gone, when the device lets the app look or no longer does, and when none
    /// has come for a while.
    var changed: (() -> Void)? { get set }
    func start()
    /// Looks from the beginning, while what was seen stays for as long as that takes.
    func again()
    func stop()
}

extension Finder: HelperFinding {}

/// Says when the device has a network again, so that the helper is looked for then and not when the next
/// try comes due. And it knows whether the device is on a network that a helper could be on.
public final class NetworkWatch {
    private var monitors: [NWPathMonitor] = []
    /// Whether the device has Wi-Fi, and whether it has a cable. Nil until the system has said.
    var onWifi: Bool?
    var onCable: Bool?
    private let watches: Bool

    /// One that does not watch says nothing, and asks the system for nothing.
    public init(watches: Bool = true) { self.watches = watches }

    /// True where the device has neither, whatever else it has. No helper is reached then, and that is why.
    public var away: Bool { onWifi == false && onCable == false }

    public func start(back: @escaping () -> Void) {
        guard watches, monitors.isEmpty else { return }
        watch(NWPathMonitor(requiredInterfaceType: .wifi)) { [weak self] in self?.onWifi = $0 }
        watch(NWPathMonitor(requiredInterfaceType: .wiredEthernet)) { [weak self] in self?.onCable = $0 }
        watch(NWPathMonitor()) { if $0 { back() } }
    }

    private func watch(_ monitor: NWPathMonitor, _ changed: @escaping (_ there: Bool) -> Void) {
        monitors.append(monitor)
        monitor.pathUpdateHandler = { changed($0.status == .satisfied) }
        monitor.start(queue: .main)
    }

    public func stop() {
        monitors.forEach { $0.cancel() }
        monitors = []
        onWifi = nil
        onCable = nil
    }
}
