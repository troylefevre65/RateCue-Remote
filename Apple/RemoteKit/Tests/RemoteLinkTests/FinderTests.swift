// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteRules
import RemoteTestSupport
import Testing
import dnssd
@testable import RemoteLink

/// What a helper announces, on this Mac's loopback alone: no device on the network hears it.
@MainActor private final class Announcement {
    private static let loopback = if_nametoindex("lo0")
    private let host = "remotekit-tests-\(UUID().uuidString.lowercased()).local."
    private var records: DNSServiceRef?
    private var record: DNSRecordRef?
    private var service: DNSServiceRef?

    init(_ name: String, type: String, at address: String, port: Int, id: String?) {
        DNSServiceCreateConnection(&records)
        DNSServiceSetDispatchQueue(records, .main)
        has(address)
        var text = TXTRecordRef()
        TXTRecordCreate(&text, 0, nil)
        defer { TXTRecordDeallocate(&text) }
        if let id { TXTRecordSetValue(&text, "id", UInt8(id.utf8.count), id) }
        DNSServiceRegister(
            &service, 0, Self.loopback, name, type, "local", host, UInt16(port).bigEndian, TXTRecordGetLength(&text), TXTRecordGetBytesPtr(&text), { _, _, _, _, _, _, _ in }, nil
        )
        DNSServiceSetDispatchQueue(service, .main)
    }

    private func has(_ address: String) {
        let bytes = address.split(separator: ".").compactMap { UInt8($0) }
        DNSServiceRegisterRecord(
            records, &record, DNSServiceFlags(kDNSServiceFlagsUnique), Self.loopback, host, UInt16(kDNSServiceType_A), UInt16(kDNSServiceClass_IN), 4, bytes, 120,
            { _, _, _, _, _ in }, nil
        )
    }

    /// The Mac has another address, and the helper goes on.
    func moves(to address: String) {
        DNSServiceRemoveRecord(records, record, 0)
        has(address)
    }

    func ends() {
        if let service { DNSServiceRefDeallocate(service) }
        if let records { DNSServiceRefDeallocate(records) }
        service = nil
        records = nil
    }
}

@MainActor @Suite(.serialized) struct FinderTests {
    private let type = "_rc-test-\(Int.random(in: 1_000...9_999))._tcp"
    private let clock = HandClock()
    private let id = "0123456789abcdef"

    @Test func aLookTheDeviceDoesNotAllowIsKnownFromOneThatWaitsForTheNetwork() {
        let denied = DNSServiceErrorType(kDNSServiceErr_PolicyDenied)
        #expect(Finder.refusal(.waiting(.dns(denied))) == true)
        #expect(Finder.refusal(.failed(.dns(denied))) == true)
        #expect(Finder.refusal(.ready) == false)
        #expect(Finder.refusal(.waiting(.dns(DNSServiceErrorType(kDNSServiceErr_NoSuchRecord)))) == nil)
        #expect(Finder.refusal(.waiting(.posix(.ENETDOWN))) == nil)
        #expect(Finder.refusal(.setup) == nil)
    }

    @Test func aHelperIsFoundWithItsAddressAndIsGoneWhenItGoes() async {
        let finder = Finder(clock: clock, type: type)
        var changes = 0
        finder.changed = { changes += 1 }
        finder.start()
        defer { finder.stop() }
        #expect(finder.seen.isEmpty)
        let one = Announcement("A Mac", type: type, at: "127.0.0.3", port: 4_321, id: id)
        let two = Announcement("Before it", type: type, at: "127.0.0.4", port: 4_322, id: nil)
        defer { one.ends() }
        #expect(await comes { finder.seen.count == 2 })
        #expect(finder.seen == [Sighting(name: "A Mac", host: "127.0.0.3", port: 4_321, id: id), Sighting(name: "Before it", host: "127.0.0.4", port: 4_322, id: nil)])
        #expect(changes == 2, "Each is told once.")
        two.ends()
        #expect(await comes { finder.seen.map(\.name) == ["A Mac"] })
        #expect(changes == 3)
        finder.stop()
        #expect(finder.seen.isEmpty)
        #expect(changes == 4)
    }

    /// Network.framework goes on giving the old address here, which is why the finder does not ask it.
    @Test func anotherAddressIsToldByItself() async {
        let finder = Finder(clock: clock, type: type)
        finder.start()
        defer { finder.stop() }
        let helper = Announcement("A Mac", type: type, at: "127.0.0.3", port: 4_321, id: id)
        defer { helper.ends() }
        #expect(await comes { finder.seen.first?.host == "127.0.0.3" })
        helper.moves(to: "127.0.0.2")
        #expect(await comes { finder.seen.first?.host != "127.0.0.3" }, "The new address follows, and the helper is not gone in between.")
        #expect(finder.seen == [Sighting(name: "A Mac", host: "127.0.0.2", port: 4_321, id: id)])
    }

    @Test func aNewLookKeepsWhatWasSeenWhileItFindsItAgain() async {
        let finder = Finder(clock: clock, type: type)
        finder.again()
        #expect(clock.waiting == 0, "Nothing is looked for before the start.")
        finder.start()
        defer { finder.stop() }
        let stays = Announcement("It stays", type: type, at: "127.0.0.3", port: 4_321, id: id)
        let goes = Announcement("It goes", type: type, at: "127.0.0.4", port: 4_322, id: nil)
        defer { stays.ends() }
        #expect(await comes { finder.seen.count == 2 })
        let seen = finder.seen
        finder.again()
        #expect(finder.seen == seen)
        goes.ends()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        #expect(finder.seen == seen, "Nobody's list empties while the network is asked again.")
        clock.pass(Finder.settles)
        #expect(finder.seen.map(\.name) == ["It stays"])
        // From then on one that goes is gone at once, as before.
        stays.ends()
        #expect(await comes { finder.seen.isEmpty })
    }
}
