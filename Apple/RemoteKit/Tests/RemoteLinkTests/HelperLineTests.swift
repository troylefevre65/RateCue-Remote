// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteLink
@testable import RemoteRules

/// The connection over real TLS on this Mac. The line is used from the main queue, as the app uses it.
@MainActor @Suite(.serialized) struct HelperLineTests {
    /// What a line said, in its order.
    @MainActor private final class Heard {
        var events: [LineEvent] = []
        var isOpen: Bool { events.contains(.opened) }
        var isClosed: Bool { events.contains { if case .closed = $0 { true } else { false } } }
    }

    private func line(to port: Int, _ certificate: Fingerprint?, host: String = "127.0.0.1") -> HelperLine {
        HelperLine(clock: MainClock()) { Endpoint(host: host, port: port, certificate: certificate.map(Endpoint.Certificate.only) ?? .any) }
    }

    @Test func thePairedHelperIsTakenAndMessagesGoBothWays() async throws {
        let helper = try MiniHelper(.one) { ["\($0) back", "and more"] }
        defer { helper.stop() }
        let line = line(to: helper.port, TestIdentity.one.fingerprint)
        let heard = Heard()
        #expect(!line.send("too soon"))
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isOpen })
        #expect(line.shown == TestIdentity.one.fingerprint)
        #expect(line.send("there"))
        #expect(await comes { heard.events.count == 3 })
        #expect(heard.events == [.opened, .text("there back"), .text("and more")])
        // A large picture comes in one message.
        let large = String(repeating: "x", count: 900_000)
        #expect(line.send(large))
        #expect(await comes { heard.events.contains(.text(large + " back")) })

        // It leaves with a word, and hears nothing more.
        line.close()
        #expect(await comes { helper.left == 1 })
        #expect(!line.send("too late"))
        #expect(!heard.isClosed)
    }

    @Test func anotherHelpersCertificateIsRefusedAndNothingIsSent() async throws {
        let helper = try MiniHelper(.another)
        defer { helper.stop() }
        let line = line(to: helper.port, TestIdentity.one.fingerprint)
        let heard = Heard()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isClosed })
        #expect(heard.events == [.closed(HelperLine.notThePairedHelper)])
        #expect(line.shown == nil)
        #expect(helper.heard.isEmpty)
    }

    /// The twelve digits that a person types name the certificate, as a QR code does.
    @Test func theTypedDigitsTakeTheHelperTheyNameAndNoOther() async throws {
        let typed = TypedCode(code: "123456", certificate: TestIdentity.one.fingerprint)
        for identity in [TestIdentity.one, .another] {
            let helper = try MiniHelper(identity) { ["\($0) back"] }
            defer { helper.stop() }
            let line = HelperLine(clock: MainClock()) { Endpoint(host: "127.0.0.1", port: helper.port, typed: typed) }
            let heard = Heard()
            line.open { heard.events.append($0) }
            #expect(await comes { heard.isOpen || heard.isClosed })
            if identity.fingerprint == TestIdentity.one.fingerprint {
                #expect(heard.events == [.opened])
                #expect(line.shown == identity.fingerprint)
                line.close()
            } else {
                #expect(heard.events == [.closed(HelperLine.notThePairedHelper)])
                #expect(helper.heard.isEmpty)
            }
        }
    }

    @Test func withACodeAnyCertificateIsTakenAndSaidWhichItWas() async throws {
        let helper = try MiniHelper(.another)
        defer { helper.stop() }
        let line = line(to: helper.port, nil)
        let heard = Heard()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isOpen })
        #expect(line.shown == TestIdentity.another.fingerprint)
        line.close()
    }

    /// A TLS session that is taken up again shows no certificate. The line begins each one from nothing, so that a second try
    /// with a code says again who answered, and a helper that was once taken unproven is judged like any other.
    @Test func aCertificateIsSeenAtEveryConnection() async throws {
        let helper = try MiniHelper(.another) { ["\($0) back"] }
        defer { helper.stop() }
        var expected: Fingerprint?
        let line = HelperLine(clock: MainClock()) { 
            Endpoint(host: "127.0.0.1", port: helper.port, certificate: expected.map(Endpoint.Certificate.only) ?? .any)
        }
        for _ in 1...3 {
            let heard = Heard()
            line.open { heard.events.append($0) }
            #expect(await comes { heard.isOpen })
            #expect(line.shown == TestIdentity.another.fingerprint)
            // The session's ticket comes with what is read after the handshake.
            #expect(line.send("hello"))
            #expect(await comes { heard.events.count == 2 })
            line.close()
        }
        expected = TestIdentity.one.fingerprint
        for _ in 1...2 {
            let heard = Heard()
            line.open { heard.events.append($0) }
            #expect(await comes { heard.isClosed })
            #expect(heard.events == [.closed(HelperLine.notThePairedHelper)])
        }
    }

    @Test func whatDoesNotNameTheProtocolIsLeft() async throws {
        let helper = try MiniHelper(.one, names: false)
        defer { helper.stop() }
        let line = line(to: helper.port, TestIdentity.one.fingerprint)
        let heard = Heard()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isClosed })
        #expect(heard.events == [.closed(HelperLine.anotherProtocol)])
        #expect(!line.send("hello"))
    }

    @Test func nobodyAtTheAddressIsSaidAtOnce() async throws {
        let helper = try MiniHelper(.one)
        let port = helper.port
        helper.stop()
        try await Task.sleep(nanoseconds: 200_000_000)
        let line = line(to: port, TestIdentity.one.fingerprint)
        let heard = Heard()
        let began = Date()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isClosed })
        #expect(heard.events == [.closed(HelperLine.cannotBeReached)])
        #expect(Date().timeIntervalSince(began) < 3)
    }

    @Test func aDeviceThatIsNotOnWifiIsToldSo() async throws {
        let helper = try MiniHelper(.one)
        let port = helper.port
        helper.stop()
        try await Task.sleep(nanoseconds: 200_000_000)
        var away = true
        let line = HelperLine(clock: MainClock(), away: { away }) { Endpoint(host: "127.0.0.1", port: port, certificate: .only(TestIdentity.one.fingerprint)) }
        // It is asked at every try: the Wi-Fi may have come back, and the Mac be off.
        for words in [HelperLine.notOnWifi, HelperLine.cannotBeReached] {
            let heard = Heard()
            line.open { heard.events.append($0) }
            #expect(await comes { heard.isClosed })
            #expect(heard.events == [.closed(words)])
            away = false
        }
    }

    @Test func anAddressThatIsNotOfTheHomeNetworkIsNotTried() async throws {
        for host in ["8.8.8.8", "example.org", "", "2001:db8::1"] {
            let line = line(to: 47_826, TestIdentity.one.fingerprint, host: host)
            let heard = Heard()
            line.open { heard.events.append($0) }
            #expect(heard.events.isEmpty, "It is told in its turn, and not from within the call.")
            #expect(await comes { heard.isClosed })
            #expect(heard.events == [.closed(HelperLine.addressNotKnown)], "\(host)")
        }
        let nowhere = HelperLine(clock: MainClock()) { nil }
        let heard = Heard()
        nowhere.open { heard.events.append($0) }
        #expect(await comes { heard.isClosed })
        #expect(heard.events == [.closed(HelperLine.addressNotKnown)])
    }

    @Test func aHelperThatDoesNotTakeTheProtocolIsSaid() async throws {
        let helper = try MiniHelper(.one, takes: false)
        defer { helper.stop() }
        let line = line(to: helper.port, TestIdentity.one.fingerprint)
        let heard = Heard()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isClosed })
        #expect(heard.events.count == 1)
        guard case let .closed(why)? = heard.events.first else { return }
        #expect(why == HelperLine.refusedTheConnection || why == HelperLine.cannotBeReached, "\(why ?? "no words")")
    }

    @Test func aHelperThatGoesIsNoticed() async throws {
        let helper = try MiniHelper(.one)
        let line = line(to: helper.port, TestIdentity.one.fingerprint)
        let heard = Heard()
        line.open { heard.events.append($0) }
        #expect(await comes { heard.isOpen })
        helper.stop()
        #expect(await comes { heard.isClosed })
        #expect(heard.events.count == 2)
    }

    @Test func aLineOpenedAgainHearsNothingOfTheConnectionBefore() async throws {
        let (first, second) = (try MiniHelper(.one) { ["first \($0)"] }, try MiniHelper(.one) { ["second \($0)"] })
        defer {
            first.stop()
            second.stop()
        }
        var port = first.port
        let line = HelperLine(clock: MainClock()) { Endpoint(host: "127.0.0.1", port: port, certificate: .only(TestIdentity.one.fingerprint)) }
        let (one, two) = (Heard(), Heard())
        line.open { one.events.append($0) }
        #expect(await comes { one.isOpen })
        port = second.port
        line.open { two.events.append($0) }
        #expect(await comes { two.isOpen })
        #expect(line.send("hello"))
        #expect(await comes { two.events.count == 2 })
        #expect(two.events == [.opened, .text("second hello")])
        #expect(one.events == [.opened])
        line.close()
    }
}
