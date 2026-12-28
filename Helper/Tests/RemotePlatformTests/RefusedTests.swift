// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport
import Testing

/// What the helper's log has of somebody who got nothing from it.
@Suite struct RefusedTests {
    private static let unknown = String(repeating: "a1", count: 32)

    /// A helper to which every connection comes from the home network, with what its log has.
    private func rig(helloWithin: Double? = nil) throws -> (rig: Rig, lines: () -> [String]) {
        let rig = try Rig(helloWithin: helloWithin)
        var lines: [String] = []
        rig.serverQueue.sync {
            rig.server.scope = { _ in .home }
            rig.server.log = { lines.append($0) }
        }
        return (rig, { rig.serverQueue.sync { lines } })
    }

    @Test func theLogSaysOnceThatARemoteItDoesNotKnowWasRefused() throws {
        let (rig, lines) = try rig()
        defer { rig.stop() }
        for _ in 1...3 {
            let stranger = rig.connection()
            defer { stranger.close() }
            #expect(code { try stranger.hello(token: Self.unknown) } == "unauthorized")
        }
        #expect(lines() == ["A connection from the home network was refused with \"The helper does not know this remote.\""])
        #expect(rig.sent.isEmpty)
    }

    @Test func eachReasonHasALineOfItsOwnAndNoneHasWhatWasSent() throws {
        let (rig, lines) = try rig()
        defer { rig.stop() }
        let asks = rig.connection(), pairs = rig.connection(), babbles = rig.connection()
        defer { [asks, pairs, babbles].forEach { $0.close() } }
        #expect(code { try asks.request(["type": "state"]) } == "unauthorized")
        #expect(code { try pairs.request(["type": "pair", "code": "271828", "name": "Study"]) } == "unauthorized")
        #expect(code { try babbles.request(["type": "xylophone"]) } == "badRequest")
        #expect(lines() == [
            "A connection from the home network was refused with \"Say hello first.\"",
            "A connection from the home network was refused with \"No pairing is open for this.\"",
            "A connection from the home network was refused: what it sent is no request."
        ])
    }

    @Test func oneThatSaysNothingIsClosedAndTheLogSaysSo() throws {
        let (rig, lines) = try rig(helloWithin: 0.3)
        defer { rig.stop() }
        let silent = rig.connection()
        defer { silent.close() }
        let until = Date().addingTimeInterval(10)
        while lines().isEmpty, Date() < until { Thread.sleep(forTimeInterval: 0.02) }
        #expect(lines() == ["A connection from the home network was closed, since no good hello came in time."])
    }

    @Test func aRemoteThatIsKnownHasNoSuchLine() throws {
        var list = HandsetList()
        _ = list.add(name: "Study", token: Self.unknown, at: Date(timeIntervalSince1970: 0))
        let known = try Rig(handsets: list)
        defer { known.stop() }
        var lines: [String] = []
        known.serverQueue.sync {
            known.server.scope = { _ in .home }
            known.server.log = { lines.append($0) }
        }
        let remote = known.connection()
        defer { remote.close() }
        try remote.hello(token: Self.unknown)
        // One that is let go for asking without end is known too, and has a line of its own.
        var answers: [String?] = []
        for _ in 0...RemoteServer.mostRequestsInTwoSeconds { answers.append(code { try remote.request(["type": "state"]) }) }
        #expect(answers.last == "badRequest" && answers.dropLast().allSatisfy { $0 == nil })
        #expect(known.serverQueue.sync { lines.filter { $0.contains("requests in two seconds") } }.count == 1)
        #expect(known.serverQueue.sync { lines.filter { $0.contains("A connection from") } } == [])
    }
}
