// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import ImageIO
import RemoteTestSupport
import Testing
import UniformTypeIdentifiers
@testable import RemoteModel
@testable import RemoteRules

/// A device a test has in its hands: a clock and a connection it moves, helpers it shows, and a place where the pairing is kept.
final class HandDevice {
    final class Finding: HelperFinding {
        var seen: [Sighting] = []
        var changed: (() -> Void)?
        private(set) var looking = false
        private(set) var looksAnew = 0
        func start() { looking = true }
        func again() { looksAnew += 1 }
        func stop() { looking = false }
        func show(_ helpers: Sighting...) {
            seen = helpers
            changed?()
        }
    }

    final class Store: PairingStore {
        var pairing: Pairing?
        var takes = true
        func read() -> Pairing? { pairing }
        func keep(_ pairing: Pairing) -> Bool {
            if takes { self.pairing = pairing }
            return takes
        }
        func forget() { pairing = nil }
    }

    let clock = HandClock()
    let finding = Finding()
    let store = Store()
    /// The connections that were made, in their order. The first is the session's.
    private(set) var lines: [HandLine] = []
    /// Where each asks to go.
    private(set) var endpoints: [() -> Endpoint?] = []
    var today = 1_800_000_000_000
    let caches = FileManager.default.temporaryDirectory.appendingPathComponent("remotekit-tests-\(UUID().uuidString)")

    static let certificate = Fingerprint(parsing: String(repeating: "ab", count: 32))!
    static let pairing = Pairing(
        helper: "A Mac", certificate: certificate, host: "192.168.1.20", port: 47_826, token: "the token", handsetName: "A remote", handsetID: "0a1b2c3d"
    )

    init(paired: Bool = true) { if paired { store.pairing = Self.pairing } }

    deinit { try? FileManager.default.removeItem(at: caches) }

    var surroundings: Surroundings {
        Surroundings(
            clock: clock,
            line: { [unowned self] endpoint in
                let line = HandLine()
                lines.append(line)
                endpoints.append(endpoint)
                return line
            },
            finder: finding, store: store, caches: caches, app: "0.1.0 (1)", today: { [unowned self] in today }
        )
    }
}

@MainActor @Suite struct ControllerTests {
    private let device = HandDevice()
    private let controller: Controller
    private let replies: [String: JSONObject]

    init() throws {
        controller = Controller(device.surroundings)
        replies = try Fixtures.read("replies.json")
    }

    private var line: HandLine { device.lines[0] }

    /// Plays the helper's part up to a good hello.
    private func connect() throws {
        controller.shown()
        line.hear(.opened)
        let hello = try #require(replies["hello"])
        line.hear(hello.merging(["id": .whole(line.lastID)]) { $1 })
    }

    @Test func itConnectsWhileItIsOnShowAndLetsGoWhenItIsNot() throws {
        #expect(controller.link == .idle)
        #expect(!device.finding.looking)
        try connect()
        #expect(controller.link.isConnected)
        #expect(device.finding.looking)
        #expect(controller.state != nil)
        controller.hidden()
        #expect(controller.link == .idle)
        #expect(controller.state == nil, "An old state is never shown as the present one.")
        #expect(!device.finding.looking)
        #expect(line.closed > 0)
    }
}
