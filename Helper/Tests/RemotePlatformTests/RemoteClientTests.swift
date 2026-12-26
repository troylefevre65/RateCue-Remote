// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import Testing
@testable import RemoteCore
@testable import RemotePlatform

/// The helper's client, where a test can reach what the network decides.
@Suite struct RemoteClientTests {
    /// macOS can refuse a connection for want of a port to go out from, when many were opened and
    /// closed on the Mac just before, and says "Address already in use". That is no helper that is
    /// gone. A test cannot have macOS refuse, so the client is told here that it did.
    @Test func aConnectionMacOSRefusedForWantOfAPortIsOpenedAgainAndNoOther() throws {
        // That reason alone, and three times at most.
        let usual = RemoteClient.Again()
        #expect(usual.when(.posix(.EADDRINUSE)))
        #expect(!usual.when(.posix(.ECONNREFUSED)))
        #expect(!usual.when(.posix(.ETIMEDOUT)))
        #expect(!usual.when(.tls(errSSLBadCert)))
        #expect(usual.most == 3)

        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var openedAgain = 0
        client.queue.sync { client.openAgain = { openedAgain += 1 } }
        func opened() -> Int { client.queue.sync { openedAgain } }

        for time in 1...3 {
            client.queue.sync { client.waited(.posix(.EADDRINUSE)) }
            for _ in 0..<200 where opened() < time { Thread.sleep(forTimeInterval: 0.01) }
            #expect(opened() == time)
        }
        // It is the same client still, and is answered.
        #expect(try client.request(["type": "handsets"])["handsets"] != nil)

        // A fourth refusal is one too many, and the client says that the helper cannot be reached.
        client.queue.sync { client.waited(.posix(.EADDRINUSE)) }
        Thread.sleep(forTimeInterval: 0.2)
        #expect(opened() == 3)
        #expect(closed { try client.request(["type": "handsets"], timeout: 5) })

        // A helper that does not listen is no such refusal: said at once, and nothing is opened again.
        let other = try rig.client()
        defer { other.close() }
        var otherOpenedAgain = 0
        other.queue.sync {
            other.openAgain = { otherOpenedAgain += 1 }
            other.waited(.posix(.ECONNREFUSED))
        }
        #expect(closed { try other.request(["type": "handsets"], timeout: 5) })
        Thread.sleep(forTimeInterval: 0.2)
        #expect(other.queue.sync { otherOpenedAgain } == 0)
    }

    /// With no helper at the port, a client is told so without delay, as a command at the Mac needs it.
    @Test func aHelperThatDoesNotListenIsSaidAtOnce() throws {
        let rig = try Rig()
        let port = rig.port
        rig.stop()
        Thread.sleep(forTimeInterval: 0.3)
        let client = RemoteClient(port: port, trust: .pinned(Rig.identity.fingerprint))
        defer { client.close() }
        let began = Date()
        #expect(closed { try client.hello(token: Rig.token) })
        #expect(Date().timeIntervalSince(began) < 5)
    }

    /// True when what was asked ended with the connection closed.
    private func closed(_ ask: () throws -> Any) -> Bool {
        do {
            _ = try ask()
            return false
        } catch RemoteClient.Failure.closed {
            return true
        } catch {
            return false
        }
    }
}
