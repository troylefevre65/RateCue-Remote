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

    /// Each look says first that it is ready, also one that is refused.
    @Test func aRefusalStandsUntilALookHasBeenReadyForAWhile() {
        let denied = NWBrowser.State.waiting(.dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied)))
        let finder = Finder(clock: clock, type: type)
        var told: [Bool] = []
        finder.changed = { told.append(finder.refused) }
        finder.heard(.ready)
        #expect(told.isEmpty)
        finder.heard(denied)
        finder.heard(.ready)
        clock.pass(Finder.believes - 1)
        #expect(finder.refused)
        finder.heard(denied)
        clock.pass(2 * Finder.believes)
        #expect(finder.refused, "The next look was refused as well, and the words on the screen stood still.")
        #expect(told == [true])
        finder.heard(.ready)
        clock.pass(Finder.believes)
        #expect(!finder.refused)
        #expect(told == [true, false])
    }

    /// One that goes on asks the network ever more seldom, and one begun before the person has answered the system's question may be no good.
    @Test func aLookThatShowsNothingIsFollowedByAnother() {
        let finder = Finder(clock: clock, type: type)
        var told = 0
        finder.changed = { told += 1 }
        finder.start()
        #expect(finder.looks == 1)
        clock.pass(2_999)
        #expect(finder.looks == 1)
        for (wait, looks) in [(1, 2), (5_999, 2), (1, 3), (12_000, 4), (24_000, 5), (48_000, 6), (47_999, 6), (1, 7)] {
            #expect(finder.late == (looks > 2 && wait != 1 || looks > 3))
            clock.pass(wait)
            #expect(finder.looks == looks)
        }
        #expect(finder.late)
        #expect(told == 1, "That nothing came is told once.")
        // Asked to look from the beginning, it is as quick as at the start.
        finder.again()
        #expect(finder.looks == 8)
        clock.pass(3_000)
        #expect(finder.looks == 9)
        finder.stop()
        #expect(!finder.late)
        clock.pass(100_000)
        #expect(finder.looks == 9)
        finder.start()
        clock.pass(3_000)
        #expect(finder.looks == 11)
        finder.stop()
    }

    @Test func aHelperThatIsSeenEndsThat() async {
        let finder = Finder(clock: clock, type: type)
        finder.heard(.waiting(.dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied))))
        finder.start()
        defer { finder.stop() }
        clock.pass(9_000)
        #expect(finder.late)
        #expect(finder.looks == 3)
        let helper = Announcement("A Mac", type: type, at: "127.0.0.3", port: 4_321, id: id)
        defer { helper.ends() }
        #expect(await comes { finder.seen.count == 1 })
        #expect(!finder.late)
        #expect(!finder.refused, "What shows a helper is not refused.")
        clock.pass(200_000)
        #expect(finder.looks == 3)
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
