// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport

/// The helper's own command as a program at the Mac runs it, with `--json`: the command the package
/// builds, in a home folder of its own, asking a helper that has a stand-in for Music.
@Suite struct AtTheMacCommandTests {
    /// A home folder in which a test helper stands as the one that runs for the account.
    final class Home {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-home-\(UUID().uuidString)")
        var kept: URL { folder.appendingPathComponent("Library/Application Support/RateCueRemote") }

        deinit { try? FileManager.default.removeItem(at: folder) }

        /// Writes what a running helper writes: where it listens, its token and certificate, the
        /// lock that says it runs, and its handsets whenever they change.
        func stand(_ rig: Rig) throws {
            try HelperFile(port: rig.port, token: Rig.token, certificate: Rig.identity.fingerprint)
                .write(to: kept.appendingPathComponent("helper.json"))
            #expect(try HelperFile.takeLock(in: kept))
            let handsets = kept.appendingPathComponent("handsets.json")
            rig.serverQueue.sync { rig.server.keepHandsets = { try HandsetFile.write($0, to: handsets) } }
        }

        /// The command, started with this folder as its home. Nil when the package has not built it.
        func command(_ arguments: [String]) -> Process? {
            guard let program = AtTheMacCommandTests.program else { return nil }
            let process = Process()
            process.executableURL = program
            process.arguments = arguments
            process.environment = ["CFFIXED_USER_HOME": folder.path]
            process.standardOutput = Pipe()
            process.standardError = FileHandle.nullDevice
            return process
        }

        /// Runs `remotectl` to its end with this folder as its home: how it ended, and the lines it printed.
        func remotectl(_ arguments: [String]) throws -> (status: Int32, lines: [String]) {
            let program = try #require(AtTheMacCommandTests.built("remotectl"), "the package has not built remotectl")
            let process = Process()
            process.executableURL = program
            process.arguments = arguments
            process.environment = ["CFFIXED_USER_HOME": folder.path]
            let output = Pipe()
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let printed = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return (process.terminationStatus, printed.split(separator: "\n").map(String.init))
        }

        /// Runs the command to its end: how it ended, and the JSON object on each line it printed.
        func run(_ arguments: [String]) throws -> (status: Int32, lines: [[String: Any]]) {
            let process = try #require(command(arguments), "the package has not built ratecue-remote-helper")
            try process.run()
            let output = (process.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data()
            process.waitUntilExit()
            let lines = try String(decoding: output, as: UTF8.self).split(separator: "\n").map { try AtTheMacCommandTests.object($0) }
            return (process.terminationStatus, lines)
        }
    }

    /// `ratecue-remote-helper` as the package built it.
    static let program = built("ratecue-remote-helper")

    /// A command as the package built it, which stands beside the tests' bundle.
    static func built(_ name: String) -> URL? {
        let beside = Bundle.allBundles.filter { $0.bundlePath.hasSuffix(".xctest") }.map { $0.bundleURL.deletingLastPathComponent() }
        // Without a bundle to go by: the build folder of the package this file is in.
        let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return (beside + [package.appendingPathComponent(".build/debug")])
            .map { $0.appendingPathComponent(name) }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    static func object(_ line: some StringProtocol) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any], "not a JSON object: \(line)")
    }

    /// The lines a running command has printed so far, read as they come.
    final class Lines: @unchecked Sendable {
        private let lock = NSLock()
        private var text = ""

        init(_ process: Process) {
            guard let handle = (process.standardOutput as? Pipe)?.fileHandleForReading else { return }
            Thread.detachNewThread { [self] in
                while true {
                    let data = handle.availableData
                    if data.isEmpty { return }
                    lock.lock()
                    text += String(decoding: data, as: UTF8.self)
                    lock.unlock()
                }
            }
        }

        /// The complete lines so far, once there are `count` of them or five seconds have passed.
        func first(_ count: Int) -> [String] {
            var lines: [String] = []
            for _ in 0..<100 {
                lock.lock()
                lines = text.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
                lock.unlock()
                if lines.count >= count { break }
                Thread.sleep(forTimeInterval: 0.05)
            }
            return lines
        }
    }

    @Test func aPairingIsPrintedWhenItOpensAndAgainWhenAHandsetHasPaired() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)

        let pair = try #require(home.command(["pair", "--json"]), "the package has not built ratecue-remote-helper")
        let printed = Lines(pair)
        try pair.run()
        defer { if pair.isRunning { pair.terminate() } }

        // The first line comes at once, while the command goes on waiting: a program that shows the
        // pairing has it to show for the whole two minutes.
        let opening = try #require(printed.first(1).first)
        #expect(pair.isRunning)
        let opened = try Self.object(opening)
        #expect(opened["interface"] as? Int == AtTheMac.interface)
        let pairing = try #require(opened["pairing"] as? [String: Any])
        let code = try #require(pairing["code"] as? String)
        #expect(PairingWindow.isCode(code))
        #expect(pairing["digits"] as? String == TypedCode(code: code, certificate: Rig.identity.fingerprint).digits)
        #expect(pairing["check"] as? String == Fingerprint.checkNumber(forCertificate: Rig.identity.fingerprint))
        #expect(pairing["seconds"] as? Int == Int(PairingWindow.lifetime))
        #expect(Set(pairing.keys).subtracting(["link"]) == ["digits", "code", "check", "seconds"])
        // There is a link when this Mac has an address on a home network, and it is one a handset reads.
        if let link = pairing["link"] as? String {
            #expect(PairingLink(text: link)?.certificate == Rig.identity.fingerprint)
        }

        // A handset pairs by the typed code, and the command says which handset and ends.
        let handset = rig.connection()
        defer { handset.close() }
        let token = try handset.request(["type": "pair", "code": code, "name": "Living room remote"])["token"] as? String
        #expect(token?.count == 64)
        let lines = printed.first(2)
        #expect(lines.count == 2)
        let ending = try Self.object(lines.last ?? "")
        let paired = try #require(ending["paired"] as? [String: Any])
        #expect(paired["name"] as? String == "Living room remote")
        let id = try #require(paired["id"] as? String)
        #expect(Set(paired.keys) == ["id", "name"])
        pair.waitUntilExit()
        #expect(pair.terminationStatus == 0)
        // Nothing a handset could use is printed.
        #expect(!lines.joined().contains(token ?? "no token"))

        // The same handset in the list, with the four fields and no more.
        let listed = try home.run(["handsets", "--json"])
        #expect(listed.status == 0)
        let list = try #require(listed.lines.first?["handsets"] as? [[String: Any]])
        #expect(list.count == 1)
        #expect(list.first?["id"] as? String == id)
        #expect(list.first?["name"] as? String == "Living room remote")
        #expect(list.first?["connected"] is Bool)
        #expect(Set(list.first?.keys.map { $0 } ?? []) == ["id", "name", "pairedAt", "connected"])

        let status = try home.run(["status", "--json"])
        #expect(status.status == 0)
        #expect(status.lines.first?["running"] as? Bool == true)
        #expect(status.lines.first?["port"] as? Int == Int(rig.port))
        #expect(status.lines.first?["processIdentifier"] as? Int == Int(ProcessInfo.processInfo.processIdentifier))
        #expect(status.lines.first?["handsets"] as? Int == 1)
        #expect(status.lines.first?["version"] as? String == RemoteServer.helperVersion)

        // Removing one that is not there fails in words. Removing the one that is there says which.
        let nobody = try home.run(["forget", "nobody", "--json"])
        #expect(nobody.status == 1)
        #expect(nobody.lines.first?["error"] is String)
        #expect(nobody.lines.first?["interface"] as? Int == AtTheMac.interface)
        let removed = try home.run(["forget", id, "--json"])
        #expect(removed.status == 0)
        #expect(removed.lines.first?["removed"] as? String == id)
        let left = try home.run(["handsets", "--json"])
        #expect((left.lines.first?["handsets"] as? [[String: Any]])?.isEmpty == true)
        let after = try home.run(["status", "--json"])
        #expect(after.lines.first?["handsets"] as? Int == 0)
        // Every command printed one line, and Music was sent nothing.
        for result in [listed, status, nobody, removed] { #expect(result.lines.count == 1) }
        #expect(rig.sent.isEmpty)
    }

    /// `status` only looks. Until Dec 28, 2026 it moved such a list aside and said that no remote was paired, also while a
    /// helper ran that knew them all.
    @Test func aListOfRemotesThatCannotBeReadIsSaidByStatusAndLeftWhereItIs() throws {
        let home = Home()
        let file = home.kept.appendingPathComponent("handsets.json")
        try HelperFile.writePrivately(Data("not a list".utf8), to: file)
        let rig = try Rig()
        defer { rig.stop() }
        for running in [false, true] {
            if running { try home.stand(rig) }
            let status = try home.run(["status", "--json"])
            #expect(status.status == 0)
            #expect(status.lines.count == 1)
            #expect(status.lines.first?["running"] as? Bool == running)
            #expect(status.lines.first?["handsets"] == nil)
            #expect(status.lines.first?["handsetsProblem"] as? String == "The list of remotes in the helper's folder cannot be read.")
            #expect(try String(contentsOf: file, encoding: .utf8) == "not a list")
        }
        let command = try #require(home.command(["status"]))
        try command.run()
        let said = String(decoding: (command.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data(), as: UTF8.self)
        command.waitUntilExit()
        #expect(said.hasSuffix("The list of remotes in the helper's folder cannot be read.\n"))
        #expect(!said.contains("Remotes paired"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.kept.path).sorted() == ["handsets.json", "helper.json", "helper.lock"])
    }

    @Test func aPairingWhoseRemoteCannotBeKeptEndsWithTheReason() throws {
        let home = Home()
        let rig = try Rig()
        defer { rig.stop() }
        try home.stand(rig)
        rig.serverQueue.sync { rig.server.keepHandsets = { _ in throw CocoaError(.fileWriteOutOfSpace) } }
        let pair = try #require(home.command(["pair", "--json"]), "the package has not built ratecue-remote-helper")
        let printed = Lines(pair)
        try pair.run()
        defer { if pair.isRunning { pair.terminate() } }
        let opened = try Self.object(try #require(printed.first(1).first))
        let code = try #require((opened["pairing"] as? [String: Any])?["code"] as? String)
        let remote = rig.connection()
        defer { remote.close() }
        #expect(HelperTestsSupport.code { try remote.request(["type": "pair", "code": code, "name": "Living room remote"]) } == "handsetsUnavailable")
        let ending = try Self.object(printed.first(2).last ?? "")
        #expect(ending["closed"] as? Bool == true)
        #expect(ending["problem"] as? String == "The helper could not write its list of remotes on the Mac. No remote was paired.")
        pair.waitUntilExit()
        #expect(pair.terminationStatus == 2)
    }

    @Test func withNoHelperRunningStatusStillAnswersAndTheRestSayWhy() throws {
        let home = Home()
        let status = try home.run(["status", "--json"])
        #expect(status.status == 0)
        #expect(status.lines.count == 1)
        #expect(status.lines.first?["running"] as? Bool == false)
        #expect(status.lines.first?["handsets"] as? Int == 0)
        #expect(status.lines.first?["interface"] as? Int == AtTheMac.interface)
        #expect(status.lines.first?["port"] == nil)
        for arguments in [["handsets", "--json"], ["pair", "--json"], ["forget", "5a1b2c3d", "--json"], ["forget", "--json"], ["home", "--json"], ["home", "--allow", "--json"], ["home", "--off", "--json"]] {
            let refused = try home.run(arguments)
            #expect(refused.status == 1)
            #expect(refused.lines.count == 1)
            #expect(refused.lines.first?["error"] is String)
            #expect(refused.lines.first?["interface"] as? Int == AtTheMac.interface)
        }
        // `--json` is taken wherever it stands among the arguments.
        let before = try home.run(["forget", "--json", "5a1b2c3d"])
        #expect(before.status == 1)
        #expect(before.lines.first?["error"] is String)
    }

    @Test func homeSaysHowItStandsIsTurnedOnWithMacOSsAnswerWaitedForAndIsTurnedOff() throws {
        let apple = FakeHome(leave: .notAsked)
        apple.set(answers: .allowed, after: 0.5)
        let rig = try Rig(home: apple, homeOn: false)
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)

        let standing = try home.run(["home", "--json"])
        #expect(standing.status == 0)
        #expect(standing.lines.count == 1)
        #expect(standing.lines.first?["interface"] as? Int == AtTheMac.interface)
        let before = try #require(standing.lines.first?["home"] as? [String: Any])
        #expect(before["on"] as? Bool == false)
        #expect(before["leave"] as? String == "notAsked")
        #expect(before["asking"] as? Bool == false)
        // Asking how it stands changes nothing and has macOS ask nobody.
        #expect(!rig.homeSwitch.isOn)
        #expect(apple.timesThePersonWasAsked == 0)

        // With --allow it is turned on, and the command waits for the person at the Mac.
        let allowed = try home.run(["home", "--allow", "--json"])
        #expect(allowed.status == 0)
        #expect(allowed.lines.count == 1)
        let after = try #require(allowed.lines.first?["home"] as? [String: Any])
        #expect(after["on"] as? Bool == true)
        #expect(after["leave"] as? String == "allowed")
        #expect(after["asking"] as? Bool == false)
        #expect(rig.homeSwitch.isOn)
        #expect(apple.timesThePersonWasAsked == 1)
        // The switch and the leave are all that was touched. Apple was sent nothing.
        #expect(apple.timesAppleWasAsked == 0)

        let off = try home.run(["home", "--off", "--json"])
        #expect(off.status == 0)
        #expect((off.lines.first?["home"] as? [String: Any])?["on"] as? Bool == false)
        #expect(!rig.homeSwitch.isOn)

        // One or the other, and the helper is asked nothing when both are given.
        let both = try home.run(["home", "--allow", "--off", "--json"])
        #expect(both.status == 1)
        #expect(both.lines.first?["error"] is String)
        #expect(!rig.homeSwitch.isOn)
    }

    @Test func homeTurnedOnAndRefusedByMacOSEndsWithTwo() throws {
        let apple = FakeHome(leave: .notAsked)
        apple.set(answers: .refused, after: 0.2)
        let rig = try Rig(home: apple, homeOn: false)
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let allowed = try home.run(["home", "--json", "--allow"])
        #expect(allowed.status == 2)
        let after = try #require(allowed.lines.first?["home"] as? [String: Any])
        #expect(after["on"] as? Bool == true)
        #expect(after["leave"] as? String == "refused")
        // How it stands is said with 0, whatever it is.
        #expect(try home.run(["home", "--json"]).status == 0)
        #expect(apple.timesThePersonWasAsked == 1)
        #expect(apple.timesAppleWasAsked == 0)
    }

    @Test func stationsAreKeptRenamedAndTakenOffWithNoHelperRunning() throws {
        let home = Home()
        func list(_ result: (status: Int32, lines: [[String: Any]])) -> [String] {
            (result.lines.first?["stations"] as? [[String: Any]] ?? []).map { "\($0["number"] ?? "") \($0["title"] ?? "") \($0["id"] ?? "")" }
        }
        let none = try home.run(["stations", "--json"])
        #expect(none.status == 0)
        #expect(none.lines.count == 1)
        #expect(none.lines.first?["interface"] as? Int == AtTheMac.interface)
        #expect(list(none).isEmpty)
        // To look at the list writes nothing.
        #expect(!FileManager.default.fileExists(atPath: home.kept.path))

        let first = try home.run(["stations", "--add", "https://music.apple.com/us/station/night-shift/ra.978194965", "--json"])
        #expect(first.status == 0)
        #expect(list(first) == ["1 My Station ra.978194965"])
        let named = try home.run(["stations", "--add", "ra.2", "--name", "Second one", "--json"])
        #expect(list(named) == ["1 My Station ra.978194965", "2 Second one ra.2"])
        let renamed = try home.run(["stations", "--json", "--name", "Night Shift", "--add", "ra.978194965"])
        #expect(list(renamed) == ["1 Night Shift ra.978194965", "2 Second one ra.2"])
        // The file is this account's alone, as the helper's other files are.
        let file = home.kept.appendingPathComponent("stations.json")
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
        #expect(StationsFile.read(from: file).kept.stations.map(\.title) == ["Night Shift", "Second one"])

        // What is no station of Apple Music's, a number with nothing at it, and two things at once.
        for arguments in [
            ["--add", "https://music.apple.com/us/album/time-out/193085545"], ["--add", "https://example.com/station/ra.1"], ["--remove", "3"],
            ["--remove", "first"], ["--remove", "1", "--add", "ra.3"], ["--name", "Nothing to name"], ["ra.3"], ["--add"]
        ] {
            let refused = try home.run(["stations", "--json"] + arguments)
            #expect(refused.status == 1, "\(arguments)")
            #expect(refused.lines.first?["error"] is String, "\(arguments)")
        }
        #expect(list(try home.run(["stations", "--json"])) == ["1 Night Shift ra.978194965", "2 Second one ra.2"])
        #expect(list(try home.run(["stations", "--remove", "1", "--json"])) == ["1 Second one ra.2"])
    }

    @Test func aListOfStationsThatCannotBeReadIsSaidAndNotWrittenOver() throws {
        let home = Home()
        let file = home.kept.appendingPathComponent("stations.json")
        try HelperFile.writePrivately(Data("not a list".utf8), to: file)
        #expect(StationsFile.read(from: file).kept.stations.isEmpty)
        #expect(StationsFile.read(from: file).problem != nil)
        #expect(StationsFile.read(from: home.kept.appendingPathComponent("none.json")).problem == nil)
        for arguments in [["stations", "--json"], ["stations", "--add", "ra.1", "--json"]] {
            let refused = try home.run(arguments)
            #expect(refused.status == 1)
            #expect((refused.lines.first?["error"] as? String)?.contains("could not be read") == true)
        }
        #expect(try Data(contentsOf: file) == Data("not a list".utf8))
    }

    @Test func aStationKeptIsNotTakenForApplesHomeByTheSetup() throws {
        let apple = FakeHome()
        // Apple's answer about the helper is good, and Home itself is refused.
        apple.set(gives: .failure(.accountRefused))
        let rig = try Rig(stations: [try #require(KeptStation(id: "ra.978194965", title: "Night Shift"))], home: apple)
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let setup = try home.run(["setup", "--no-open", "--wait", "3", "--json"])
        #expect(setup.status == 2)
        let said = try #require((setup.lines.first?["setup"] as? [String: Any])?["home"] as? [String: Any])
        #expect(said["apple"] as? Bool == false)
        #expect(said["says"] as? String == HomeFailure.accountRefused.note)
    }

    /// Apple does not know the helper yet and gives it no Home. So the setup has macOS ask nobody about it, and leaves it off.
    @Test func setupBringsUpWhatMacOSIsAskedForAndSaysThatNothingIsLeft() throws {
        let apple = FakeHome(leave: .notAsked)
        let rig = try Rig(home: apple, homeOn: false, upNext: FakeUpNext())
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)

        // It opens nothing here: no System Settings and no Music.
        let done = try home.run(["setup", "--no-open", "--wait", "5", "--json"])
        #expect(done.status == 0)
        #expect(done.lines.count == 1)
        #expect(done.lines.first?["interface"] as? Int == AtTheMac.interface)
        let setup = try #require(done.lines.first?["setup"] as? [String: Any])
        #expect(setup["music"] as? String == "allowed")
        #expect(setup["window"] as? Bool == true)
        #expect(setup["upNext"] as? Bool == true)
        #expect(setup["ready"] as? Bool == true)
        #expect(setup["home"] == nil)
        #expect(apple.timesAppleWasAsked == 0 && apple.timesAppleWasAskedAboutTheHelper == 0)
        // Nothing is paired, and the line says so in place of saying that the network is in order.
        let remotes = try #require(setup["handsets"] as? [String: Any])
        #expect(remotes["paired"] as? Int == 0)
        #expect(remotes["connected"] as? Int == 0)
        #expect(!rig.homeSwitch.isOn)
        #expect(apple.timesThePersonWasAsked == 0)
        // Music was sent no command.
        #expect(rig.sent.isEmpty)
    }

    @Test func setupSaysWhatIsLeftAndEndsWithTwo() throws {
        let apple = FakeHome(leave: .notAsked)
        let rig = try Rig(home: apple, homeOn: false)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.windowAllowed = false }
        let home = Home()
        try home.stand(rig)

        // The access to Music's window has not been given, and Home is left alone.
        let left = try home.run(["setup", "--no-open", "--no-home", "--no-up-next", "--wait", "1", "--json"])
        #expect(left.status == 2)
        let setup = try #require(left.lines.first?["setup"] as? [String: Any])
        #expect(setup["upNext"] == nil)
        #expect(setup["music"] as? String == "allowed")
        #expect(setup["window"] as? Bool == false)
        #expect(setup["home"] == nil)
        #expect(setup["ready"] as? Bool == false)
        #expect(!rig.homeSwitch.isOn)
        #expect(apple.timesThePersonWasAsked == 0)

        // Given while the command looks for it, it is found. It is given on Music's own queue. The
        // threads the global queue has can all be held while the other tests run, and the access then
        // came after the command had given up. The command ends as soon as it finds the access.
        rig.musicQueue.asyncAfter(deadline: .now() + 1) { rig.music.windowAllowed = true }
        let found = try home.run(["setup", "--no-open", "--no-home", "--no-up-next", "--wait", "30", "--json"])
        #expect(found.status == 0)
        #expect((found.lines.first?["setup"] as? [String: Any])?["window"] as? Bool == true)
    }

    /// QA found it on Dec 28, 2026: the setup ended with "Ready to pair" and with 0, while the helper opens no pairing.
    @Test func theSetupInvitesNobodyToPairWhileTheListOfRemotesCannotBeRead() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let file = home.kept.appendingPathComponent("handsets.json")
        try HandsetFile.write(HandsetList(), to: file)
        func letItBeRead(_ may: Bool) throws {
            try FileManager.default.setAttributes([.posixPermissions: may ? 0o600 : 0o000], ofItemAtPath: file.path)
        }
        try letItBeRead(false)
        rig.serverQueue.sync { rig.server.goByTheHandsets(in: file) }
        let looks = ["setup", "--no-open", "--no-home", "--no-up-next", "--wait", "1"]
        /// The same setup for somebody at a terminal: how it ended, and its last lines.
        func asText() throws -> (status: Int32, lines: [String]) {
            let command = try #require(home.command(looks), "the package has not built ratecue-remote-helper")
            try command.run()
            let said = String(decoding: (command.standardOutput as? Pipe)?.fileHandleForReading.readDataToEndOfFile() ?? Data(), as: UTF8.self)
            command.waitUntilExit()
            return (command.terminationStatus, said.split(separator: "\n").map(String.init))
        }

        let why = "The helper cannot read its list of remotes on the Mac. It tries again each time it is asked."
        let left = try home.run(looks + ["--json"])
        #expect(left.status == 2)
        let setup = try #require(left.lines.first?["setup"] as? [String: Any])
        #expect(setup["music"] as? String == "allowed" && setup["window"] as? Bool == true)
        #expect(setup["handsets"] == nil && setup["handsetsProblem"] as? String == why)
        #expect(setup["canPair"] as? Bool == false && setup["ready"] as? Bool == false)
        let text = try asText()
        #expect(text.status == 2)
        #expect(text.lines.suffix(2) == [
            "Installed: the helper is running.", "Not ready to pair yet: \(why) Run this again when that is done: ratecue-remote-helper setup"
        ])
        #expect(!text.lines.contains { $0.contains("Ready to pair") || $0.contains("No remote is paired") })

        // It can be read now, and has nobody on it. That is a helper to pair a first remote with.
        try letItBeRead(true)
        let mended = try home.run(looks + ["--json"])
        #expect(mended.status == 0)
        let now = try #require(mended.lines.first?["setup"] as? [String: Any])
        #expect((now["handsets"] as? [String: Any])?["paired"] as? Int == 0 && now["handsetsProblem"] == nil)
        #expect(now["canPair"] as? Bool == true && now["ready"] as? Bool == true)
        let invited = try asText()
        #expect(invited.status == 0)
        #expect(invited.lines.contains { $0.hasPrefix("Ready to pair: ") })
        #expect(rig.sent.isEmpty)
    }

    /// A Music that does not know the helper yet, and somebody at the Mac who types the passcode a
    /// moment after it is shown.
    private func musicThatIsTold(_ reader: FakeUpNext) -> () throws -> any MusicPairing {
        {
            let pairing = FakeMusicPairing()
            // On a thread of its own: the global queue's can all be held while the other tests run.
            Thread.detachNewThread {
                Thread.sleep(forTimeInterval: 0.7)
                reader.set(.success(UpNext(lines: [UpNext.Line(title: "Take Five"), UpNext.Line(title: "So What")])))
                pairing.end(true)
            }
            return pairing
        }
    }

    @Test func upNextSaysWhetherMusicTellsItAndMakesTheHelperOneOfMusicsRemotes() throws {
        let reader = FakeUpNext(.failure(.notPaired))
        let rig = try Rig(upNext: reader, musicPairing: musicThatIsTold(reader))
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)

        let refused = try home.run(["up-next", "--json"])
        #expect(refused.status == 2)
        let why = try #require(refused.lines.first?["upNext"] as? [String: Any])
        #expect(why["available"] as? Bool == false)
        #expect((why["says"] as? String)?.contains("does not know the helper as a remote yet") == true)

        // The passcode is printed first, so that a program has it to show while the command waits.
        let paired = try home.run(["up-next", "--pair", "--no-open", "--json"])
        #expect(paired.status == 0)
        #expect(paired.lines.count == 2)
        let shown = try #require(paired.lines.first?["musicPairing"] as? [String: Any])
        #expect(shown["passcode"] as? String == "4821")
        // With it, what to do in Music and what not: Music 1.7.3 quits when its OK is pressed with a key.
        let how = try #require(shown["how"] as? String)
        #expect(how == MusicPairingWords.how(name: "RateCue Remote", passcode: "4821"))
        #expect(how.contains("type the passcode 4821"))
        #expect(how.contains("Click OK there with the mouse."))
        #expect(how.contains("Do not press Return or Enter"))
        #expect(paired.lines.last?["upNext"] as? NSDictionary == ["available": true, "tracks": 2] as NSDictionary)

        // Known to Music by now, it is not paired again.
        let again = try home.run(["up-next", "--pair", "--no-open", "--json"])
        #expect(again.status == 0)
        #expect(again.lines.count == 1)
        #expect(try home.run(["up-next", "--forget", "--json"]).status == 1)
    }

    /// Music 1.7.3 quits when the OK it shows after the passcode is pressed with Return. It was open
    /// when the passcode was shown, so a Music that is not open after it has quit, and the command
    /// says so in the place of "not open". Both orders are met: Music gone before it let the helper
    /// in, and after.
    @Test func aMusicThatQuitOverThePasscodeIsSaidToHaveQuit() throws {
        for letsTheHelperInFirst in [false, true] {
            let reader = FakeUpNext(.failure(.notPaired))
            let rig = try Rig(upNext: reader, musicPairing: {
                let pairing = FakeMusicPairing()
                Thread.detachNewThread {
                    Thread.sleep(forTimeInterval: 0.7)
                    if letsTheHelperInFirst {
                        reader.set(.success(UpNext(lines: [])))
                        pairing.end(true)
                        // The helper asks once to see that Music lets it in, and Music is gone after that.
                        for _ in 0..<500 where reader.asked < 2 { Thread.sleep(forTimeInterval: 0.01) }
                    }
                    reader.set(.failure(.musicNotOpen))
                    if !letsTheHelperInFirst { pairing.end(true) }
                }
                return pairing
            })
            defer { rig.stop() }
            let home = Home()
            try home.stand(rig)
            let began = Date()
            let quit = try home.run(["up-next", "--pair", "--no-open", "--json"])
            #expect(quit.status == 2, "\(letsTheHelperInFirst)")
            #expect(quit.lines.count == 2)
            let said = try #require(quit.lines.last?["upNext"] as? [String: Any])
            #expect(said["available"] as? Bool == false)
            #expect((said["says"] as? String)?.hasPrefix(MusicPairingWords.musicQuit) == true, "\(letsTheHelperInFirst): \(said)")
            #expect((said["says"] as? String)?.hasSuffix("Open Music, and ask again.") == true)
            // A Music that is gone is not waited for.
            #expect(Date().timeIntervalSince(began) < 10)
        }
    }

    @Test func aPasscodeNobodyTypesIsWaitedForAsLongAsWasSaid() throws {
        let pairing = FakeMusicPairing()
        let rig = try Rig(upNext: FakeUpNext(.failure(.notPaired)), musicPairing: { pairing })
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let left = try home.run(["up-next", "--pair", "--no-open", "--wait", "1", "--json"])
        #expect(left.status == 2)
        #expect((left.lines.last?["upNext"] as? [String: Any])?["available"] as? Bool == false)
        // The command leaves nothing open behind it.
        #expect(pairing.timesClosed == 1)
    }

    @Test func theSetupMakesTheHelperOneOfMusicsRemotesWhereItIsNoneYet() throws {
        let reader = FakeUpNext(.failure(.notPaired))
        let rig = try Rig(upNext: reader, musicPairing: musicThatIsTold(reader))
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let done = try home.run(["setup", "--no-open", "--no-home", "--wait", "20", "--json"])
        #expect(done.status == 0)
        #expect(done.lines.count == 2)
        #expect((done.lines.first?["musicPairing"] as? [String: Any])?["name"] as? String == "RateCue Remote")
        let setup = try #require(done.lines.last?["setup"] as? [String: Any])
        #expect(setup["upNext"] as? Bool == true)
        #expect(setup["ready"] as? Bool == true)

        // A Music that does not say, for a reason nobody at the Mac can mend with a passcode.
        reader.set(.failure(.noAnswer("Music answered 404 when asked for its queue")))
        let left = try home.run(["setup", "--no-open", "--no-home", "--wait", "20", "--json"])
        #expect(left.status == 2)
        #expect(left.lines.count == 1)
        #expect((left.lines.last?["setup"] as? [String: Any])?["upNext"] as? Bool == false)
    }

    @Test func withNoHelperRunningSetupSaysSoAfterWaitingForOne() throws {
        let home = Home()
        let began = Date()
        let refused = try home.run(["setup", "--no-open", "--json"])
        #expect(refused.status == 1)
        #expect(refused.lines.first?["error"] is String)
        // It gives a helper that an install has just started time to come up.
        #expect(Date().timeIntervalSince(began) >= 15)
    }

    /// QA found it on Dec 29, 2026: the setup said that Home is not set up and to run it again, and nobody at the Mac can mend that.
    @Test func thatAppleDoesNotKnowTheHelperIsNothingLeftAtTheMac() throws {
        let apple = FakeHome()
        apple.set(unknown: .developerNotKnown)
        apple.set(gives: .failure(.developerNotKnown))
        let rig = try Rig(home: apple, upNext: FakeUpNext())
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)

        let refused = try home.run(["home", "--check", "--json"])
        #expect(refused.status == 2)
        let said = try #require((refused.lines.first?["home"] as? [String: Any])?["apple"] as? [String: Any])
        #expect(said["known"] as? Bool == false)
        #expect((said["says"] as? String)?.contains("Apple does not know this helper yet") == true)

        // As the Hi-Fi Mac stands since the evening of Dec 23, 2026: Home on, macOS's leave given, and
        // Apple refusing. The setup says what Apple answers, and that nothing is left to do.
        let setup = try home.run(["setup", "--no-open", "--wait", "3", "--json"])
        #expect(setup.status == 0)
        let fields = try #require(setup.lines.first?["setup"] as? [String: Any])
        #expect(fields["ready"] as? Bool == true)
        #expect(fields["music"] as? String == "allowed")
        #expect(fields["window"] as? Bool == true)
        let refusal = try #require(fields["home"] as? [String: Any])
        #expect(refusal["on"] as? Bool == true)
        #expect(refusal["leave"] as? String == "allowed")
        #expect(refusal["apple"] as? Bool == false)
        #expect((refusal["says"] as? String)?.contains("Apple does not know this helper yet") == true)

        // Apple comes to know the helper. With no restart, the setup run again finds Home given.
        apple.set(unknown: nil)
        apple.set(gives: .success(FakeHome.picked))
        let mended = try home.run(["setup", "--no-open", "--wait", "3", "--json"])
        #expect(mended.status == 0)
        #expect(((mended.lines.first?["setup"] as? [String: Any])?["home"] as? [String: Any])?["apple"] as? Bool == true)
        let known = try home.run(["home", "--check", "--json"])
        #expect(known.status == 0)
        #expect(((known.lines.first?["home"] as? [String: Any])?["apple"] as? [String: Any])?["known"] as? Bool == true)
        // One of the three, and no two.
        #expect(try home.run(["home", "--check", "--allow", "--json"]).status == 1)
    }

    /// Home was turned on here once, and macOS's question was never answered. The setup does not bring it up again.
    @Test func theSetupHasMacOSAskNobodyAboutAppleMusic() throws {
        let apple = FakeHome(leave: .notAsked)
        apple.set(unknown: .developerNotKnown)
        let rig = try Rig(home: apple, upNext: FakeUpNext())
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let setup = try home.run(["setup", "--no-open", "--wait", "3", "--json"])
        #expect(setup.status == 0)
        let said = try #require((setup.lines.first?["setup"] as? [String: Any])?["home"] as? [String: Any])
        #expect(said["on"] as? Bool == true && said["leave"] as? String == "notAsked" && said["apple"] == nil)
        #expect(apple.timesThePersonWasAsked == 0)
    }

    /// Runs the helper's command to its end: how it ended, what it printed, and what it said beside that.
    private static func ran(_ words: [String], in home: Home) throws -> (status: Int32, printed: String, said: String) {
        let process = try #require(home.command(words), "the package has not built ratecue-remote-helper")
        let printed = Pipe(), said = Pipe()
        process.standardOutput = printed
        process.standardError = said
        try process.run()
        let out = String(decoding: printed.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let beside = String(decoding: said.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, out, beside)
    }

    /// Until Dec 29, 2026 the command passed over a word it did not know, and ran: `setup --help` set the helper up and turned Home on,
    /// and `pair --help` opened a pairing. The QA reviewer found it.
    @Test func whatItDoesNotKnowIsRefusedAndNothingIsDone() throws {
        let apple = FakeHome(leave: .notAsked)
        let rig = try Rig(home: apple, homeOn: false, upNext: FakeUpNext())
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        let refused: [[String]] = [
            ["pair", "now"], ["pair", "--qr"], ["handsets", "all"], ["handsets", "--all"], ["forget", "5a1b2c3d", "6e7f8a9b"], ["forget", "--all"],
            ["status", "--long"], ["home", "on"], ["home", "--on"], ["setup", "--dry-run"], ["setup", "now"], ["setup", "--wait", "soon"],
            ["setup", "--no-open", "--wait"], ["up-next", "--pair", "--no-open", "--wait", "soon"], ["up-next", "--add"], ["updates", "now"],
            ["updates", "--check"], ["stations", "--list"]
        ]
        for words in refused {
            let result = try home.run(words + ["--json"])
            #expect(result.status == 1, "\(words)")
            #expect(result.lines.count == 1 && result.lines.first?["error"] is String, "\(words)")
        }
        // The helper itself does not start with a word it does not know, and says which one it was. A command that is none is said as well.
        for words in [
            ["run", "--port", "x"], ["run", "--port", "70000"], ["run", "--name"], ["run", "--this-mac-only", "now"], ["run", "--this-mac"],
            ["set-up"], ["--halp"], ["--version", "please"]
        ] {
            let result = try Self.ran(words, in: home)
            #expect(result.status == 1, "\(words)")
            #expect(result.printed.isEmpty, "\(words) printed \(result.printed)")
            #expect(result.said.contains(words.count > 1 ? words[words.count - 1] : words[0]), "\(words) said \(result.said)")
        }
        try Self.expectNothingDone(rig, apple)
    }

    @Test func askedForHelpItSaysWhatThereIsAndDoesNothing() throws {
        let apple = FakeHome(leave: .notAsked)
        let rig = try Rig(home: apple, homeOn: false, upNext: FakeUpNext())
        defer { rig.stop() }
        let home = Home()
        try home.stand(rig)
        for words in [
            [], ["--help"], ["-h"], ["help"], ["setup", "--help"], ["pair", "--help"], ["pair", "-h", "--json"], ["run", "--help"],
            ["home", "--allow", "--help"], ["updates", "--off", "-h"]
        ] {
            let result = try Self.ran(words, in: home)
            #expect(result.status == 0, "\(words)")
            #expect(result.printed.contains("Usage: ratecue-remote-helper <command>"), "\(words)")
        }
        #expect(try Self.ran(["--version"], in: home).printed == "ratecue-remote-helper \(RemoteServer.helperVersion)\n")
        try Self.expectNothingDone(rig, apple)
    }

    /// No pairing is open, Home is off, nobody was asked anything, and Music was told nothing.
    private static func expectNothingDone(_ rig: Rig, _ apple: FakeHome) throws {
        let mac = rig.connection()
        defer { mac.close() }
        try mac.hello(token: Rig.token)
        #expect(try mac.request(["type": "pairingState"])["open"] as? Bool == false)
        #expect(!rig.homeSwitch.isOn)
        #expect(apple.timesThePersonWasAsked == 0 && apple.timesAppleWasAsked == 0)
        #expect(rig.sent.isEmpty)
    }
}
