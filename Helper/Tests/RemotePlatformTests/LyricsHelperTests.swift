// SPDX-License-Identifier: GPL-3.0-only
import Foundation
@testable import RemoteCore
@testable import RemotePlatform
import RemoteTestSupport
import Testing

/// A service outside the Mac that has the words of tracks. It says what the test has it say, and keeps which
/// tracks it was told of. All of its words are made up.
final class FakeLyrics: LyricsService, @unchecked Sendable {
    static let made = Lyrics(from: "lrclib", credit: "Made up", lines: [
        .init(at: 12.4, text: "This line is made up"), .init(at: 17, text: ""), .init(at: 26.5, text: "And so is this one")
    ])

    let name = "lrclib"
    private let lock = NSLock()
    private var answer: LyricsAnswer
    private var isHeld: Bool
    private let givesUp: Bool
    private let asItGivesUp: () -> Void
    private var kept: [SungTrack] = []

    /// With `held` it answers nobody before it is let go, as over a slow network. It gives up as soon as its answer
    /// is not wanted any more, unless `givesUp` is false. It then asks once more whether that is so, after
    /// `asItGivesUp`.
    init(_ answer: LyricsAnswer = .words(made), held: Bool = false, givesUp: Bool = true, asItGivesUp: @escaping () -> Void = {}) {
        self.answer = answer
        isHeld = held
        self.givesUp = givesUp
        self.asItGivesUp = asItGivesUp
    }

    /// All that it was told, for each time that it was asked.
    var told: [SungTrack] { lock.withLock { kept } }
    func set(_ new: LyricsAnswer) { lock.withLock { answer = new } }
    func letGo() { lock.withLock { isHeld = false } }

    /// Waits until it was asked so many times. True when it was.
    func isAsked(times: Int) -> Bool {
        let until = Date().addingTimeInterval(10)
        while told.count < times, Date() < until { Thread.sleep(forTimeInterval: 0.002) }
        return told.count == times
    }

    func lyrics(of track: SungTrack, while wanted: () -> Bool) -> LyricsAnswer {
        lock.withLock { kept.append(track) }
        let until = Date().addingTimeInterval(20)
        while lock.withLock({ isHeld }), Date() < until {
            if givesUp, !wanted() {
                asItGivesUp()
                return .notNow(why: wanted() ? "it did not answer" : "it was given up")
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return lock.withLock { answer }
    }
}

/// When a service is asked for the words of a track, and who is told what: the part of the helper that answers
/// `lyrics`, with a track, a clock and a log of the test's.
@Suite struct LyricsLookupTests {
    private static func track(_ number: Int, _ title: String, duration: Double? = 324.5) -> RemoteState.Track {
        .init(
            title: title, artist: "The Dave Brubeck Quartet", album: "Time Out", duration: duration, position: 10, positionAt: Date(),
            fromCatalog: true, artwork: "track-\(number)", favorite: nil
        )
    }

    private static let first = track(4102, "Take Five")
    private static let second = track(4103, "Three to Get Ready")
    private static let third = track(4104, "Kathy's Waltz")

    /// What came back for one request.
    private final class Answer: @unchecked Sendable {
        private let came = DispatchSemaphore(value: 0)
        private var text = ""

        func take(_ text: String) {
            self.text = text
            came.signal()
        }

        /// The answer, waited for.
        func fields() throws -> [String: Any] {
            try #require(came.wait(timeout: .now() + 15) == .success, "nothing was answered")
            came.signal()
            return try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        }

        var error: String? { get throws { try fields()["error"] as? String } }
        var retryAfter: Int? { get throws { try fields()["retryAfter"] as? Int } }
        var lines: Int? { get throws { ((try fields()["lyrics"] as? [String: Any])?["lines"] as? [Any])?.count } }
    }

    private final class Desk: @unchecked Sendable {
        private let queue = DispatchQueue(label: "test.server")
        private let lock = NSLock()
        private var time = 5_000.0
        private var on: RemoteState.Track?
        private var written: [String] = []
        private var lookup: LyricsLookup!

        init(_ service: FakeLyrics?, on track: RemoteState.Track? = first) {
            on = track
            // It holds on to this desk, which a test may be done with while a lookup is still under way.
            lookup = LyricsLookup(
                service: service, notAskedAgainFor: 10, serverQueue: queue, track: { self.on },
                log: { self.written.append($0) }, clock: { self.lock.withLock { self.time } }
            )
        }

        func play(_ track: RemoteState.Track?) { queue.sync { on = track } }
        func goOn(_ seconds: Double) { lock.withLock { time += seconds } }
        var log: [String] { queue.sync { written } }

        func asks(for track: RemoteState.Track = first, letting ask: Set<String> = ["lrclib"]) throws -> Answer {
            let answer = Answer()
            let number = try #require(PictureTiming.databaseID(inRef: track.artwork))
            queue.sync { lookup.answer(ofTrack: number, ask: ask, id: 40) { answer.take($0) } }
            return answer
        }
    }

    @Test func nobodyIsAskedBeforeTheListenerSaysThatTheyMayBe() throws {
        let service = FakeLyrics()
        let desk = Desk(service)
        #expect(try desk.asks(letting: []).error == "lyricsNotAllowed")
        #expect(try desk.asks(letting: ["another"]).error == "lyricsNotAllowed")
        #expect(service.told.isEmpty)
        #expect(desk.log.isEmpty)

        #expect(try desk.asks().lines == 3)
        #expect(service.told == [SungTrack(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5)])
        // What is here already leaves the Mac no more, and every remote is told it.
        #expect(try desk.asks(letting: []).lines == 3)
        #expect(service.told.count == 1)
    }

    @Test func oneAskingIsForAllTheRemotes() throws {
        let service = FakeLyrics(held: true)
        let desk = Desk(service)
        let (one, other) = (try desk.asks(), try desk.asks())
        // One that has not said yes is not told by the way of what another's yes brings.
        #expect(try desk.asks(letting: []).error == "lyricsNotAllowed")
        service.letGo()
        #expect(try one.lines == 3)
        #expect(try other.lines == 3)
        // The next track has its turn after whatever else was still to be asked.
        desk.play(Self.second)
        #expect(try desk.asks(for: Self.second).lines == 3)
        #expect(service.told.map(\.title) == ["Take Five", "Three to Get Ready"])
    }

    @Test func theWordsOfATrackAreAskedForOnceADay() throws {
        for (answer, lines) in [(LyricsAnswer.words(FakeLyrics.made), 3), (.noneKnown, 0)] {
            let service = FakeLyrics(answer)
            let desk = Desk(service)
            #expect(try desk.asks().lines == lines)
            desk.goOn(86_399)
            #expect(try desk.asks().lines == lines)
            #expect(service.told.count == 1)
            desk.goOn(1)
            #expect(try desk.asks().lines == lines)
            #expect(service.told.count == 2)
        }
    }

    @Test func onlyTheTrackThatMusicIsOnIsAskedFor() throws {
        let service = FakeLyrics()
        let desk = Desk(service)
        #expect(try desk.asks(for: Self.second).error == "wrongTrack")
        desk.play(nil)
        #expect(try desk.asks().error == "wrongTrack")
        #expect(service.told.isEmpty)
        // Music gives its numbers anew when it is opened again: the name is another song's then.
        desk.play(Self.first)
        #expect(try desk.asks().lines == 3)
        desk.play(Self.track(4102, "Blue Rondo"))
        service.set(.noneKnown)
        #expect(try desk.asks().lines == 0)
        #expect(service.told.map(\.title) == ["Take Five", "Blue Rondo"])
    }

    @Test func aTrackThatHasGoneByIsNotAskedForWhenItsTurnComes() throws {
        let service = FakeLyrics(held: true, givesUp: false)
        let desk = Desk(service)
        let first = try desk.asks()
        #expect(service.isAsked(times: 1))
        desk.play(Self.second)
        let second = try desk.asks(for: Self.second)
        desk.play(Self.third)
        let third = try desk.asks(for: Self.third)
        service.letGo()
        // The first was asked for while it played. Its answer is late, and is what was asked for.
        #expect(try first.lines == 3)
        #expect(try second.error == "wrongTrack")
        #expect(try third.lines == 3)
        #expect(service.told.map(\.title) == ["Take Five", "Kathy's Waltz"])
        // It is there for when the listener goes back.
        desk.play(Self.first)
        #expect(try desk.asks().lines == 3)
        #expect(service.told.count == 2)
    }

    @Test func whatIsGivenUpIsNoFaultOfTheServices() throws {
        let service = FakeLyrics(held: true)
        let desk = Desk(service)
        let first = try desk.asks()
        #expect(service.isAsked(times: 1))
        desk.play(Self.second)
        #expect(try first.error == "wrongTrack")
        #expect(try first.retryAfter == nil)
        // The service is not left alone for it, and so the next track has its words.
        service.letGo()
        #expect(try desk.asks(for: Self.second).lines == 3)
    }

    @Test func whatWasGivenUpStaysGivenUpWhenMusicGoesBack() throws {
        let music = MusicsPlace()
        let service = FakeLyrics(held: true, asItGivesUp: { music.play?(Self.first) })
        let desk = Desk(service)
        music.play = { desk.play($0) }
        let first = try desk.asks()
        #expect(service.isAsked(times: 1))
        desk.play(Self.second)
        #expect(try first.error == "wrongTrack")
        // Music is on it again, and nobody is told that the service failed: it is asked at once.
        service.letGo()
        #expect(try desk.asks().lines == 3)
    }

    /// Where a stand-in for the service can have Music go to another track.
    private final class MusicsPlace: @unchecked Sendable {
        var play: ((RemoteState.Track) -> Void)?
    }

    @Test func aRemoteIsGivenTheLinesInOrderWhateverTheServiceMadeOfThem() throws {
        let service = FakeLyrics(.words(Lyrics(from: "lrclib", lines: [.init(at: 9, text: "second"), .init(at: 4, text: "first\n"), .init(text: "")])))
        let lyrics = try #require(try Desk(service).asks().fields()["lyrics"] as? [String: Any])
        #expect(NSDictionary(dictionary: lyrics).isEqual(to: ["from": "lrclib", "lines": [["at": 4, "text": "first"], ["at": 9, "text": "second"]] as [[String: Any]]]))
    }

    @Test func aServiceThatGaveNoAnswerIsLeftAloneForAWhile() throws {
        let service = FakeLyrics(.notNow(why: "it did not answer"))
        let desk = Desk(service)
        let refused = try desk.asks()
        #expect(try refused.error == "lyricsUnavailable")
        #expect(try refused.retryAfter == 10)
        // For every remote, and for the next track too.
        desk.goOn(7.5)
        desk.play(Self.second)
        #expect(try desk.asks(for: Self.second).retryAfter == 3)
        #expect(service.told.count == 1)
        service.set(.words(FakeLyrics.made))
        desk.goOn(2.5)
        #expect(try desk.asks(for: Self.second).lines == 3)
    }

    @Test func aServiceThatSaysForHowLongIsLeftAloneThatLong() throws {
        // A number with no sense in it is not for good.
        for (said, seconds) in [(60.0, 60), (0.5, 10), (-5, 10), (.nan, 10), (.infinity, 10), (1e12, 86_400)] {
            let service = FakeLyrics(.notNow(why: "it was asked too often", after: said))
            let desk = Desk(service)
            #expect(try desk.asks().retryAfter == seconds, "\(said)")
            desk.goOn(Double(seconds) - 1)
            #expect(try desk.asks().retryAfter == 1, "\(said)")
            #expect(service.told.count == 1)
        }
    }

    @Test func whatWaitsForItsTurnLeavesTheServiceAloneToo() throws {
        let service = FakeLyrics(.notNow(why: "it was asked too often", after: 60), held: true, givesUp: false)
        let desk = Desk(service)
        let first = try desk.asks()
        #expect(service.isAsked(times: 1))
        desk.play(Self.second)
        let second = try desk.asks(for: Self.second)
        service.letGo()
        // The track has gone by. That the service is to be left alone is true all the same.
        #expect(try first.error == "lyricsUnavailable")
        #expect(try second.error == "lyricsUnavailable")
        #expect(try second.retryAfter == 60)
        #expect(service.told.map(\.title) == ["Take Five"])
    }

    @Test func theLogHasHowManyLinesAndNoneOfThem() throws {
        let service = FakeLyrics()
        let desk = Desk(service)
        #expect(try desk.asks().lines == 3)
        for (number, answer) in [LyricsAnswer.words(Lyrics(from: "lrclib", lines: [.init(text: "This line is made up")])), .noneKnown,
                                 .words(Lyrics(from: "lrclib", lines: [], isInstrumental: true)), .notNow(why: "it answered 429", after: 60)].enumerated() {
            service.set(answer)
            let track = Self.track(5000 + number, "Take Five", duration: 100 + Double(number))
            desk.play(track)
            _ = try desk.asks(for: track).fields()
        }
        #expect(desk.log == [
            "The lyrics of track-4102 came from lrclib in 0.0 seconds. Lines: 3, with times.",
            "The lyrics of track-5000 came from lrclib in 0.0 seconds. Lines: 1, without times.",
            "lrclib has no lyrics for track-5001. It took 0.0 seconds.",
            "lrclib says that nothing is sung in track-5002. It took 0.0 seconds.",
            "The lyrics of track-5003 could not be had from lrclib, after 0.0 seconds: it answered 429. It is left alone for 60 seconds."
        ])
    }
}

/// `lyrics` over the network, as a remote sends it.
@Suite struct LyricsHelperTests {
    private static let album = FakeMusic.Album(title: "Time Out", tracks: ["Take Five", "Three to Get Ready"], artist: "The Dave Brubeck Quartet")

    private func playing(_ client: RemoteClient) throws -> String {
        let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
        return try #require((state["track"] as? [String: Any])?["artwork"] as? String)
    }

    @Test(arguments: [PlayerState.playing, .paused])
    func aRemoteIsGivenTheWordsOfTheTrackThatMusicIsOn(_ state: PlayerState) throws {
        let service = FakeLyrics()
        let music = FakeMusic()
        music.begin(Self.album, at: 30, length: 324.5, state: state)
        let rig = try Rig(music: music, lyrics: service)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let ref = try playing(client)
        #expect(code { try client.request(["type": "lyrics", "ref": ref]) } == "lyricsNotAllowed")
        #expect(service.told.isEmpty)

        let reply = try client.request(["type": "lyrics", "ref": ref, "ask": ["lrclib"]])
        let lyrics = try #require(reply["lyrics"] as? [String: Any])
        #expect(NSDictionary(dictionary: lyrics).isEqual(to: FakeLyrics.made.json))
        // What the service was told is all that it may be told. Music was told nothing.
        #expect(service.told == [SungTrack(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5)])
        #expect(rig.sent.isEmpty)
    }

    @Test func theWordsOfATrackAreGivenUpOnceMusicGoesOn() throws {
        let service = FakeLyrics(held: true)
        let music = FakeMusic()
        music.begin(Self.album, at: 30, length: 324.5)
        let rig = try Rig(music: music, lyrics: service)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let ref = try playing(client)
        rig.musicQueue.asyncAfter(deadline: .now() + 0.3) { music.begin(Self.album, track: 1, at: 0, length: 323) }
        #expect(code { try client.request(["type": "lyrics", "ref": ref, "ask": ["lrclib"]]) } == "wrongTrack")
        service.letGo()
        try client.request(["type": "lyrics", "ref": try playing(client), "ask": ["lrclib"]])
        #expect(service.told.map(\.title) == ["Take Five", "Three to Get Ready"])
    }

    @Test func theCommandPrintsTheWordsOnlyWhereItIsToldTo() throws {
        let service = FakeLyrics()
        let music = FakeMusic()
        music.begin(Self.album, at: 30, length: 324.5)
        let rig = try Rig(music: music, lyrics: service)
        defer { rig.stop() }
        let home = AtTheMacCommandTests.Home()
        try home.stand(rig)

        let counted = try home.remotectl(["lyrics"])
        #expect(counted.status == 0)
        #expect(counted.lines == ["Lines of lyrics from lrclib: 3, each with its time."])
        #expect(try home.remotectl(["lyrics", "--words"]).lines == [
            "  12.40  This line is made up", "  17.00  ", "  26.50  And so is this one", "Lines of lyrics from lrclib: 3, each with its time."
        ])
        #expect(service.told.count == 1)
        // The word is for this command alone, and is not passed over for another.
        #expect(try home.remotectl(["state", "--words"]).status == 1)

        for (number, (answer, line)) in [
            (LyricsAnswer.noneKnown, "lrclib has no lyrics for this track."),
            (.words(Lyrics(from: "lrclib", lines: [], isInstrumental: true)), "Nothing is sung in this track, as lrclib has it."),
            (.words(Lyrics(from: "lrclib", lines: [.init(text: "This line is made up")])), "Lines of lyrics from lrclib: 1, without times.")
        ].enumerated() {
            service.set(answer)
            rig.musicQueue.sync { music.begin(Self.album, at: 30, length: 400 + Double(number)) }
            #expect(try home.remotectl(["lyrics"]).lines == [line])
        }
    }

    @Test func aHelperWithNobodyToAskSaysSo() throws {
        let music = FakeMusic()
        music.begin(Self.album, at: 30, length: 324.5)
        let rig = try Rig(music: music)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(code { try client.request(["type": "lyrics", "ref": try playing(client), "ask": ["lrclib"]]) } == "lyricsUnavailable")
    }
}
