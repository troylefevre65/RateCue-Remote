// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// What keeps the helper going on a Mac with nobody at it.
@Suite struct HardeningTests {
    static func folder(_ name: String) -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-\(name)-\(UUID().uuidString)")
    }

    @Test func theLogIsKeptSmall() throws {
        let folder = Self.folder("log")
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = HelperLog(folder: folder, largest: 2_000)
        for number in 1...200 { log.write("Line \(number) of the helper's log, which says what it did.") }
        let current = try Data(contentsOf: folder.appendingPathComponent("helper.log"))
        let previous = try Data(contentsOf: folder.appendingPathComponent("helper.previous.log"))
        // Neither file passes the limit, and the two hold the newest lines.
        #expect(current.count <= 2_000)
        #expect(previous.count <= 2_000)
        #expect(String(decoding: current, as: UTF8.self).contains("Line 200 "))
        #expect(!String(decoding: current, as: UTF8.self).contains("Line 1 "))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == ["helper.log", "helper.previous.log"])
        #expect(try FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent("helper.log").path)[.posixPermissions] as? Int == 0o600)
    }

    @Test func aLogLineStaysOneLine() throws {
        let folder = Self.folder("lines")
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = HelperLog(folder: folder)
        log.write("first\nsecond")
        let text = try String(contentsOf: folder.appendingPathComponent("helper.log"), encoding: .utf8)
        #expect(text.split(separator: "\n").count == 1)
        #expect(text.contains("first second"))
    }

    @Test func oneHelperAtATimeAndTheLockDoesNotOutliveItsHolder() throws {
        let folder = Self.folder("lock")
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(!HelperFile.isRunning(in: folder))
        #expect(try HelperFile.takeLock(in: folder))
        // While it is held, a second helper is told so, and a client sees that one is running.
        #expect(HelperFile.isRunning(in: folder))
        #expect(try !HelperFile.takeLock(in: folder))

        // A file left behind by a helper that died says nothing by itself: no lock, no helper.
        let other = Self.folder("stale")
        defer { try? FileManager.default.removeItem(at: other) }
        try HelperFile(port: 47826, token: "t", certificate: "c", processIdentifier: 1).write(to: other.appendingPathComponent("helper.json"))
        #expect(!HelperFile.isRunning(in: other))
    }

    @Test func aListOfHandsetsThatCannotBeReadIsKeptAndNotWrittenOver() throws {
        let folder = Self.folder("handsets")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("handsets.json")
        #expect(HandsetFile.load(from: url).problem == nil)

        try Data("{ this is not the list".utf8).write(to: url)
        let loaded = HandsetFile.load(from: url)
        #expect(loaded.list.handsets.isEmpty)
        #expect(loaded.problem != nil)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(names.count == 1)
        #expect(names[0].hasPrefix("handsets.unreadable-"))
        #expect(try String(contentsOf: folder.appendingPathComponent(names[0]), encoding: .utf8) == "{ this is not the list")
    }

    @Test func aClientThatSendsWithoutEndIsLetGo() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var refused = false
        for _ in 1...60 {
            do {
                try client.request(["type": "state"], timeout: 5)
            } catch {
                refused = true
                break
            }
        }
        #expect(refused)
        // It was dropped, not served more slowly: another client is answered at once.
        let other = try rig.client()
        defer { other.close() }
        #expect(try other.request(["type": "state"])["state"] != nil)
    }

    @Test func aClientThatConnectsLaterIsToldWhatIsPlayingNowAndNotWhatWasPlayingThen() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let first = try rig.client()
        first.close()
        // Nobody is connected, so the helper is not looking at Music. Music moves on meanwhile.
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        Thread.sleep(forTimeInterval: HelperRuntime.freshFor + 0.3)

        let later = rig.connection()
        defer { later.close() }
        let state = try #require(try later.hello(token: Rig.token)["state"] as? [String: Any])
        #expect((state["music"] as? [String: Any])?["player"] as? String == "playing")
        #expect((state["track"] as? [String: Any])?["title"] as? String == "So What")
    }

    @Test func aClientIsAnsweredWhileMusicDoesNotAnswer() throws {
        let rig = try Rig(helloWithin: 0.4)
        defer { rig.stop() }
        // A Music that answers nothing, as one just opened has done for a minute: each question
        // about what is playing waits two seconds and goes unanswered.
        rig.musicQueue.sync { rig.music.holdsEachReadFor = 2 }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }

        let client = rig.connection()
        defer { client.close() }
        let asked = Clocks.continuous()
        let state = try #require(try client.hello(token: Rig.token)["state"] as? [String: Any])
        // It is answered when its own wait is over, not when Music's is, and told how things stand.
        #expect(Clocks.continuous() - asked < 1.5)
        #expect((state["notices"] as? [String])?.contains("musicNotAnswering") == true)
        #expect(state["track"] == nil)
        // Asked again, the helper says the same, and not what it last saw before Music fell silent.
        let again = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        #expect((again["notices"] as? [String])?.contains("musicNotAnswering") == true)

        // Music comes to life, once the question it holds has gone unanswered. The client is then
        // told what is playing without asking again.
        rig.musicQueue.async {
            rig.music.holdsEachReadFor = 0
            rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"]))
        }
        var told: [String: Any]?
        while let event = client.nextEvent(timeout: 12) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "So What" {
                told = event
                break
            }
        }
        #expect((told?["music"] as? [String: Any])?["player"] as? String == "playing")
        #expect((told?["notices"] as? [String])?.contains("musicNotAnswering") == false)
        // The helper's log has the three moments: the client told, Music silent, Music back.
        let lines = rig.serverQueue.sync { log }
        #expect(lines.contains { $0.hasPrefix("Music had not answered in 0.4 seconds.") })
        #expect(lines.contains("Music did not answer when asked what is playing."))
        #expect(lines.contains { $0.hasPrefix("Music answers again, ") })
    }

    @Test func clientsThatSayHelloTogetherShareOneLookAtMusic() throws {
        let rig = try Rig(helloWithin: 0.4)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.holdsEachReadFor = 1.5 }
        let first = rig.connection()
        defer { first.close() }
        let second = rig.connection()
        defer { second.close() }
        _ = try first.hello(token: Rig.token)
        _ = try second.hello(token: Rig.token)
        // Both were answered while the one question to Music was still waiting. A second question
        // would only have queued behind it and kept the Music queue for as long again.
        #expect(rig.music.questionsAsked == 1)
    }

    @Test func whatALookForANewClientFindsIsToldToTheOthers() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let watching = try rig.client()
        defer { watching.close() }
        // Past the time a state stays fresh, so that Music is looked at again for the next hello.
        Thread.sleep(forTimeInterval: HelperRuntime.freshFor + 0.3)
        rig.musicQueue.sync { rig.music.startPlaying(FakeMusic.Album(title: "Kind of Blue", tracks: ["So What"])) }
        let newcomer = rig.connection()
        defer { newcomer.close() }
        let state = try #require(try newcomer.hello(token: Rig.token)["state"] as? [String: Any])
        #expect((state["track"] as? [String: Any])?["title"] as? String == "So What")
        // The look that answered the newcomer found Music playing. The client already watching is
        // told too, and at once: left to the next look, it would hear only when something else
        // changed. The stand-in's position stands still, which a later look takes for a change, so
        // only an event within the second counts here.
        var told = false
        while let event = watching.nextEvent(timeout: 1) {
            if event["type"] as? String == "state", (event["track"] as? [String: Any])?["title"] as? String == "So What" {
                told = true
                break
            }
        }
        #expect(told)
    }

    @Test func theClockForPairingCountsOn() {
        let first = Clocks.continuous()
        Thread.sleep(forTimeInterval: 0.05)
        #expect(Clocks.continuous() - first >= 0.04)
    }
}
