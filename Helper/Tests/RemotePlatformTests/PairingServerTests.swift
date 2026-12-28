// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore
@testable import RemotePlatform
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

    @Test func anAppThatTakesTheTwelveDigitsKnowsTheHelperByThem() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let shown = try rig.openPairing()
        let digits = try #require(shown["digits"] as? String)
        #expect(digits.count == 12)
        #expect(digits.hasPrefix(try #require(shown["code"] as? String)))
        let typed = try #require(TypedCode(typed: digits))
        let app = RemoteClient(port: rig.port, trust: .named(typed))
        defer { app.close() }
        #expect(try app.request(["type": "pair", "code": typed.code, "name": "Television"])["token"] is String)
        #expect(rig.handsets.handsets.map(\.name) == ["Television"])
    }

    /// Here the digits are another Mac's, and this helper is the one that answers in its place.
    @Test func whatTheTwelveDigitsDoNotNameIsSentNothing() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let mac = try rig.client()
        defer { mac.close() }
        let shown = try mac.request(["type": "pairingOpen"])
        let code = try #require(shown["code"] as? String)
        for _ in 0...PairingWindow.mostWrongTries {
            let app = RemoteClient(port: rig.port, trust: .named(TypedCode(code: code, certificate: Fingerprint.sha256("another helper"))))
            #expect(throws: RemoteClient.Failure.self) { try app.request(["type": "pair", "code": code, "name": "Television"], timeout: 5) }
            #expect(app.seenCertificate == Rig.identity.fingerprint)
            app.close()
        }
        // The right code went to nobody: no wrong try was counted, and nothing was paired.
        #expect(try mac.request(["type": "pairingState"])["open"] as? Bool == true)
        #expect(rig.handsets.handsets.isEmpty)
    }

    @Test func aHandsetPairsWithTheFirstSixDigitsAlone() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let shown = try rig.openPairing()
        // By these the handset cannot know the certificate beforehand: it takes what it is shown,
        // and the person compares the check number. So did every app before the twelve digits.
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

    /// A helper whose list of remotes is kept in a file, on a disk that can be full.
    private final class Kept {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-kept-\(UUID().uuidString)")
        var url: URL { folder.appendingPathComponent("handsets.json") }
        private var isFull = false
        private var rigs: [Rig] = []
        static let token = String(repeating: "ab", count: 32)

        init() throws {
            var list = HandsetList()
            _ = list.add(name: "Old phone", token: Self.token, at: Date(timeIntervalSince1970: 1_800_000_000))
            try HandsetFile.write(list, to: url)
        }

        deinit {
            rigs.forEach { $0.stop() }
            try? FileManager.default.removeItem(at: folder)
        }

        /// A helper that starts with what the file has.
        func start() throws -> Rig {
            let rig = try Rig()
            rigs.append(rig)
            rig.serverQueue.sync {
                rig.server.goByTheHandsets(in: url)
                let write = rig.server.keepHandsets
                rig.server.keepHandsets = { [unowned self] list in
                    if isFull { throw CocoaError(.fileWriteOutOfSpace) }
                    try write(list)
                }
            }
            return rig
        }

        func fill(_ full: Bool, of rig: Rig) { rig.serverQueue.sync { isFull = full } }

        /// As after a folder was put back from a backup under another account.
        func letTheFileBeRead(_ may: Bool) throws {
            try FileManager.default.setAttributes([.posixPermissions: may ? 0o600 : 0o000], ofItemAtPath: url.path)
        }

        /// Whether a helper that is started now lets this token in.
        func aNewStartKnows(_ token: String) throws -> Bool {
            let remote = try start().connection()
            defer { remote.close() }
            return HelperTestsSupport.code { try remote.hello(token: token) } == nil
        }
    }

    private func names(_ mac: RemoteClient) throws -> [String] {
        (try mac.request(["type": "handsets"])["handsets"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
    }

    @Test func aPairingThatCannotBeKeptIsRefusedAndNothingIsChanged() throws {
        let kept = try Kept()
        let rig = try kept.start()
        let mac = try rig.client()
        defer { mac.close() }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        kept.fill(true, of: rig)
        let code = try #require(try mac.request(["type": "pairingOpen"])["code"] as? String)
        let pairing: [String: Any] = ["type": "pair", "code": code, "name": "New phone"]
        let words = "The helper could not write its list of remotes on the Mac. No remote was paired."
        let first = rig.connection()
        defer { first.close() }
        #expect(HelperTests().words { try first.request(pairing) } == words)
        // Whoever opened the pairing is told as well, and it is over.
        let state = try mac.request(["type": "pairingState"])
        #expect(state["open"] as? Bool == false)
        #expect(state["paired"] == nil)
        #expect(state["problem"] as? String == words)
        #expect(rig.serverQueue.sync { log }.contains { $0.hasPrefix("The list of remotes could not be kept, and stays as it was: ") })
        let second = rig.connection()
        defer { second.close() }
        #expect(HelperTestsSupport.code { try second.request(pairing) } == "unauthorized")
        // The helper knows whom the file knows.
        #expect(try names(mac) == ["Old phone"])
        #expect(HandsetFile.look(at: kept.url)?.handsets.map(\.name) == ["Old phone"])

        // With room on the disk, the next pairing makes a remote that a new start knows too.
        kept.fill(false, of: rig)
        let another = try #require(try mac.request(["type": "pairingOpen"])["code"] as? String)
        #expect(try mac.request(["type": "pairingState"])["problem"] == nil)
        let third = rig.connection()
        defer { third.close() }
        let token = try #require(try third.request(["type": "pair", "code": another, "name": "New phone"])["token"] as? String)
        #expect(try names(mac) == ["Old phone", "New phone"])
        #expect(try kept.aNewStartKnows(token))
    }

    @Test func aRemovalThatCannotBeKeptIsRefusedAndTheRemoteStaysPaired() throws {
        let kept = try Kept()
        let rig = try kept.start()
        let mac = try rig.client()
        defer { mac.close() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Kept.token)
        let id = try #require((try mac.request(["type": "handsets"])["handsets"] as? [[String: Any]])?.first?["id"] as? String)
        kept.fill(true, of: rig)
        #expect(HelperTests().words { try mac.request(["type": "forget", "handset": id]) }
            == "The helper could not write its list of remotes on the Mac. The remote is still paired, and its token still works.")
        // That is so, now and after a new start: it is served, and may come again.
        #expect(HelperTestsSupport.code { try phone.request(["type": "state"]) } == nil)
        #expect(try names(mac) == ["Old phone"])
        #expect(try kept.aNewStartKnows(Kept.token))

        kept.fill(false, of: rig)
        #expect(HelperTestsSupport.code { try mac.request(["type": "forget", "handset": id]) } == nil)
        #expect(try names(mac) == [])
        #expect(try !kept.aNewStartKnows(Kept.token))
    }

    /// An app that is answered `unauthorized` says that its remote was removed at the Mac, and asks no more.
    @Test func whileTheListCannotBeReadARemoteIsToldSoAndNothingIsWrittenOverIt() throws {
        let kept = try Kept()
        try kept.letTheFileBeRead(false)
        let rig = try kept.start()
        let mac = try rig.client()
        defer { mac.close() }
        for token in [Kept.token, String(repeating: "cd", count: 32)] {
            let remote = rig.connection()
            defer { remote.close() }
            #expect(HelperTests().words { try remote.hello(token: token) }
                == "The helper cannot read its list of remotes on the Mac. It lets none in until it can, and tries each time one asks.")
            let again = rig.connection()
            defer { again.close() }
            #expect(HelperTestsSupport.code { try again.hello(token: token) } == "handsetsUnavailable")
        }
        // The Mac's own commands go on. What needs the list says so, and no pairing is opened.
        #expect(HelperTestsSupport.code { try mac.request(["type": "state"]) } == nil)
        for asked in [["type": "pairingOpen"], ["type": "handsets"], ["type": "forget", "handset": "00000000"]] {
            #expect(HelperTestsSupport.code { try mac.request(asked) } == "handsetsUnavailable")
        }
        #expect(try mac.request(["type": "pairingState"])["open"] as? Bool == false)
        #expect(rig.serverQueue.sync { rig.server.remotesPaired } == nil)
        try kept.letTheFileBeRead(true)
        #expect(HandsetFile.look(at: kept.url)?.handsets.map(\.name) == ["Old phone"])
    }

    /// A file that could not be read when the helper started, and is damaged when it can be. The log says that, and where it went.
    @Test func aListThatIsDamagedWhenItCanBeReadIsSaidInTheLog() throws {
        let kept = try Kept()
        try kept.letTheFileBeRead(false)
        let rig = try kept.start()
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let mac = try rig.client()
        defer { mac.close() }
        #expect(HelperTestsSupport.code { try mac.request(["type": "handsets"]) } == "handsetsUnavailable")
        try kept.letTheFileBeRead(true)
        try Data("no list".utf8).write(to: kept.url)
        #expect(try names(mac) == [])
        let said = rig.serverQueue.sync { log }
        #expect(said.filter {
            $0.hasPrefix("The list of remotes is damaged. It was kept as handsets.unreadable-") && $0.hasSuffix(".json, and every remote has to pair again.")
        }.count == 1, "\(said)")
        #expect(!said.contains { $0.hasPrefix("The list of remotes could be read now.") })
        // The file is aside, and the remote that was on it is let in no longer.
        #expect(try FileManager.default.contentsOfDirectory(atPath: kept.folder.path).contains { $0.hasPrefix("handsets.unreadable-") })
        let remote = rig.connection()
        defer { remote.close() }
        #expect(HelperTestsSupport.code { try remote.hello(token: Kept.token) } == "unauthorized")
    }

    /// A file that can be read now, is damaged, and cannot be moved aside: the new reason is in the log once, however often it is asked for.
    @Test func aNewReasonForAListThatCannotBeReadIsSaidOnce() throws {
        let kept = try Kept()
        try kept.letTheFileBeRead(false)
        let rig = try kept.start()
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        let mac = try rig.client()
        defer { mac.close() }
        try kept.letTheFileBeRead(true)
        try Data("no list".utf8).write(to: kept.url)
        // Nothing can be moved in a folder that takes no change.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: kept.folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: kept.folder.path) }
        for asking in 1...3 {
            #expect(HelperTestsSupport.code { try mac.request(["type": "handsets"]) } == "handsetsUnavailable")
            // The system's words name the file it could not make, by the second: so the next second is waited for once.
            if asking == 1 { Thread.sleep(forTimeInterval: 1.05) }
        }
        let said = rig.serverQueue.sync { log }
        #expect(said.filter { $0.hasPrefix("The list of remotes is damaged, and could not be moved aside: ") }.count == 1, "\(said)")
        // The file is where it was.
        #expect(FileManager.default.fileExists(atPath: kept.url.path))
    }

    /// Whoever asks first once it can be read.
    @Test(arguments: ["hello", "pairingOpen", "handsets", "forget"]) func aListThatCanBeReadAgainIsReadAtTheNextAsking(first: String) throws {
        let kept = try Kept()
        try kept.letTheFileBeRead(false)
        let rig = try kept.start()
        let mac = try rig.client()
        defer { mac.close() }
        #expect(HelperTestsSupport.code { try mac.request(["type": "handsets"]) } == "handsetsUnavailable")
        try kept.letTheFileBeRead(true)
        var names = ["Old phone"]
        switch first {
        case "pairingOpen":
            // One more is added to those there were.
            let code = try #require(try mac.request(["type": "pairingOpen"])["code"] as? String)
            let remote = rig.connection()
            defer { remote.close() }
            try remote.request(["type": "pair", "code": code, "name": "New phone"])
            names.append("New phone")
        case "forget":
            #expect(HelperTestsSupport.code { try mac.request(["type": "forget", "handset": "00000000"]) } == "badRequest")
        default: break
        }
        if first != "handsets" {
            let remote = rig.connection()
            defer { remote.close() }
            #expect(HelperTestsSupport.code { try remote.hello(token: Kept.token) } == nil)
        }
        #expect(try self.names(mac) == names)
        #expect(HandsetFile.look(at: kept.url)?.handsets.map(\.name) == names)
        #expect(rig.serverQueue.sync { rig.server.remotesPaired } == names.count)
        // It is known now. A remote that is not on it is refused as ever.
        try kept.letTheFileBeRead(false)
        let stranger = rig.connection()
        defer { stranger.close() }
        #expect(HelperTestsSupport.code { try stranger.hello(token: String(repeating: "cd", count: 32)) } == "unauthorized")
        try kept.letTheFileBeRead(true)
    }

    /// The pairings in a damaged list are lost, and the remotes do have to pair again.
    @Test func aDamagedListIsKeptAsideAndTheRemotesPairAgain() throws {
        let kept = try Kept()
        try Data("{ this is not the list".utf8).write(to: kept.url)
        let rig = try kept.start()
        let mac = try rig.client()
        defer { mac.close() }
        let phone = rig.connection()
        defer { phone.close() }
        #expect(HelperTestsSupport.code { try phone.hello(token: Kept.token) } == "unauthorized")
        let code = try #require(try mac.request(["type": "pairingOpen"])["code"] as? String)
        let again = rig.connection()
        defer { again.close() }
        try again.request(["type": "pair", "code": code, "name": "Old phone"])
        #expect(try names(mac) == ["Old phone"])
        let files = try FileManager.default.contentsOfDirectory(atPath: kept.folder.path).sorted()
        #expect(files.count == 2 && files[0] == "handsets.json" && files[1].hasPrefix("handsets.unreadable-"))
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

    /// Writes a P-256 key whose number begins with a zero byte, as one key in 256 does. macOS's own
    /// `openssl` packs it a byte short, and macOS's import then finds nothing in the archive. The
    /// number is made up, and is a key to nothing.
    private static func writeAKeyThatBeginsWithZero(to path: String) throws {
        let curve = Data([0xA0, 0x0A, 0x06, 0x08, 0x2A, 0x86, 0x48, 0xCE, 0x3D, 0x03, 0x01, 0x07])
        let body = Data([0x02, 0x01, 0x01, 0x04, 32, 0]) + Data(1...31) + curve
        let raw = URL(fileURLWithPath: path + ".der")
        try (Data([0x30, UInt8(body.count)]) + body).write(to: raw)
        defer { try? FileManager.default.removeItem(at: raw) }
        try HelperIdentity.openssl(["ec", "-inform", "DER", "-in", raw.path, "-out", path])
    }

    /// A folder of its own for a certificate, with the two files a helper keeps there.
    private final class Folder {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-identity-\(UUID().uuidString)")
        var archive: URL { url.appendingPathComponent("identity.p12") }
        var passphrase: URL { url.appendingPathComponent("identity.pass") }
        var names: [String] { ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted() }

        init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        deinit { try? FileManager.default.removeItem(at: url) }
    }

    @Test func aCertificateMacOSCannotUseIsNotKeptAndAnotherIsMade() throws {
        let folder = try Folder()
        var keys = 0
        try HelperIdentity.make(archive: folder.archive, passphrase: folder.passphrase) { path in
            keys += 1
            guard keys > 2 else { return try Self.writeAKeyThatBeginsWithZero(to: path) }
            try HelperIdentity.openssl(["ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", path])
        }
        // Three, and one more whenever the key that openssl makes begins with a zero byte as well.
        #expect(keys >= 3)
        #expect(Fingerprint.isSHA256(try HelperIdentity.load(archive: folder.archive, passphrase: folder.passphrase).fingerprint))
        #expect(folder.names == ["identity.p12", "identity.pass"])

        // When none can be used that is said, and what was there stays as it was.
        let before = try Data(contentsOf: folder.archive)
        #expect(throws: HelperIdentity.Failure.self) {
            try HelperIdentity.make(archive: folder.archive, passphrase: folder.passphrase, newKey: Self.writeAKeyThatBeginsWithZero(to:))
        }
        #expect(try Data(contentsOf: folder.archive) == before)
        #expect(folder.names == ["identity.p12", "identity.pass"])
    }

    /// A helper up to 0.3.9 kept such a certificate, and could never start with it.
    @Test func aCertificateMacOSCannotUseThatAnEarlierHelperLeftIsMadeAnew() throws {
        let folder = try Folder()
        let (key, certificate) = (folder.url.appendingPathComponent("key.pem"), folder.url.appendingPathComponent("certificate.pem"))
        try Data("a passphrase of the test's".utf8).write(to: folder.passphrase)
        try Self.writeAKeyThatBeginsWithZero(to: key.path)
        try HelperIdentity.openssl(["req", "-x509", "-new", "-key", key.path, "-sha256", "-days", "30", "-subj", "/CN=A test", "-out", certificate.path])
        try HelperIdentity.openssl([
            "pkcs12", "-export", "-inkey", key.path, "-in", certificate.path, "-name", "A test", "-out", folder.archive.path,
            "-passout", "file:\(folder.passphrase.path)"
        ])
        for loose in [key, certificate] { try FileManager.default.removeItem(at: loose) }
        // So it is with macOS and its openssl as they are. Once one of the two is mended this is what says so.
        #expect { try HelperIdentity.load(archive: folder.archive, passphrase: folder.passphrase) } throws: { error in
            if case HelperIdentity.Failure.holdsNothing = error { true } else { false }
        }

        var said: [String] = []
        let made = try HelperIdentity.loadOrMake(in: folder.url, log: { said.append($0) })
        #expect(Fingerprint.isSHA256(made.fingerprint))
        #expect(said.count == 1)
        // It is kept from then on, and nothing more is said.
        #expect(try HelperIdentity.loadOrMake(in: folder.url, log: { said.append($0) }).fingerprint == made.fingerprint)
        #expect(said.count == 1)
        #expect(folder.names == ["identity.p12", "identity.pass"])
    }

    /// Every handset knows the helper by its certificate, so one is never replaced for a reason that
    /// may pass, or that somebody can mend.
    @Test func aCertificateThatCannotBeReadForAnotherReasonIsLeftAsItIs() throws {
        let folder = try Folder()
        let made = try HelperIdentity.loadOrMake(in: folder.url)
        let (archive, passphrase) = (try Data(contentsOf: folder.archive), try Data(contentsOf: folder.passphrase))
        func isLeftAlone() -> Bool {
            var said = 0
            do {
                _ = try HelperIdentity.loadOrMake(in: folder.url, log: { _ in said += 1 })
                return false
            } catch HelperIdentity.Failure.couldNotRead {
                return said == 0
            } catch {
                return false
            }
        }
        try Data("another passphrase".utf8).write(to: folder.passphrase)
        #expect(isLeftAlone())
        #expect(try Data(contentsOf: folder.archive) == archive)
        try passphrase.write(to: folder.passphrase)
        try archive.prefix(archive.count / 2).write(to: folder.archive)
        #expect(isLeftAlone())
        try archive.write(to: folder.archive)
        #expect(try HelperIdentity.loadOrMake(in: folder.url).fingerprint == made.fingerprint)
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
        #expect(HandsetFile.look(at: url) == list)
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
