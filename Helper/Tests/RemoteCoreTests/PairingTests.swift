// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct PairingTests {
    static let secret = String(repeating: "ab", count: 16)
    static let token = String(repeating: "cd", count: 32)
    static let date = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func whereAConnectionComesFromIsToldByItsAddress() {
        for address in ["127.0.0.1", "127.8.9.1", "::1", "::ffff:127.0.0.1"] { #expect(PeerScope.classify(address) == .thisMac, "\(address)") }
        for address in ["192.168.1.20", "10.0.0.7", "172.16.0.1", "172.31.255.254", "169.254.3.4", "fe80::1c2:3ff:fe04:506%en0", "fd12:3456:789a::1", "::ffff:192.168.1.20"] {
            #expect(PeerScope.classify(address) == .home, "\(address)")
        }
        // Anything that is not private is what a connection routed in from outside would have.
        for address in ["8.8.8.8", "172.32.0.1", "172.15.0.1", "192.169.1.1", "100.64.0.1", "2001:4860:4860::8888", "::", "", "not an address", "1.2.3", "1.2.3.4.5", "999.1.1.1"] {
            #expect(PeerScope.classify(address) == .outside, "\(address)")
        }
    }

    @Test func aPairingLastsTwoMinutesAndWorksOnce() {
        var window = PairingWindow(code: "123456", secret: Self.secret, opened: 100)
        #expect(window.isOpen(at: 100))
        #expect(window.secondsLeft(at: 100) == 120)
        #expect(window.isOpen(at: 219.9))
        #expect(!window.isOpen(at: 220))
        #expect(!{ window.accept("123456", at: 220) }())

        window = PairingWindow(code: "123456", secret: Self.secret, opened: 100)
        #expect({ window.accept("123456", at: 130) }())
        // Used: neither the code nor the secret opens it again.
        #expect(!window.isOpen(at: 131))
        #expect(!{ window.accept("123456", at: 131) }())
        #expect(!{ window.accept(Self.secret, at: 131) }())
        #expect(window.secondsLeft(at: 131) == 0)

        window = PairingWindow(code: "123456", secret: Self.secret, opened: 100)
        #expect({ window.accept(Self.secret, at: 130) }())
    }

    @Test func fiveWrongTriesEndAPairing() {
        var window = PairingWindow(code: "123456", secret: Self.secret, opened: 0)
        for attempt in 1...4 {
            #expect(!{ window.accept("000000", at: Double(attempt)) }())
            #expect(window.isOpen(at: Double(attempt)))
        }
        #expect(!{ window.accept("000000", at: 5) }())
        #expect(!window.isOpen(at: 5))
        #expect(!{ window.accept("123456", at: 6) }())
    }

    @Test func theHelperKeepsAHashOfATokenAndFindsTheHandsetByIt() throws {
        var list = HandsetList()
        let added = list.add(name: "  Living room\nremote  ", token: Self.token, at: Self.date)
        let handset = try #require(added)
        #expect(handset.name == "Living roomremote")
        #expect(handset.tokenHash == Fingerprint.sha256(Self.token))
        #expect(handset.tokenHash != Self.token)
        #expect(handset.id == String(handset.tokenHash.prefix(8)))
        #expect(list.handset(forToken: Self.token) == handset)
        #expect(list.handset(forToken: String(repeating: "ce", count: 32)) == nil)
        #expect(list.handset(forToken: "") == nil)
        // The hash is not a token.
        #expect(list.handset(forToken: handset.tokenHash) == nil)
        #expect({ list.remove(id: handset.id) }())
        #expect(!{ list.remove(id: handset.id) }())
        #expect(list.handset(forToken: Self.token) == nil)
    }

    @Test func theListOfHandsetsHasAnEnd() {
        var list = HandsetList()
        for number in 0..<HandsetList.most {
            #expect({ list.add(name: "Handset \(number)", token: String(format: "%064d", number), at: Self.date) }() != nil)
        }
        #expect({ list.add(name: "One too many", token: Self.token, at: Self.date) }() == nil)
        #expect(list.handsets.count == HandsetList.most)
    }

    @Test func whoMaySpeakDependsOnTheTokenAndOnWhereItComesFrom() throws {
        var list = HandsetList()
        let added = list.add(name: "Phone", token: Self.token, at: Self.date)
        let handset = try #require(added)
        let keeper = Gatekeeper(localToken: "local-token", handsets: list)
        #expect(keeper.admit(token: "local-token", from: .thisMac) == .thisMac)
        // The Mac's own token read off its file and used from another device is worth nothing.
        #expect(keeper.admit(token: "local-token", from: .home) == nil)
        #expect(keeper.admit(token: Self.token, from: .home) == .handset(handset))
        #expect(keeper.admit(token: Self.token, from: .thisMac) == .handset(handset))
        #expect(keeper.admit(token: Self.token, from: .outside) == nil)
        #expect(keeper.admit(token: "local-token", from: .outside) == nil)
        #expect(keeper.admit(token: "something else", from: .thisMac) == nil)
    }

    @Test func aHandsetIsPairedOnlyThroughAnOpenPairing() throws {
        var keeper = Gatekeeper(localToken: "local-token")
        // Nothing is open.
        #expect(throws: RemoteError.self) { try keeper.pair(offered: "123456", name: "x", token: Self.token, from: .home, at: 0, date: Self.date).get() }

        _ = keeper.openPairing(code: "123456", secret: Self.secret, at: 10)
        #expect(keeper.pairingIsOpen(at: 10))
        // From outside the home network the right code is refused too, and is not counted as a try.
        #expect(throws: RemoteError.self) { try keeper.pair(offered: "123456", name: "x", token: Self.token, from: .outside, at: 11, date: Self.date).get() }
        #expect(keeper.window?.wrongTries == 0)

        let handset = try keeper.pair(offered: "123456", name: "Phone", token: Self.token, from: .home, at: 12, date: Self.date).get()
        #expect(handset.name == "Phone")
        #expect(keeper.lastPaired == handset)
        #expect(!keeper.pairingIsOpen(at: 13))
        #expect(keeper.admit(token: Self.token, from: .home) == .handset(handset))

        #expect({ keeper.forget(id: handset.id) }())
        #expect(keeper.admit(token: Self.token, from: .home) == nil)
    }

    @Test func aRefusedPairingSaysTheSameWhateverWasWrong() {
        var keeper = Gatekeeper(localToken: "local-token")
        let closed = keeper.pair(offered: "123456", name: "x", token: Self.token, from: .home, at: 0, date: Self.date)
        _ = keeper.openPairing(code: "123456", secret: Self.secret, at: 10)
        let wrong = keeper.pair(offered: "654321", name: "x", token: Self.token, from: .home, at: 11, date: Self.date)
        guard case let .failure(first) = closed, case let .failure(second) = wrong else {
            Issue.record("A pairing was made that should not have been.")
            return
        }
        // A guess learns nothing from the answer: not whether a pairing is open, nor how near it was.
        #expect(first == second)
        #expect(first.code == .unauthorized)
    }

    @Test func aFullListRefusesAPairingAndSaysSo() {
        var list = HandsetList()
        for number in 0..<HandsetList.most { _ = list.add(name: "Handset \(number)", token: String(format: "%064d", number), at: Self.date) }
        var keeper = Gatekeeper(localToken: "local-token", handsets: list)
        _ = keeper.openPairing(code: "123456", secret: Self.secret, at: 0)
        guard case let .failure(error) = keeper.pair(offered: "123456", name: "x", token: Self.token, from: .home, at: 1, date: Self.date) else {
            Issue.record("A seventeenth handset was paired.")
            return
        }
        #expect(error.code == .tooManyHandsets)
    }

    @Test func aPairingLinkCarriesTheHelpersCertificateAndComesBackAsItWent() throws {
        let certificate = Fingerprint.sha256("a certificate")
        let link = PairingLink(host: "192.168.1.20", port: 47826, certificate: certificate, secret: Self.secret)
        #expect(link.text.hasPrefix("ratecue-remote://pair?"))
        #expect(PairingLink(text: link.text) == link)
        #expect(PairingLink(text: "  \(link.text)\n") == link)
        // What is not a whole link is not taken for one.
        #expect(PairingLink(text: "https://pair?host=192.168.1.20&port=47826&cert=\(certificate)&secret=\(Self.secret)") == nil)
        #expect(PairingLink(text: "ratecue-remote://pair?host=192.168.1.20&port=47826&cert=abc&secret=\(Self.secret)") == nil)
        #expect(PairingLink(text: "ratecue-remote://pair?host=192.168.1.20&port=0&cert=\(certificate)&secret=\(Self.secret)") == nil)
        #expect(PairingLink(text: "ratecue-remote://pair?host=192.168.1.20&port=47826&cert=\(certificate)&secret=short") == nil)
        #expect(PairingLink(text: "ratecue-remote://pair?port=47826&cert=\(certificate)&secret=\(Self.secret)") == nil)
        #expect(PairingLink(text: "123456") == nil)
    }

    @Test func theCheckNumberIsSixDigitsOfTheCertificate() {
        let fingerprint = Fingerprint.sha256("a certificate")
        let check = Fingerprint.checkNumber(forCertificate: fingerprint)
        #expect(PairingWindow.isCode(check))
        #expect(check == Fingerprint.checkNumber(forCertificate: fingerprint))
        #expect(check != Fingerprint.checkNumber(forCertificate: Fingerprint.sha256("another certificate")))
        #expect(Fingerprint.checkNumber(forCertificate: "000000ff" + String(repeating: "0", count: 56)) == "000255")
    }

    /// The apps' tests read the same examples: `Protocol/rules/typed-code.json`.
    @Test func theTwelveTypedDigitsNameTheHelperAsTheAppsHaveIt() throws {
        let file = FixtureTests.folder.deletingLastPathComponent().appendingPathComponent("rules/typed-code.json")
        let whole = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let examples = try #require(whole["cases"] as? [[String: Any]])
        var seen: Set<String> = []
        for one in examples {
            let of = try #require(one["of"] as? String), given = try #require(one["given"] as? [String: String])
            seen.insert(of)
            switch of {
            case "digits":
                let shown = TypedCode(code: try #require(given["code"]), certificate: try #require(given["certificate"]))
                #expect(shown.digits == one["gives"] as? String)
                #expect(shown.namesTheHelper)
                #expect(TypedCode(typed: shown.spaced) == shown, "As it is shown, it can be typed.")
            case "typed":
                let typed = TypedCode(typed: try #require(given["text"])), gives = one["gives"] as? [String: Any]
                #expect(typed?.code == gives?["code"] as? String, "\(given)")
                #expect(typed?.namesTheHelper == gives?["namesTheHelper"] as? Bool, "\(given)")
            case "fits":
                #expect(TypedCode(typed: try #require(given["text"]))?.fits(try #require(given["certificate"])) == one["gives"] as? Bool, "\(given)")
            default: Issue.record("No rule is known for \(of).")
            }
        }
        #expect(seen == ["digits", "typed", "fits"])
    }

    @Test func theTypedDigitsAreShownInGroupsOfThree() {
        #expect(TypedCode(typed: "123456399055")?.spaced == "123 456 399 055")
        #expect(TypedCode(typed: "123456")?.spaced == "123 456")
    }

    @Test func twoStringsAreComparedWholeAndEmptyOnesAreNeverTheSame() {
        #expect(Fingerprint.same("abc", "abc"))
        #expect(!Fingerprint.same("abc", "abd"))
        #expect(!Fingerprint.same("abc", "abcd"))
        #expect(!Fingerprint.same("", ""))
    }

    @Test func thePairingAndAtTheMacRequestsAreRead() throws {
        func request(_ text: String) throws -> Request { try Messages.decode(text).get().request }
        #expect(try request(#"{"type":"pair","id":1,"secret":"\#(Self.secret)","name":"Phone"}"#) == .pair(offered: Self.secret, name: "Phone"))
        #expect(try request(#"{"type":"pair","id":1,"code":"123456"}"#) == .pair(offered: "123456", name: ""))
        #expect(try request(#"{"type":"pairingOpen","id":1}"#) == .openPairing)
        #expect(try request(#"{"type":"pairingState","id":1}"#) == .pairingState)
        #expect(try request(#"{"type":"handsets","id":1}"#) == .handsets)
        #expect(try request(#"{"type":"forget","id":1,"handset":"0a1b2c3d"}"#) == .forget(handset: "0a1b2c3d"))
        for bad in [#"{"type":"pair","id":1}"#, #"{"type":"pair","id":1,"code":"12345"}"#, #"{"type":"pair","id":1,"secret":"xyz"}"#,
                    #"{"type":"forget","id":1}"#, #"{"type":"forget","id":1,"handset":"../../etc"}"#] {
            if case .success = Messages.decode(bad) { Issue.record("\(bad) was read as a request.") }
        }
        // Only these four are for the Mac alone.
        #expect(Request.openPairing.isForTheMacOnly && Request.pairingState.isForTheMacOnly && Request.handsets.isForTheMacOnly && Request.forget(handset: "0a1b2c3d").isForTheMacOnly)
        #expect(!Request.state.isForTheMacOnly && !Request.pair(offered: "123456", name: "").isForTheMacOnly && !Request.playlists.isForTheMacOnly)
    }

    @Test func thePersonAtTheMacIsToldWhatADeviceWithNoCameraTakes() throws {
        #expect(PairingWords.before(seconds: 120, hasPicture: true) == [
            "A pairing is open for 120 seconds, for one remote.", "In the app on a phone or a tablet, read this with the camera:"
        ])
        #expect(PairingWords.before(seconds: 90, hasPicture: false) == [
            "A pairing is open for 90 seconds, for one remote.", "This Mac has no address on a home network, so there is no QR code to show."
        ])
        #expect(PairingWords.after(typed: try #require(TypedCode(typed: "123456399055")), check: "000255") == [
            "Or type these digits in the app, as on a device with no camera:  123 456 399 055",
            "An app that takes only the first six then shows a check number. It must read:  000255"
        ])
    }
}
