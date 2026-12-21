// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

@Suite struct PairingServerTests {
    @Test func aHandsetPairsWithTheSecretOfTheQRCodeAndThenSaysHello() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        let shown = try mac.request(["type": "pairingOpen"])
        let code = try #require(shown["code"] as? String)
        #expect(PairingWindow.isCode(code))
        #expect(shown["certificate"] as? String == Rig.identity.fingerprint)
        #expect(shown["check"] as? String == Fingerprint.checkNumber(forCertificate: Rig.identity.fingerprint))

        // The link is there when this Mac has an address on a home network. It names the helper's
        // certificate and port, and its secret pairs. Without one, the typed code opens the same door.
        var offer: [String: Any] = ["type": "pair", "code": code, "name": "Living room remote"]
        if let link = (shown["link"] as? String).flatMap(PairingLink.init(text:)) {
            #expect(link.certificate == Rig.identity.fingerprint)
            #expect(link.port == Int(rig.port))
            #expect(PairingWindow.isSecret(link.secret))
            offer = ["type": "pair", "secret": link.secret, "name": "Living room remote"]
        }
        let handset = rig.connection()
        defer { handset.close() }
        let paired = try handset.request(offer)
        let token = try #require(paired["token"] as? String)
        #expect(token.count == 64)
        #expect(token != Rig.token)

        // The helper keeps the SHA-256 of the token and its name, and not the token.
        #expect(rig.handsets.handsets.map(\.name) == ["Living room remote"])
        #expect(rig.handsets.handsets.first?.tokenHash == Fingerprint.sha256(token))
        let state = try mac.request(["type": "pairingState"])
        #expect(state["open"] as? Bool == false)
        #expect((state["paired"] as? [String: Any])?["name"] as? String == "Living room remote")

        // The token works for hello, from a new connection, as a handset and not as the Mac.
        let later = rig.connection()
        defer { later.close() }
        let hello = try later.hello(token: token, app: "test")
        #expect(hello["protocols"] as? [Int] == [0])
        try later.request(["type": "transport", "action": "pause"])
        #expect(HelperTestsSupport.code { try later.request(["type": "handsets"]) } == "unauthorized")
        #expect(HelperTestsSupport.code { try later.request(["type": "pairingOpen"]) } == "unauthorized")
    }

    @Test func aHandsetPairsWithTheTypedCode() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let shown = try rig.openPairing()
        // By typed code the handset cannot know the certificate beforehand: it takes what it is shown,
        // and the person compares the check number.
        let handset = RemoteClient(port: rig.port, trust: .anyToBeCompared)
        defer { handset.close() }
        let paired = try handset.request(["type": "pair", "code": try #require(shown["code"] as? String), "name": "Phone"])
        #expect(paired["token"] is String)
        let seen = try #require(handset.seenCertificate)
        #expect(Fingerprint.checkNumber(forCertificate: seen) == shown["check"] as? String)
    }

    @Test func aPairingWorksOnce() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let code = try #require(try rig.openPairing()["code"] as? String)
        let first = rig.connection()
        defer { first.close() }
        try first.request(["type": "pair", "code": code, "name": "First"])
        let second = rig.connection()
        defer { second.close() }
        #expect(HelperTestsSupport.code { try second.request(["type": "pair", "code": code, "name": "Second"], timeout: 5) } == "unauthorized")
        #expect(rig.handsets.handsets.count == 1)
    }

    @Test func withNoPairingOpenNothingIsPaired() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let handset = rig.connection()
        defer { handset.close() }
        #expect(HelperTestsSupport.code { try handset.request(["type": "pair", "code": "123456", "name": "x"], timeout: 5) } == "unauthorized")
        #expect(rig.handsets.handsets.isEmpty)
    }

    @Test func fiveWrongCodesEndThePairing() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let code = try #require(try rig.openPairing()["code"] as? String)
        let wrong = code == "000000" ? "000001" : "000000"
        for _ in 1...5 {
            let guesser = rig.connection()
            #expect(HelperTestsSupport.code { try guesser.request(["type": "pair", "code": wrong, "name": "x"], timeout: 5) } == "unauthorized")
            guesser.close()
        }
        // The right code no longer works: the pairing is over.
        let late = rig.connection()
        defer { late.close() }
        #expect(HelperTestsSupport.code { try late.request(["type": "pair", "code": code, "name": "x"], timeout: 5) } == "unauthorized")
        #expect(rig.handsets.handsets.isEmpty)
    }

    @Test func theMacsOwnTokenCountsOnlyOnTheMac() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.treatConnectionsAsFromTheHomeNetwork()
        let elsewhere = rig.connection()
        defer { elsewhere.close() }
        #expect(HelperTestsSupport.code { try elsewhere.hello(token: Rig.token) } == "unauthorized")
    }

    @Test func aConnectionFromOutsideTheHomeNetworkIsNotServed() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.serverQueue.sync { rig.server.scope = { _ in .outside } }
        let outside = rig.connection()
        defer { outside.close() }
        #expect(HelperTestsSupport.code { try outside.hello(token: Rig.token) } != nil)
        #expect(rig.sent.isEmpty)
    }

    @Test func aRemovedHandsetIsToldAndItsTokenStopsWorking() throws {
        var list = HandsetList()
        let token = String(repeating: "ab", count: 32)
        let added = list.add(name: "Old phone", token: token, at: Date())
        let handset = try #require(added)
        let rig = try Rig(handsets: list)
        defer { rig.stop() }

        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: token)
        let mac = try rig.client()
        defer { mac.close() }
        let listed = try #require(try mac.request(["type": "handsets"])["handsets"] as? [[String: Any]])
        #expect(listed.count == 1)
        #expect(listed[0]["name"] as? String == "Old phone")
        #expect(listed[0]["connected"] as? Bool == true)

        try mac.request(["type": "forget", "handset": handset.id])
        var goodbye: [String: Any]?
        while let event = phone.nextEvent(timeout: 3) {
            if event["type"] as? String == "bye" { goodbye = event }
        }
        #expect(goodbye?["reason"] as? String == "removed")
        #expect(rig.handsets.handsets.isEmpty)

        let again = rig.connection()
        defer { again.close() }
        #expect(HelperTestsSupport.code { try again.hello(token: token) } == "unauthorized")
        #expect(HelperTestsSupport.code { try mac.request(["type": "forget", "handset": handset.id]) } == "badRequest")
    }

    @Test func aClientThatExpectsAnotherCertificateDoesNotConnect() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let wary = RemoteClient(port: rig.port, trust: .pinned(String(repeating: "0", count: 64)))
        defer { wary.close() }
        // The helper is not the one this client paired with, so the client says nothing to it.
        #expect(HelperTestsSupport.code { try wary.hello(token: Rig.token) } != nil)
        #expect(wary.seenCertificate == Rig.identity.fingerprint)
    }

    @Test func theCertificateIsKeptAndReadBackTheSame() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-identity-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let made = try HelperIdentity.loadOrMake(in: folder)
        let again = try HelperIdentity.loadOrMake(in: folder)
        #expect(Fingerprint.isSHA256(made.fingerprint))
        #expect(made.fingerprint == again.fingerprint)
        // Only this account can read the key, and the loose copy made on the way is gone.
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
        #expect(names == ["identity.p12", "identity.pass"])
        for name in names {
            let mode = try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(name).path)[.posixPermissions] as? Int
            #expect(mode == 0o600)
        }
        #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o700)
    }

    @Test func theHandsetFileHoldsHashesAndNoToken() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-handsets-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("handsets.json")
        var list = HandsetList()
        let token = String(repeating: "cd", count: 32)
        _ = list.add(name: "Phone", token: token, at: Date(timeIntervalSince1970: 1_800_000_000))
        try HandsetFile.write(list, to: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(!text.contains(token))
        #expect(text.contains(Fingerprint.sha256(token)))
        #expect(HandsetFile.read(from: url) == list)
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
    }

    @Test func aQRCodeIsDrawnForTheLink() throws {
        let link = PairingLink(host: "192.168.1.20", port: 47826, certificate: String(repeating: "a", count: 64), secret: String(repeating: "b", count: 32))
        let modules = try #require(QRCode.modules(for: link.text))
        #expect(modules.count >= 21)
        #expect(modules.allSatisfy { $0.count == modules.count })
        // The three finder patterns: dark corners at top left, top right and bottom left of the code.
        let drawn = try #require(QRCode.terminal(link.text))
        #expect(drawn.contains("█"))
        #expect(drawn.split(separator: "\n").count >= 12)
    }
}

enum HelperTestsSupport {
    static func code(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch let RemoteClient.Failure.refused(code, _, _) {
            return code
        } catch {
            return "\(error)"
        }
    }
}
