// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import Testing
@testable import RemotePlatform

/// The helper's client where macOS does not open its connection.
///
/// macOS refuses a connection with "Address already in use" when the port it is to go out from is
/// held. By its own choice it does so rarely. Here the client is to go out from a port that a
/// socket of the test holds, and macOS refuses it as it does then: the Hi-Fi Mac's session found
/// that on Dec 25, 2026.
@Suite struct RemoteClientTests {
    /// A port of this Mac's loopback, held by a socket until it is let go.
    private final class HeldPort {
        let number: UInt16
        private var socket: Int32

        init() throws {
            socket = Darwin.socket(AF_INET, SOCK_STREAM, 0)
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_addr.s_addr = inet_addr("127.0.0.1")
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let held = withUnsafeMutablePointer(to: &address) { [socket] in
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(socket, $0, length) == 0 && getsockname(socket, $0, &length) == 0 }
            }
            number = UInt16(bigEndian: address.sin_port)
            try #require(held && number != 0, "no port could be held")
        }

        func letGo() {
            if socket >= 0 { close(socket) }
            socket = -1
        }

        deinit { letGo() }
    }

    /// A client whose connections all go out from `port`.
    private func client(of rig: Rig, from port: HeldPort, most: Int = RemoteClient.Again().most) -> RemoteClient {
        RemoteClient(port: rig.port, trust: .pinned(Rig.identity.fingerprint), again: .init(most: most, from: { _ in port.number }))
    }

    /// The port stays held, as one does at which another helper listens. What gets through is a
    /// connection from another port, with what was asked before macOS refused the first.
    @Test func aConnectionThatMacOSRefusedIsFollowedByOneFromAnotherPort() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let port = try HeldPort()
        defer { port.letGo() }
        let itsOwn = RemoteClient.Again()
        let client = RemoteClient(
            port: rig.port, trust: .pinned(Rig.identity.fingerprint), again: .init(from: { $0 == 0 ? port.number : itsOwn.from($0) })
        )
        defer { client.close() }
        #expect(try client.hello(token: Rig.token)["ok"] as? Bool == true)
        #expect(client.timesOpenedAgain >= 1)
        #expect(try client.request(["type": "handsets"])["handsets"] != nil)
    }

    /// macOS chooses first. After that the client does, among the ports macOS gives out itself.
    @Test func thePortIsMacOSsToChooseTheFirstTimeAlone() {
        let from = RemoteClient.Again().from
        #expect(from(0) == nil)
        let ports = (1...50).compactMap { from($0) }
        #expect(ports.count == 50)
        #expect(Set(ports).count > 40)
        #expect(ports.allSatisfy { $0 >= 49_152 })
    }

    /// A client that says something and is closed at once has said it.
    @Test func whatWasSentBeforeTheCloseGoesOutBeforeIt() throws {
        let rig = try Rig()
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let client = rig.connection()
        client.send(Messages.text(["type": "hello", "id": 1, "token": Rig.token, "protocol": Wire.version, "app": "one that leaves"]))
        client.close()
        func said() -> Bool { rig.serverQueue.sync { lines.contains { $0.hasPrefix("A client on this Mac said hello (one that leaves)") } } }
        for _ in 0..<500 where !said() { Thread.sleep(forTimeInterval: 0.01) }
        #expect(said())
    }

    /// A client that is closed while macOS refuses it opens nothing more.
    @Test func aClientThatIsClosedMeanwhileOpensNoOther() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let port = try HeldPort()
        let client = client(of: rig, from: port, most: 1_000)
        for _ in 0..<1_000 where client.timesOpenedAgain < 2 { Thread.sleep(forTimeInterval: 0.01) }
        client.close()
        let opened = client.timesOpenedAgain
        port.letGo()
        #expect(isClosed { try client.hello(token: Rig.token) })
        #expect(client.timesOpenedAgain <= opened + 1)
    }

    @Test func aConnectionThatMacOSRefusedIsOpenedAgainUntilItGetsThrough() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let port = try HeldPort()
        // More tries than it has by itself, so that a Mac busy with the other tests is no reason to fail.
        let client = client(of: rig, from: port, most: 1_000)
        defer { client.close() }
        for _ in 0..<1_000 where client.timesOpenedAgain < 2 { Thread.sleep(forTimeInterval: 0.01) }
        #expect(client.timesOpenedAgain >= 2)
        port.letGo()
        #expect(try client.hello(token: Rig.token)["ok"] as? Bool == true)
        #expect(try client.request(["type": "handsets"])["handsets"] != nil)
    }

    @Test func aConnectionThatMacOSRefusesEachTimeIsGivenUp() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let port = try HeldPort()
        let client = client(of: rig, from: port)
        defer { client.close() }
        #expect(isClosed { try client.hello(token: Rig.token) })
        #expect(client.timesOpenedAgain == 10)
    }

    /// With no helper at the port a client is told so without delay, as a command at the Mac needs
    /// it, and nothing is opened again.
    @Test func aHelperThatDoesNotListenIsSaidAtOnce() throws {
        let rig = try Rig()
        let port = rig.port
        rig.stop()
        Thread.sleep(forTimeInterval: 0.3)
        let client = RemoteClient(port: port, trust: .pinned(Rig.identity.fingerprint))
        defer { client.close() }
        let began = Date()
        #expect(isClosed { try client.hello(token: Rig.token) })
        #expect(Date().timeIntervalSince(began) < 5)
        #expect(client.timesOpenedAgain == 0)
    }

    /// True when what was asked ended with the connection closed.
    private func isClosed(_ ask: () throws -> Any) -> Bool {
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
