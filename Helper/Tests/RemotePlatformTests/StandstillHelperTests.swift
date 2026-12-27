// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import RemoteTestSupport
import Testing

/// A Music that came to a track and does not play it, as the remotes have it from the helper.
@Suite struct StandstillHelperTests {
    private static let album = FakeMusic.Album(title: "Kind of Blue", tracks: ["So What", "Freddie Freeloader", "Blue in Green", "All Blues"])

    /// What the helper wrote to its log.
    private final class Log: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [String] = []
        func add(_ line: String) { lock.lock(); kept.append(line); lock.unlock() }
        var lines: [String] { lock.lock(); defer { lock.unlock() }; return kept }
    }

    private static func said(_ state: [String: Any]?) -> String {
        "\((state?["music"] as? [String: Any])?["player"] ?? "?") \((state?["track"] as? [String: Any])?["title"] ?? "nothing")"
    }

    private static func words(_ state: [String: Any]?) -> String? { (state?["standstill"] as? [String: Any])?["text"] as? String }

    /// The states the client is told until one is as asked, or nothing comes for as long as `patience`. A
    /// Music that plays on can have the helper say something again and again, so there is an end to it.
    private static func states(_ client: RemoteClient, patience: Double = 8, until isIt: ([String: Any]) -> Bool = { _ in false }) -> [[String: Any]] {
        var all: [[String: Any]] = []
        let end = Date().addingTimeInterval(20)
        while all.last.map(isIt) != true, Date() < end, let event = client.nextEvent(timeout: patience) {
            if event["type"] as? String == "state" { all.append(event) }
        }
        return all
    }

    /// A client of a helper whose Music has a second and a half of its first track left, and stands at
    /// the beginning of the second at the next look.
    private func clientAsMusicComesToATrackItDoesNotPlay(_ rig: Rig) throws -> RemoteClient {
        rig.musicQueue.sync {
            rig.music.notGiven = ["Freddie Freeloader"]
            rig.music.begin(Self.album, track: 0, at: 543.5, length: 545)
        }
        let client = try rig.client()
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, state: .paused) }
        return client
    }

    @Test(arguments: ["play", "playpause", "next"])
    func theRemotesAreToldAndAPlayOrASkipOfTheirsGoesPastTheTrack(_ action: String) throws {
        let rig = try Rig()
        defer { rig.stop() }
        let log = Log()
        rig.serverQueue.sync { rig.server.log = { log.add($0) } }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        let told = Self.states(client) { Self.words($0) != nil }
        #expect(Self.said(told.last) == "paused Freddie Freeloader")
        #expect(Self.words(told.last) == Standstill.standsWords)
        #expect(!told.dropLast().contains { Self.said($0).hasPrefix("paused") }, "The pause and its reason come together.")
        #expect(rig.sent == [], "Nothing is started by it.")

        #expect(try client.request(["type": "transport", "action": action])["ok"] as? Bool == true)
        let after = Self.states(client) { Self.said($0) == "playing Blue in Green" }
        #expect(Self.said(after.last) == "playing Blue in Green")
        // The words go with the tap, and not only when the next track is there.
        #expect(Self.said(after.first) == "paused Freddie Freeloader")
        #expect(after.allSatisfy { Self.words($0) == nil })
        #expect(rig.sent == ["next", "play"])
        // The log says it too, by the track's number.
        rig.serverQueue.sync {}
        #expect(log.lines.contains("The remotes are told: \(Standstill.standsWords)"))
        #expect(log.lines.contains("Music did not play track-10001, which it came to by itself. A remote had it go on: it plays the next one."))
        #expect(!log.lines.contains { $0.contains("Freeloader") || $0.contains("Green") })
    }

    @Test func whereMusicDoesNotGoOnTheRemotesAreToldThatItHasStopped() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        rig.musicQueue.sync { rig.music.notGiven = ["Freddie Freeloader", "Blue in Green"] }
        #expect(Self.words(Self.states(client) { Self.words($0) != nil }.last) == Standstill.standsWords)
        try client.request(["type": "transport", "action": "play"])
        let after = Self.states(client) { Self.words($0) != nil }
        #expect(Self.words(after.last) == Standstill.stoppedWords)
        #expect(Self.said(after.last) == "stopped nothing")
        #expect(rig.sent == ["next", "play"])
        // Whatever Music makes of it, a play is then a play.
        try client.request(["type": "transport", "action": "play"])
        #expect(rig.sent == ["next", "play", "play"])
    }

    @Test func whereMusicStandsStillOnTheNextTrackTooTheyAreToldOfThatOne() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        rig.musicQueue.sync { rig.music.staysPaused = true }
        try client.request(["type": "transport", "action": "play"])
        let after = Self.states(client) { Self.words($0) != nil }
        #expect(Self.said(after.last) == "paused Blue in Green")
        #expect(Self.words(after.last) == Standstill.standsWords)
        #expect(rig.sent.filter { $0 == "next" }.count == 1)
        // And a play goes past that one then.
        rig.musicQueue.sync { rig.music.staysPaused = false }
        try client.request(["type": "transport", "action": "play"])
        #expect(Self.said(Self.states(client) { Self.said($0).hasPrefix("playing") }.last) == "playing All Blues")
    }

    @Test(arguments: ["play", "next"])
    func aSecondTapGoesPastNoFurtherTrack(_ second: String) throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        // Music goes to the next track and is slow to play it, and the looks at it take their time.
        rig.musicQueue.sync {
            rig.music.staysPaused = true
            rig.music.eachReadTakes = 0.02
        }
        let before = rig.music.questionsAsked
        try client.request(["type": "transport", "action": "play"])
        // Eight looks on, the skip and the first play have gone out, and there is time for some ninety more.
        let end = Date().addingTimeInterval(5)
        while rig.music.questionsAsked < before + 8, Date() < end { Thread.sleep(forTimeInterval: 0.01) }
        try client.request(["type": "transport", "action": second])
        // It is what it always is: Music is told that one thing.
        #expect(rig.sent == ["next", "play", second])
        #expect(Self.states(client, patience: 1.5).allSatisfy { Self.words($0) == nil })
    }

    /// A plain play would have Music stop there.
    @Test func aSecondTapBeforeMusicHasMovedGoesPastTheTrackAsTheFirstDid() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        rig.musicQueue.sync {
            rig.music.skipTakes = 60
            rig.music.eachReadTakes = 0.02
        }
        let before = rig.music.questionsAsked
        try client.request(["type": "transport", "action": "play"])
        let end = Date().addingTimeInterval(5)
        while rig.music.questionsAsked < before + 5, Date() < end { Thread.sleep(forTimeInterval: 0.01) }
        // The skip after it is acted on as usual.
        rig.musicQueue.async { rig.music.skipTakes = 0.3 }
        try client.request(["type": "transport", "action": "play"])
        #expect(Self.said(Self.states(client) { Self.said($0).hasPrefix("playing") }.last) == "playing Blue in Green")
        #expect(rig.sent == ["next", "next", "play"])
    }

    @Test func aPauseOfARemotesAtTheChangeOfTracksIsNoneOfIt() throws {
        let rig = try Rig()
        defer { rig.stop() }
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 0, at: 543.5, length: 545) }
        let client = try rig.client()
        defer { client.close() }
        try client.request(["type": "transport", "action": "pause"])
        rig.musicQueue.sync { rig.music.begin(Self.album, track: 1, at: 0, length: 589, state: .paused) }
        let told = Self.states(client, patience: 3)
        #expect(Self.said(told.last) == "paused Freddie Freeloader")
        #expect(told.allSatisfy { Self.words($0) == nil })
        try client.request(["type": "transport", "action": "play"])
        #expect(rig.sent == ["pause", "play"], "The listener paused it, and play plays it.")
    }

    @Test func aPauseWhileMusicStandsThereChangesNothing() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        try client.request(["type": "transport", "action": "pause"])
        #expect(Self.states(client, patience: 1.5).allSatisfy { Self.words($0) == Standstill.standsWords })
        try client.request(["type": "transport", "action": "play"])
        #expect(Self.said(Self.states(client) { Self.said($0).hasPrefix("playing") }.last) == "playing Blue in Green")
        #expect(rig.sent == ["pause", "next", "play"])
    }

    @Test func whatSomebodyChoosesTakesTheWordsBackAtOnce() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        var events: [String] = []
        let note: ([String: Any]) -> Void = { event in
            if event["type"] as? String == "state" { events.append(Self.words(event) == nil ? "no words" : "words") }
            if event["type"] as? String == "play" { events.append(event["stage"] as? String ?? "?") }
        }
        try client.request(["type": "play", "item": ["source": "playlist", "playlistId": "00000000000000AB"]], onEvent: note)
        let end = Date().addingTimeInterval(20)
        while !events.contains("playing"), Date() < end, let event = client.nextEvent(timeout: 8) { note(event) }
        #expect(events.first == "no words")
        #expect(events.contains("playing"))
        #expect(!events.contains("words"))
        #expect(!rig.sent.contains("next"))
    }

    @Test func intoAnAlertNothingIsSentAndTheRemoteIsToldWhy() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        rig.musicQueue.sync { rig.music.showsAnAlert = true }
        #expect(code { try client.request(["type": "transport", "action": "play"]) } == "playFailed")
        #expect(rig.sent == [])
    }

    @Test func aMusicThatHasQuitStandsNowhere() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try clientAsMusicComesToATrackItDoesNotPlay(rig)
        defer { client.close() }
        #expect(Self.states(client) { Self.words($0) != nil }.last != nil)
        // Music is looked at after each command, and otherwise only every five seconds by now.
        rig.musicQueue.sync { rig.music.fails = .notRunning }
        #expect(code { try client.request(["type": "transport", "action": "pause"]) } == "musicNotRunning")
        let after = Self.states(client) { Self.words($0) == nil }
        #expect((after.last?["music"] as? [String: Any])?["running"] as? Bool == false)
        // Opened again, it may show the same track, which is then not one it came to.
        rig.musicQueue.sync { rig.music.fails = nil }
        try client.request(["type": "transport", "action": "pause"])
        let opened = Self.states(client, patience: 1.5)
        #expect(Self.said(opened.last) == "paused Freddie Freeloader")
        #expect(opened.allSatisfy { Self.words($0) == nil })
    }
}
