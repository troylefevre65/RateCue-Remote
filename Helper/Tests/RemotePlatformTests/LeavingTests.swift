// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// What the helper's log says when a client that had said hello is gone.
@Suite struct LeavingTests {
    private let handset = Handset(id: "h-1", name: "Listening Chair", tokenHash: "x", pairedAt: Date(timeIntervalSince1970: 0))

    @Test func theLogNamesWhoLeftAndWhy() {
        let who = Gatekeeper.Who.handset(handset)
        #expect(RemoteServer.leftLine(who, .closed, connected: 0)
            == "The handset \"Listening Chair\" left: it closed the connection. 0 connected.")
        #expect(RemoteServer.leftLine(who, .silent(seconds: 45), connected: 1)
            == "The handset \"Listening Chair\" left: nothing was heard from it for 45 seconds. 1 connected.")
        #expect(RemoteServer.leftLine(who, .ended, connected: 0)
            == "The handset \"Listening Chair\" left: the helper ended the connection. 0 connected.")
        #expect(RemoteServer.leftLine(.thisMac, .lost("POSIXErrorCode(rawValue: 54): Connection reset by peer"), connected: 2)
            == "A client on this Mac left: the connection was lost (POSIXErrorCode(rawValue: 54): Connection reset by peer). 2 connected.")
    }

    @Test func whatTheNetworkSaidIsKeptShort() {
        let line = RemoteServer.leftLine(.thisMac, .lost(String(repeating: "x", count: 500)), connected: 0)
        #expect(line.count < 160)
        #expect(line.hasSuffix("). 0 connected."))
    }

    @Test func aClientThatGoesIsLoggedOnceWithAReason() throws {
        let rig = try Rig()
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let client = try rig.client()
        client.close()
        var left: [String] = []
        let until = Date().addingTimeInterval(5)
        while left.isEmpty, Date() < until {
            Thread.sleep(forTimeInterval: 0.05)
            left = rig.serverQueue.sync { lines.filter { $0.contains(" left: ") } }
        }
        // A moment more, in case the one going were logged twice.
        Thread.sleep(forTimeInterval: 0.3)
        left = rig.serverQueue.sync { lines.filter { $0.contains(" left: ") } }
        #expect(left.count == 1)
        // The client went by itself and said so. Until Dec 24, 2026 it cut the connection with
        // nothing said, and this line read "the connection was lost (… 96 …)" for every command
        // run at the Mac.
        #expect(left.first == "A client on this Mac left: it closed the connection. 0 connected.")
    }

    @Test func closingTwiceSaysItOnce() throws {
        let rig = try Rig()
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let client = try rig.client()
        client.close()
        client.close()
        Thread.sleep(forTimeInterval: 0.6)
        let left = rig.serverQueue.sync { lines.filter { $0.contains(" left: ") } }
        #expect(left == ["A client on this Mac left: it closed the connection. 0 connected."])
    }
}
