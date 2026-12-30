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

    /// The remote is told the same in both cases. Whoever reads the log is to know a code mistyped from a pairing that ran out.
    @Test func aWrongCodeIsToldFromNoPairingInTheLogAlone() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let code = try #require(try rig.openPairing()["code"] as? String)
        rig.treatConnectionsAsFromTheHomeNetwork()
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let wrong = code == "000000" ? "000001" : "000000"
        var answers: Set<String> = []
        for _ in 0...PairingWindow.mostWrongTries {
            let guesser = rig.connection()
            defer { guesser.close() }
            do {
                try guesser.request(["type": "pair", "code": wrong, "name": "x"], timeout: 5)
                answers.insert("paired")
            } catch let RemoteClient.Failure.refused(code, message, _) { answers.insert("\(code): \(message)") }
        }
        #expect(answers == ["unauthorized: No pairing is open for this."])
        // The Mac's own client that opened the pairing leaves meanwhile, and has a line for that.
        #expect(rig.serverQueue.sync { lines.filter { !$0.hasPrefix("A client on this Mac") } } == [
            "A connection from the home network was refused: it has not the code of the pairing that is open.",
            "The pairing was ended by wrong tries.",
            "A connection from the home network was refused with \"No pairing is open for this.\""
        ])
    }

    @Test func aRemoteTooManyHasNoWrongCodeInTheLog() throws {
        var list = HandsetList()
        for number in 1...HandsetList.most { _ = list.add(name: "Remote \(number)", token: "token \(number)", at: Date(timeIntervalSince1970: 0)) }
        let rig = try Rig(handsets: list)
        defer { rig.stop() }
        let digits = try #require(try rig.openPairing()["code"] as? String)
        let mac = try rig.client()
        defer { mac.close() }
        rig.treatConnectionsAsFromTheHomeNetwork()
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let another = rig.connection()
        defer { another.close() }
        #expect(code { try another.request(["type": "pair", "code": digits, "name": "x"]) } == "tooManyHandsets")
        // Whoever opened the pairing is told why it is over.
        let state = try mac.request(["type": "pairingState"])
        #expect(state["open"] as? Bool == false)
        #expect(state["problem"] as? String == "The helper has 16 remotes paired already. Remove one at the Mac.")
        #expect(rig.serverQueue.sync { lines.filter { !$0.hasPrefix("A client on this Mac") } } == [
            "A connection from the home network was refused with \"The helper has 16 remotes paired already. Remove one at the Mac.\""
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
