// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// Where the releases are published, answered from fixed values and counting what it is asked. No
/// test asks GitHub.
final class FakeReleases: ReleaseLooking, @unchecked Sendable {
    static let published = [
        PublishedRelease(tag: "helper-0.3.4-bbbbbbb", title: "Helper 0.3.4 (build 220)", published: Date(timeIntervalSince1970: 1_798_221_600)),
        PublishedRelease(tag: "helper-0.3.3-34e1f07", title: "Helper 0.3.3 (build 210)", published: Date(timeIntervalSince1970: 1_798_149_991))
    ]

    private let lock = NSLock()
    private var gives: Result<[PublishedRelease], UpdatesFailure> = .success(FakeReleases.published)
    private var asked = 0

    /// How many times the list of releases was asked for.
    var timesAsked: Int {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    func set(gives: Result<[PublishedRelease], UpdatesFailure>) {
        lock.lock()
        self.gives = gives
        lock.unlock()
    }

    func releases() throws -> [PublishedRelease] {
        lock.lock()
        asked += 1
        let gives = self.gives
        lock.unlock()
        return try gives.get()
    }
}

@Suite struct UpdatesHelperTests {
    private func refusal(_ body: () throws -> Void) -> (code: String, message: String, fields: [String: Any])? {
        do {
            try body()
            return nil
        } catch let RemoteClient.Failure.refused(code, message, fields) {
            return (code, message, fields)
        } catch {
            return ("\(error)", "", [:])
        }
    }

    private func updates(_ reply: [String: Any]) throws -> [String: Any] {
        try #require(reply["updates"] as? [String: Any])
    }

    /// A paired handset, connected and having said hello.
    private func phone(_ releases: FakeReleases) throws -> (rig: Rig, phone: RemoteClient) {
        var list = HandsetList()
        let token = String(repeating: "ab", count: 32)
        let added = list.add(name: "Phone", token: token, at: Date())
        _ = try #require(added)
        let rig = try Rig(handsets: list, releases: releases, installed: InstalledHelper(version: "0.3.3", build: 210, commit: "34e1f07"))
        let phone = rig.connection()
        try phone.hello(token: token)
        return (rig, phone)
    }

    @Test func aHandsetIsToldTheNewestHelperAndTheReleasesAreAskedForOnce() throws {
        let releases = FakeReleases()
        let (rig, phone) = try phone(releases)
        defer { rig.stop() }
        defer { phone.close() }
        var written: [String] = []
        rig.serverQueue.sync { rig.server.log = { written.append($0) } }
        let found = try updates(try phone.request(["type": "updates"]))
        let helper = try #require(found["helper"] as? [String: Any])
        #expect(helper["version"] as? String == "0.3.3")
        #expect(helper["build"] as? Int == 210)
        #expect(helper["commit"] as? String == "34e1f07")
        #expect(helper["newer"] as? Bool == true)
        let newest = try #require(helper["newest"] as? [String: Any])
        #expect(newest["version"] as? String == "0.3.4")
        #expect(newest["build"] as? Int == 220)
        #expect(newest["commit"] as? String == "bbbbbbb")
        #expect(newest["published"] is String)
        // No app is released, and the answer says when it was looked for.
        #expect((found["app"] as? [String: Any])?.isEmpty == true)
        #expect(found["lookedAt"] is String)
        // Asked again, by this handset and by the Mac, what was found answers: nothing is asked.
        _ = try phone.request(["type": "updates"])
        let mac = try rig.client()
        defer { mac.close() }
        #expect(try updates(try mac.request(["type": "updates"]))["lookedAt"] as? String == found["lookedAt"] as? String)
        #expect(releases.timesAsked == 1)
        // The log has it once, with versions and nothing else.
        let lines = rig.serverQueue.sync { written }.filter { $0.contains("releases") }
        #expect(lines == ["The releases were looked at: the newest helper is 0.3.4, which is newer than this one, and no app is released."])
    }

    @Test func aRequestToLookNowAsksAgainOnlyAfterItsTime() throws {
        let releases = FakeReleases()
        let rig = try Rig(releases: releases, updatesFreshAfter: 0.4)
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        _ = try mac.request(["type": "updates"])
        // At once, what was found a moment ago answers.
        _ = try mac.request(["type": "updates", "fresh": true])
        #expect(releases.timesAsked == 1)
        Thread.sleep(forTimeInterval: 0.5)
        // Without `fresh` it still does, for a day.
        _ = try mac.request(["type": "updates"])
        #expect(releases.timesAsked == 1)
        _ = try mac.request(["type": "updates", "fresh": true])
        #expect(releases.timesAsked == 2)
    }

    @Test func turnedOffAtTheMacNothingIsAskedAndAHandsetCannotTurnItOn() throws {
        let releases = FakeReleases()
        let (rig, phone) = try phone(releases)
        defer { rig.stop() }
        defer { phone.close() }
        let mac = try rig.client()
        defer { mac.close() }
        // It is on until it is turned off at the Mac.
        #expect(try mac.request(["type": "updatesSwitch"])["on"] as? Bool == true)
        _ = try phone.request(["type": "updates"])
        #expect(releases.timesAsked == 1)
        #expect(try mac.request(["type": "updatesSwitch", "on": false])["on"] as? Bool == false)
        #expect(!rig.updatesSwitch.isOn)
        let off = refusal { try phone.request(["type": "updates"]) }
        #expect(off?.code == "updatesOff")
        #expect(off?.message == "The check for updates is turned off at the Mac.")
        #expect(refusal { try phone.request(["type": "updates", "fresh": true]) }?.code == "updatesOff")
        #expect(releases.timesAsked == 1)
        // The switch is the Mac's: a handset neither turns it nor reads it.
        #expect(refusal { try phone.request(["type": "updatesSwitch", "on": true]) }?.code == "unauthorized")
        #expect(refusal { try phone.request(["type": "updatesSwitch"]) }?.code == "unauthorized")
        #expect(!rig.updatesSwitch.isOn)
        // Turned on again, the releases are looked at afresh: what was found before was let go.
        #expect(try mac.request(["type": "updatesSwitch", "on": true])["on"] as? Bool == true)
        _ = try phone.request(["type": "updates"])
        #expect(releases.timesAsked == 2)
    }

    @Test func whenThePlaceDoesNotAnswerAHandsetIsToldInWordsAndItIsNotAskedAgainAtOnce() throws {
        let releases = FakeReleases()
        releases.set(gives: .failure(.noAnswer("the stand-in is set not to answer")))
        let rig = try Rig(releases: releases, updatesNotAskedAgainFor: 0.4)
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        let none = refusal { try mac.request(["type": "updates"]) }
        #expect(none?.code == "updatesUnavailable")
        #expect(none?.message == "The place the releases are published did not answer.")
        // A handset that asks again at once is told the same, and the place is left alone.
        #expect(refusal { try mac.request(["type": "updates", "fresh": true]) }?.code == "updatesUnavailable")
        #expect(releases.timesAsked == 1)
        // It answers again, and after the wait the next asking has the releases.
        releases.set(gives: .success(FakeReleases.published))
        Thread.sleep(forTimeInterval: 0.5)
        #expect(try updates(try mac.request(["type": "updates"]))["helper"] != nil)
        #expect(releases.timesAsked == 2)
    }

    @Test func aPlaceAskedTooOftenIsLeftAloneForAsLongAsItSays() throws {
        let releases = FakeReleases()
        releases.set(gives: .failure(.limited(retryAfter: 900)))
        let rig = try Rig(releases: releases, updatesNotAskedAgainFor: 0.1)
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        let limited = refusal { try mac.request(["type": "updates"]) }
        #expect(limited?.code == "updatesUnavailable")
        #expect(limited?.fields["retryAfter"] as? Int == 900)
        Thread.sleep(forTimeInterval: 0.3)
        #expect(refusal { try mac.request(["type": "updates", "fresh": true]) }?.code == "updatesUnavailable")
        #expect(releases.timesAsked == 1)
    }

    @Test func aHelperWithNoWayToTheReleasesSaysSoAndAnAnswerThatIsNoListIsSaidToBeNone() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        #expect(refusal { try mac.request(["type": "updates"]) }?.message == "This helper was started with no way to look for releases.")
        let releases = FakeReleases()
        releases.set(gives: .failure(.unreadable))
        let other = try Rig(releases: releases)
        defer { other.stop() }
        let client = try other.client()
        defer { client.close() }
        #expect(refusal { try client.request(["type": "updates"]) }?.message == "The list of releases came in a form the helper could not read.")
        #expect(refusal { try client.request(["type": "updates", "fresh": "now"]) }?.code == "badRequest")
    }
}
