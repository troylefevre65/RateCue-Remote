// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteLink
import RemoteRules

/// Looks for no helper, and so asks for no permission.
private final class NoFinder: HelperFinding {
    let seen: [Sighting] = []
    let refused = false
    let late = false
    var changed: (() -> Void)?
    func start() {}
    func again() {}
    func stop() {}
}

/// Has the demo's own pairing, and keeps no other. The device's place for pairings is neither read nor written.
private final class DemoStore: PairingStore {
    static let pairing = Pairing(
        helper: Demo.mark, certificate: Fingerprint(parsing: String(repeating: "0", count: 64))!, host: "", port: 1, token: Demo.mark, handsetName: Demo.mark,
        handsetID: "00000000"
    )
    func read() -> Pairing? { Self.pairing }
    func keep(_: Pairing) -> Bool { false }
    func forget() {}
}

extension Surroundings {
    /// What the demo runs in, in place of the device: a helper within the app, no search, no network, no pairing of the device's, and a folder
    /// of its own for what is kept. That is emptied as the demo begins.
    public static func demo(app: String, screen: Int, clock: any RunningClock = MainClock(), cover: @escaping (_ name: String) -> Data?) -> Surroundings {
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("RateCueRemoteDemo")
        try? FileManager.default.removeItem(at: kept)
        let helper = DemoHelper(clock: clock, cover: cover)
        var made = Surroundings(
            clock: clock, line: { _ in helper }, finder: NoFinder(), network: NetworkWatch(watches: false), store: DemoStore(), caches: kept, app: app, screen: screen
        )
        made.isDemo = true
        return made
    }
}
