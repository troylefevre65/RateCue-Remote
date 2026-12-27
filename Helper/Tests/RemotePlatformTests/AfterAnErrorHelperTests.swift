// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// A Music that paused for an error of its own, by RateCue's word, and a helper that has it go on with
/// nobody asking.
@Suite struct AfterAnErrorHelperTests {
    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green", "All Blues"])
    private static let token = String(repeating: "ab", count: 32)

    /// The word of a RateCue: that Music paused for an error so many seconds ago, or that it did not.
    private final class RateCuesWord: @unchecked Sendable {
        private let lock = NSLock()
        private var paused: Date?
        private var before: [Date] = []

        init(secondsAgo: Double?) { set(secondsAgo: secondsAgo) }

        /// Another error, six seconds ago or some more, so that its time is none of those before it.
        func anotherError() {
            var at = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 6).rounded(.down))
            lock.withLock {
                while before.contains(at) { at -= 1 }
                before.append(at)
                paused = at
            }
        }

        func set(at: Date) { lock.withLock { paused = at } }

        func set(secondsAgo: Double?) {
            // In whole seconds, as RateCue writes it.
            let at = secondsAgo.map { Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - $0).rounded(.down)) }
            lock.withLock { paused = at }
        }

        var status: RateCueStatus? {
            let paused = lock.withLock { self.paused }.map { #", "pausedForErrorAt": "\#(ISO8601DateFormatter().string(from: $0))""# } ?? ""
            return try? RateCueStatus.parse(Data("""
                {"schemaVersion": 2, "snapshotAt": "2026-12-27T19:32:14Z", "processIdentifier": 1, "playbackState": "paused"\(paused)}
                """.utf8))
        }
    }

    /// The time of day, which goes on when it is told to.
    private final class Clock: @unchecked Sendable {
        private let lock = NSLock()
        private var time = Date(timeIntervalSince1970: 1_798_399_930)
        var now: Date { lock.withLock { time } }
        func goOn(_ seconds: Double) { lock.withLock { time += seconds } }
    }

    /// What the helper wrote to its log.
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [String] = []
        func add(_ line: String) { lock.withLock { kept.append(line) } }
        var lines: [String] { lock.withLock { kept } }
    }

    /// A helper with a paired remote that is not connected. Its Music stands paused at the beginning of
    /// the album's second track, which it is not given.
    private func rig(_ word: RateCuesWord, paired: Bool = true, at position: Double = 0, clock: Clock? = nil) throws -> Rig {
        var list = HandsetList()
        if paired {
            let added = list.add(name: "Phone", token: Self.token, at: Date())
            _ = try #require(added)
        }
        let music = FakeMusic()
        music.notGiven = ["Freddie Freeloader"]
        music.begin(Self.album, track: 1, at: position, length: 589, moving: false, state: .paused)
        return try Rig(music: music, handsets: list, clock: clock.map { clock in { clock.now } }, rateCue: { word.status })
    }

    private func wait(_ seconds: Double = 8, until isSo: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !isSo(), Date() < end { Thread.sleep(forTimeInterval: 0.02) }
        return isSo()
    }

    /// What was sent to Music and how often it was asked anything, on its own queue.
    private func seen(_ rig: Rig) -> (sent: [String], asked: Int) {
        rig.musicQueue.sync { (rig.music.sent, rig.music.questionsAsked) }
    }

    private static func said(_ state: [String: Any]?) -> String {
        "\((state?["music"] as? [String: Any])?["player"] ?? "?") \((state?["track"] as? [String: Any])?["title"] ?? "nothing")"
    }

    @Test func withNoRemoteConnectedMusicGoesOnAndARemoteThatComesIsTold() throws {
        let word = RateCuesWord(secondsAgo: 7)
        let rig = try rig(word)
        defer { rig.stop() }
        let log = Log()
        rig.serverQueue.sync { rig.server.log = { log.add($0) } }
        #expect(wait { log.lines.contains { $0.hasPrefix("Music did not play") } })
        #expect(seen(rig).sent == ["next", "play"])
        #expect(log.lines.contains(
            "Music did not play track-10001, which it came to by itself. It paused there for an error of its own, and the helper had it go on: it plays the next one."
        ))
        let phone = rig.connection()
        defer { phone.close() }
        let state = try #require(try phone.hello(token: Self.token)["state"] as? [String: Any])
        #expect(Self.said(state) == "playing Blue in Green")
        let told = try #require(state["standstill"] as? [String: Any])
        #expect(told["text"] as? String == Standstill.wentOnWords)
        #expect(told["over"] as? Bool == true)
        // RateCue may go on saying it for a moment. It is one pause, and Music goes on once for it.
        Thread.sleep(forTimeInterval: 1.5)
        #expect(seen(rig).sent == ["next", "play"])
    }

    /// The whole of what Music's scripting says is the same as in the test above.
    @Test func aMusicThatSomebodyPausedIsNotEvenLookedAt() throws {
        let rig = try rig(RateCuesWord(secondsAgo: nil))
        defer { rig.stop() }
        Thread.sleep(forTimeInterval: 2.5)
        #expect(seen(rig).sent == [])
        #expect(seen(rig).asked == 0)
    }

    @Test func aPauseOfLongAgoIsLeftAsItIs() throws {
        let rig = try rig(RateCuesWord(secondsAgo: 45))
        defer { rig.stop() }
        Thread.sleep(forTimeInterval: 2.5)
        #expect(seen(rig).asked == 0)
    }

    @Test func aHelperThatKnowsNoRemoteLeavesMusicAlone() throws {
        let rig = try rig(RateCuesWord(secondsAgo: 7), paired: false)
        defer { rig.stop() }
        Thread.sleep(forTimeInterval: 2.5)
        #expect(seen(rig).sent == [])
        #expect(seen(rig).asked == 0)
    }

    /// Somebody at the Mac has moved it, or chosen something else.
    @Test func aMusicThatStandsElsewhereByNowIsLeftThere() throws {
        let rig = try rig(RateCuesWord(secondsAgo: 7), at: 3)
        defer { rig.stop() }
        #expect(wait { seen(rig).asked > 0 })
        Thread.sleep(forTimeInterval: 1.5)
        #expect(seen(rig).sent == [])
        #expect(seen(rig).asked == 1, "It is looked at once for it.")
    }

    @Test(arguments: ["alert", "volume"])
    func aMusicThatIsNotFitToGoOnIsLeftAndTheLogSaysWhy(_ why: String) throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        let log = Log()
        rig.serverQueue.sync { rig.server.log = { log.add($0) } }
        rig.musicQueue.sync { if why == "alert" { rig.music.showsAnAlert = true } else { rig.music.volume = 0 } }
        word.set(secondsAgo: 7)
        #expect(wait { log.lines.contains { $0.hasPrefix("Music paused for an error of its own, and the helper leaves it so: ") } })
        Thread.sleep(forTimeInterval: 1.5)
        #expect(seen(rig).sent == [])
        #expect(log.lines.filter { $0.hasPrefix("Music paused for an error") }.count == 1)
    }

    @Test func aMusicThatDoesNotAnswerIsAskedAgain() throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.fails = .timedOut }
        word.set(secondsAgo: 7)
        #expect(wait { seen(rig).asked >= 2 })
        #expect(seen(rig).sent == [])
        rig.musicQueue.sync { rig.music.fails = nil }
        #expect(wait { seen(rig).sent == ["next", "play"] })
    }

    /// Apple refuses that one too: Music's next pause is another error, with a time of its own.
    @Test func anotherErrorIsAnotherPauseAndAfterThreeMusicIsLeft() throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        word.anotherError()
        for nth in 1...3 {
            #expect(wait { seen(rig).sent.filter { $0 == "next" }.count == nth })
            rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, moving: false, state: .paused) }
            word.anotherError()
        }
        Thread.sleep(forTimeInterval: 2.5)
        #expect(seen(rig).sent.filter { $0 == "next" }.count == 3)
    }

    /// To Music's scripting nothing changes by a pause that is sent to a Music that has paused already, nor
    /// by a seek to where it stands.
    @Test(arguments: ["pause", "seek"])
    func whatARemoteAsksForAfterTheErrorStands(_ action: String) throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Self.token)
        var asked: [String: Any] = ["type": "transport", "action": action]
        if action == "seek" { asked["position"] = 0 }
        try phone.request(asked)
        word.set(secondsAgo: 5)
        Thread.sleep(forTimeInterval: 2.5)
        let sent = seen(rig).sent
        #expect(sent.count == 1)
        #expect(!sent.contains("next"))
    }

    /// It came in the last moment of the track before, and Music went to the next one all the same.
    @Test(arguments: [true, false])
    func aPauseOfARemotesJustBeforeTheErrorStandsToo(_ answered: Bool) throws {
        let word = RateCuesWord(secondsAgo: nil)
        let clock = Clock()
        let rig = try rig(word, clock: clock)
        defer { rig.stop() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Self.token)
        rig.musicQueue.sync { rig.music.fails = answered ? nil : .timedOut }
        let answer = try? phone.request(["type": "transport", "action": "pause"])
        #expect((answer != nil) == answered)
        rig.musicQueue.sync { rig.music.fails = nil }
        word.set(at: clock.now + 2)
        clock.goOn(8)
        Thread.sleep(forTimeInterval: 2.5)
        #expect(!seen(rig).sent.contains("next"))
        // An error long after it is another matter.
        word.set(at: clock.now + 2)
        clock.goOn(8)
        #expect(wait { seen(rig).sent.contains("next") })
    }

    /// A skip can be what brings Music to a track that it cannot play.
    @Test func aSkipOfARemotesIsNoReasonToStayThere() throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Self.token)
        try phone.request(["type": "transport", "action": "next"])
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, moving: false, state: .paused) }
        word.set(secondsAgo: 5)
        #expect(wait { seen(rig).sent == ["next", "next", "play"] })
    }

    /// Whoever chose what Music cannot play has been told so, and did not choose what comes after it.
    @Test func whatARemoteHasJustChosenIsNotGonePast() throws {
        let word = RateCuesWord(secondsAgo: nil)
        let rig = try rig(word)
        defer { rig.stop() }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Self.token)
        var stages: [String] = []
        let note: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { stages.append($0["stage"] as? String ?? "?") } }
        try phone.request(["type": "play", "item": ["source": "playlist", "playlistId": "00000000000000AB"]], onEvent: note)
        let end = Date().addingTimeInterval(20)
        while stages.last != "playing", Date() < end, let event = phone.nextEvent(timeout: 8) { note(event) }
        #expect(stages.last == "playing")
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, moving: false, state: .paused) }
        let sent = seen(rig).sent
        word.set(secondsAgo: 5)
        Thread.sleep(forTimeInterval: 2.5)
        #expect(seen(rig).sent == sent)
    }

    /// With remotes connected the words come as the pause does, and change once Music plays again.
    @Test func theRemotesThatAreConnectedAreToldBothTimes() throws {
        let word = RateCuesWord(secondsAgo: nil)
        var list = HandsetList()
        let added = list.add(name: "Phone", token: Self.token, at: Date())
        _ = try #require(added)
        let rig = try Rig(handsets: list, rateCue: { word.status })
        defer { rig.stop() }
        rig.musicQueue.sync {
            rig.music.notGiven = ["Freddie Freeloader"]
            rig.music.begin(Self.album, track: 0, at: 543.5, length: 545)
        }
        let phone = rig.connection()
        defer { phone.close() }
        try phone.hello(token: Self.token)
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, state: .paused) }
        var told: [String] = []
        let end = Date().addingTimeInterval(20)
        while told.last != Standstill.wentOnWords, Date() < end, let event = phone.nextEvent(timeout: 8) {
            guard event["type"] as? String == "state", let words = (event["standstill"] as? [String: Any])?["text"] as? String else { continue }
            if told.last != words { told.append(words) }
            if words == Standstill.standsWords { word.set(secondsAgo: 7) }
            if words == Standstill.wentOnWords { #expect(Self.said(event) == "playing Blue in Green") }
        }
        #expect(told == [Standstill.standsWords, Standstill.wentOnWords])
    }
}
