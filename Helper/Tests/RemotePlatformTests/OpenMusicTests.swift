// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// macOS, asked to open Music: what it says of it and how soon, and when Music is there.
final class Door: @unchecked Sendable {
    enum Word { case opened, notOpened(why: String), nothing }

    private let lock = NSLock()
    private var kept = 0
    private var music: FakeMusic?
    private var queue: DispatchQueue?
    private let says: Word
    private let after: Double
    /// Nil for a Music that never comes.
    private let musicComesAfter: Double?
    /// Its word comes from a queue of its own: the shared ones are late by a second while many tests run.
    private let own = DispatchQueue(label: "org.ratecue.remote.tests.door")

    init(says: Word = .opened, after: Double = 0.05, musicComesAfter: Double? = 0.1) {
        self.says = says
        self.after = after
        self.musicComesAfter = musicComesAfter
    }

    /// How many times it was asked.
    var asked: Int {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }

    func opens(_ music: FakeMusic, on queue: DispatchQueue) {
        self.music = music
        self.queue = queue
    }

    func open(_ done: @escaping (String?) -> Void) {
        lock.lock()
        kept += 1
        lock.unlock()
        own.asyncAfter(deadline: .now() + after) {
            switch self.says {
            case .opened: done(nil)
            case let .notOpened(why): done(why)
            case .nothing: break
            }
        }
        if let musicComesAfter { queue?.asyncAfter(deadline: .now() + musicComesAfter) { self.music?.fails = nil } }
    }
}

/// Music opened because a remote asked for it. What macOS makes of being asked is not here: the
/// plan has what was seen of it.
@Suite struct OpenMusicTests {
    private func closed() -> FakeMusic {
        let music = FakeMusic()
        music.fails = .notRunning
        return music
    }

    private func music(_ state: [String: Any]?) -> [String: Any] { state?["music"] as? [String: Any] ?? [:] }

    /// Everything the client is told until `enough` says so, or for five seconds.
    private func events(_ client: RemoteClient, until enough: ([String: Any]) -> Bool) -> [[String: Any]] {
        var told: [[String: Any]] = []
        let until = Date().addingTimeInterval(5)
        while let event = client.nextEvent(timeout: until.timeIntervalSinceNow) {
            guard event["type"] as? String == "state" else { continue }
            told.append(music(event))
            if enough(music(event)) { break }
        }
        return told
    }

    /// What `clients` are answered that all ask for Music to be opened at the same time.
    private func askedAtOnce(_ clients: [RemoteClient]) -> [String?] {
        let answers = Answers()
        for client in clients { Thread.detachNewThread { answers.add(code { try client.request(["type": "openMusic"]) }) } }
        let until = Date().addingTimeInterval(8)
        while answers.all.count < clients.count, Date() < until { Thread.sleep(forTimeInterval: 0.02) }
        return answers.all
    }

    private func isOpen(_ music: [String: Any]) -> Bool { music["running"] as? Bool == true }

    /// True once Music itself has answered: only then is there a volume.
    private func answers(_ music: [String: Any]) -> Bool { music["volume"] != nil }

    @Test func aRemoteIsToldThatAClosedMusicCanBeOpened() throws {
        let rig = try Rig(music: closed(), door: Door())
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        let told = music(try client.hello(token: Rig.token)["state"] as? [String: Any])
        #expect(told["running"] as? Bool == false)
        #expect(told["canOpen"] as? Bool == true)
        // The state asked for later says the same.
        #expect(music(try client.request(["type": "state"])["state"] as? [String: Any])["canOpen"] as? Bool == true)
    }

    @Test func nothingIsSaidOfItWhileMusicIsOpen() throws {
        let rig = try Rig(door: Door())
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        let told = music(try client.hello(token: Rig.token)["state"] as? [String: Any])
        #expect(told["running"] as? Bool == true)
        #expect(told["canOpen"] == nil)
    }

    @Test func aHelperWithNoWayToItOffersItToNobody() throws {
        let rig = try Rig(music: closed())
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        #expect(music(try client.hello(token: Rig.token)["state"] as? [String: Any])["canOpen"] == nil)
        #expect(code { try client.request(["type": "openMusic"]) } == "musicNotOpened")
    }

    @Test func musicIsOpenedAndToldNothing() throws {
        let door = Door()
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var early: [[String: Any]] = []
        let reply = try client.request(["type": "openMusic"], onEvent: { early.append(self.music($0)) })
        #expect(reply["ok"] as? Bool == true)
        let told = early.contains(where: answers) ? early : early + events(client, until: answers)
        #expect(told.last?["running"] as? Bool == true)
        #expect(told.last?["player"] as? String == "stopped")
        #expect(told.last?["canOpen"] == nil)
        #expect(door.asked == 1)
        #expect(rig.sent.isEmpty)
    }

    @Test func aMusicThatIsThereAndDoesNotAnswerYetIsSaidToBeThere() throws {
        // macOS has opened Music, and Music holds the first question put to it for two seconds.
        let music = closed()
        music.holdsEachReadFor = 2
        let door = Door(musicComesAfter: 0)
        let rig = try Rig(music: music, door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        var early: [[String: Any]] = []
        try client.request(["type": "openMusic"], onEvent: { early.append(self.music($0)) })
        let told = early.contains(where: isOpen) ? early : early + events(client, until: isOpen)
        #expect(Date().timeIntervalSince(began) < 1.6)
        #expect(told.last?["running"] as? Bool == true)
        #expect(told.last?["volume"] == nil)
        #expect((try client.request(["type": "state"])["state"] as? [String: Any])?["notices"] as? [String] == ["musicNotAnswering", "ratecueNotRunning"])
        // Another tap is answered at once, and macOS is asked nothing more.
        try client.request(["type": "openMusic"], timeout: 2)
        #expect(door.asked == 1)
    }

    @Test func theLogSaysThatMusicAnswersOnceItDoes() throws {
        // Music leaves its first questions unanswered, as one that is starting does.
        let music = closed()
        music.holdsEachReadFor = 0.2
        let rig = try Rig(music: music, door: Door())
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        func says(_ words: String) -> Bool { rig.serverQueue.sync { log.contains { $0.hasPrefix(words) } } }
        try client.request(["type": "openMusic"])
        let until = Date().addingTimeInterval(5)
        while !says("Music did not answer when asked"), Date() < until { Thread.sleep(forTimeInterval: 0.05) }
        #expect(says("Music did not answer when asked"))
        #expect(!says("Music was seen to answer"))
        rig.musicQueue.sync { music.holdsEachReadFor = 0 }
        _ = events(client, until: answers)
        #expect(says("Music was seen to answer"))
    }

    @Test func aMusicThatComesLateIsSeenWithinASecondOrSo() throws {
        // macOS says at once that it opened Music, and Music is there two and a half seconds later:
        // after the looks that follow every command, and before the one that comes every five seconds.
        let rig = try Rig(music: closed(), door: Door(musicComesAfter: 2.5))
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        try client.request(["type": "openMusic"])
        #expect(events(client, until: answers).last.map(answers) == true)
        #expect(Date().timeIntervalSince(began) < 4.2)
    }

    @Test func oneAskingServesEveryRemote() throws {
        let door = Door(after: 0.6, musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let clients = try (0..<3).map { _ in try rig.client() }
        defer { clients.forEach { $0.close() } }
        #expect(askedAtOnce(clients) == [nil, nil, nil])
        #expect(door.asked == 1)
    }

    @Test func aRefusalIsToldToEveryRemoteThatAsked() throws {
        let door = Door(says: .notOpened(why: "NSCocoaErrorDomain 256"), after: 0.6, musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let clients = try (0..<3).map { _ in try rig.client() }
        defer { clients.forEach { $0.close() } }
        #expect(askedAtOnce(clients) == ["musicNotOpened", "musicNotOpened", "musicNotOpened"])
        #expect(door.asked == 1)
    }

    @Test func aMusicThatIsOpenIsToldNothingAndNorIsAnybodyElse() throws {
        let rig = try Rig(door: Door(musicComesAfter: nil))
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var told: [[String: Any]] = []
        #expect(try client.request(["type": "openMusic"], onEvent: { told.append(self.music($0)) })["ok"] as? Bool == true)
        #expect(told.isEmpty)
        #expect(client.nextEvent(timeout: 0.5) == nil)
        #expect(rig.sent.isEmpty)
    }

    @Test func aMusicThatWasOpenedAndQuitCanBeOpenedAgainAtOnce() throws {
        let door = Door()
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var early: [[String: Any]] = []
        try client.request(["type": "openMusic"], onEvent: { early.append(self.music($0)) })
        if !early.contains(where: answers) { _ = events(client, until: answers) }
        rig.musicQueue.sync { rig.music.fails = .notRunning }
        try client.request(["type": "openMusic"])
        #expect(door.asked == 2)
    }

    @Test func whatMacOSDoesNotOpenIsSaid() throws {
        let door = Door(says: .notOpened(why: "NSCocoaErrorDomain 256"), musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var told: [[String: Any]] = []
        #expect(code { try client.request(["type": "openMusic"], onEvent: { told.append(self.music($0)) }) } == "musicNotOpened")
        // Nobody was told of a Music that is there, and the remote can ask again.
        #expect(told.isEmpty)
        #expect(music(try client.request(["type": "state"])["state"] as? [String: Any])["canOpen"] as? Bool == true)
        #expect(code { try client.request(["type": "openMusic"]) } == "musicNotOpened")
        #expect(door.asked == 2)
    }

    @Test func aMacOSThatSaysNothingKeepsNobodyWaiting() throws {
        let door = Door(says: .nothing, musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door, musicOpenedWithin: 0.3)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try client.request(["type": "openMusic"], timeout: 2)["ok"] as? Bool == true)
        // macOS is at it still, for all anybody knows. Another tap is answered, and asks it nothing.
        #expect(try client.request(["type": "openMusic"], timeout: 2)["ok"] as? Bool == true)
        #expect(door.asked == 1)
    }

    @Test func aMusicThatIsThereAnswersForAMacOSThatSaysNothing() throws {
        let rig = try Rig(music: closed(), door: Door(says: .nothing), musicOpenedWithin: 60)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(try client.request(["type": "openMusic"], timeout: 4)["ok"] as? Bool == true)
    }

    @Test func aMusicThatMacOSOpenedAndNobodyFindsIsNotSaidToBeOpen() throws {
        let rig = try Rig(music: closed(), door: Door(musicComesAfter: nil))
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        // What the first look found can be told before the answer.
        var told: [[String: Any]] = []
        try client.request(["type": "openMusic"], onEvent: { told.append(self.music($0)) })
        if told.last?["canOpen"] == nil { told += events(client, until: { $0["canOpen"] as? Bool == true }) }
        #expect(told.map(isOpen) == [true, false])
        #expect(told.last?["canOpen"] as? Bool == true)
    }

    @Test func aMusicThatDoesNotComeCanBeAskedForAgain() throws {
        // macOS says nothing of it, so that the time alone ends the first asking.
        let door = Door(says: .nothing, musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door, musicOpenedWithin: 0.3, musicComesWithin: 1)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "openMusic"])
        #expect(door.asked == 1)
        Thread.sleep(forTimeInterval: 2.2)
        #expect(music(try client.request(["type": "state"])["state"] as? [String: Any])["canOpen"] as? Bool == true)
        try client.request(["type": "openMusic"])
        #expect(door.asked == 2)
    }

    @Test func aMusicThatIsGoneBeforeItAnsweredCanBeOpenedAgain() throws {
        // macOS gives its word, and the next look finds no Music: it fell as it started, or was quit.
        let door = Door(musicComesAfter: nil)
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        var log: [String] = []
        rig.serverQueue.sync { rig.server.log = { log.append($0) } }
        var told: [[String: Any]] = []
        try client.request(["type": "openMusic"], onEvent: { told.append(self.music($0)) })
        if told.last?["canOpen"] == nil { told += events(client, until: { $0["canOpen"] as? Bool == true }) }
        #expect(told.last?["canOpen"] as? Bool == true)
        #expect(try client.request(["type": "openMusic"])["ok"] as? Bool == true)
        #expect(door.asked == 2)
        #expect(rig.serverQueue.sync { log.filter { $0.hasPrefix("Music was not there") }.count } == 1)
    }

    @Test func aMusicThatKeepsItsFirstQuestionWaitingKeepsNoRemoteWaiting() throws {
        // Music is there at once and holds the first question put to it. Until then macOS says nothing.
        let music = closed()
        music.holdsEachReadFor = 2
        let rig = try Rig(music: music, door: Door(after: 0.5, musicComesAfter: 0))
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let began = Date()
        try client.request(["type": "openMusic"])
        #expect(Date().timeIntervalSince(began) < 1.6)
    }

    @Test func nothingElseARemoteAsksForOpensMusic() throws {
        let door = Door()
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let song: [String: Any] = ["source": "library", "libraryId": "D1713CFD2CF13A31"]
        for request in [
            ["type": "transport", "action": "play"], ["type": "transport", "action": "playpause"], ["type": "playNext", "item": song],
            ["type": "shuffle", "on": true], ["type": "musicVolume", "percent": 100], ["type": "playlists"], ["type": "library", "list": "artists"]
        ] as [[String: Any]] {
            #expect(code { try client.request(request) } == "musicNotRunning", "\(request)")
        }
        // A choice is taken, and fails with the same reason.
        try client.request(["type": "play", "item": song])
        var end: [String: Any]?
        while end == nil, let event = client.nextEvent(timeout: 5) {
            if event["type"] as? String == "play", event["stage"] as? String == "failed" { end = event }
        }
        #expect(end?["reason"] as? String == "musicNotRunning")
        #expect(door.asked == 0)
    }

    @Test func aHandsetThatIsNotPairedOpensNothing() throws {
        let door = Door()
        let rig = try Rig(music: closed(), door: door)
        defer { rig.stop() }
        let client = rig.connection()
        defer { client.close() }
        #expect(code { try client.request(["type": "openMusic"]) } == "unauthorized")
        #expect(door.asked == 0)
    }

    // What opens it, asked for nothing that is there.

    @Test func anApplicationThatRunsIsNotOpened() {
        let said = Answers()
        MusicOpener.open("org.ratecue.no-such-application", isOpen: true) { said.add($0) }
        #expect(said.all == [nil])
    }

    @Test func anApplicationThatIsNotThereIsSaidToBeMissing() {
        let said = Answers()
        MusicOpener.open("org.ratecue.no-such-application", isOpen: false) { said.add($0) }
        #expect(said.all == ["macOS knows no such application"])
    }
}

/// What several threads were told, in the order it came.
private final class Answers: @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [String?] = []

    func add(_ answer: String?) {
        lock.lock()
        kept.append(answer)
        lock.unlock()
    }

    var all: [String?] {
        lock.lock()
        defer { lock.unlock() }
        return kept
    }
}
