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
    /// Called on the main queue when a helper has come or gone, and when the device lets the app look or no longer does.
    var changed: (() -> Void)? { get set }
    func start()
    /// Looks from the beginning, while what was seen stays for as long as that takes.
    func again()
    func stop()
}

extension Finder: HelperFinding {}

/// Says when the device has a network again, so that the helper is looked for then and not when the next
/// try comes due.
public final class NetworkWatch {
    private var monitor: NWPathMonitor?

    public init() {}

    public func start(back: @escaping () -> Void) {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        self.monitor = monitor
        monitor.pathUpdateHandler = { path in if path.status == .satisfied { back() } }
        monitor.start(queue: .main)
    }

    public func stop() {
        monitor?.cancel()
        monitor = nil
    }
}
