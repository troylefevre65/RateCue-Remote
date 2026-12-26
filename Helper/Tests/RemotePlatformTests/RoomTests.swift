// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport
import Testing

/// How many may be connected at once: every remote that can be paired, and this Mac's own commands
/// besides.
@Suite struct RoomTests {
    /// Remotes that are paired already, each with its key.
    private static func paired(_ count: Int) -> (list: HandsetList, tokens: [String]) {
        var list = HandsetList()
        let tokens = (1...count).map { String(format: "%064x", $0) }
        for (at, token) in tokens.enumerated() { _ = list.add(name: "Remote \(at + 1)", token: token, at: Date(timeIntervalSince1970: 0)) }
        return (list, tokens)
    }

    /// What a client is told whose connection is closed before anything was read from it.
    private static let closed = RemoteClient.Failure.closed.description

    private func from(_ scope: PeerScope, _ rig: Rig) {
        rig.serverQueue.sync { rig.server.scope = { _ in scope } }
    }

    @Test func everyRemoteThatCanBePairedIsConnectedAtOnceAndTheMacHasRoomBesides() throws {
        let (list, tokens) = Self.paired(HandsetList.most)
        let rig = try Rig(handsets: list)
        defer { rig.stop() }
        from(.home, rig)
        var remotes: [RemoteClient] = []
        defer { remotes.forEach { $0.close() } }
        for token in tokens {
            remotes.append(rig.connection())
            try remotes.last?.hello(token: token)
        }
        for remote in remotes { #expect(try remote.request(["type": "state"])["state"] != nil) }

        from(.thisMac, rig)
        let mac = try rig.client()
        defer { mac.close() }
        let listed = try #require(try mac.request(["type": "handsets"])["handsets"] as? [[String: Any]])
        #expect(listed.count == HandsetList.most)
        #expect(listed.allSatisfy { $0["connected"] as? Bool == true })
    }

    @Test func withNoRoomLeftARemoteIsTurnedAwayAndTheLogSaysSoOnce() throws {
        let (list, tokens) = Self.paired(4)
        let rig = try Rig(handsets: list)
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync {
            rig.server.log = { lines.append($0) }
            rig.server.mostFromTheNetwork = 2
        }
        from(.home, rig)
        let first = rig.connection(), second = rig.connection()
        defer { second.close() }
        try first.hello(token: tokens[0])
        try second.hello(token: tokens[1])
        for token in tokens[2...] {
            let late = rig.connection()
            defer { late.close() }
            #expect(code { try late.hello(token: token) } == Self.closed)
        }
        #expect(rig.serverQueue.sync { lines.filter { $0.contains("turned away") } }
            == ["A connection from the home network was turned away for want of room: 2 are open, and 0 of them have not said hello."])

        // The Mac's own commands have places of their own.
        from(.thisMac, rig)
        let mac = try rig.client()
        defer { mac.close() }
        #expect((try mac.request(["type": "handsets"])["handsets"] as? [Any])?.count == 4)

        // A remote that goes leaves its place to the next.
        from(.home, rig)
        first.close()
        let until = Date().addingTimeInterval(5)
        while Date() < until, !rig.serverQueue.sync(execute: { lines.contains { $0.contains(" left: ") } }) { Thread.sleep(forTimeInterval: 0.02) }
        let next = rig.connection()
        defer { next.close() }
        try next.hello(token: tokens[2])
    }

    @Test func connectionsThatSayNothingDoNotKeepTheMacOut() throws {
        let (list, tokens) = Self.paired(1)
        let rig = try Rig(handsets: list)
        defer { rig.stop() }
        rig.serverQueue.sync {
            rig.server.mostStrangers = 1
            rig.server.helloWithin = 60
        }
        from(.home, rig)
        let silent = rig.connection()
        defer { silent.close() }
        // The helper has it once it has shown it its certificate.
        let until = Date().addingTimeInterval(10)
        while silent.seenCertificate == nil, Date() < until { Thread.sleep(forTimeInterval: 0.02) }
        #expect(silent.seenCertificate != nil)
        let remote = rig.connection()
        defer { remote.close() }
        #expect(code { try remote.hello(token: tokens[0]) } == Self.closed)

        from(.thisMac, rig)
        let mac = try rig.client()
        defer { mac.close() }
        #expect(try mac.request(["type": "state"])["state"] != nil)
    }
}
