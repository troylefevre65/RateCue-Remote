// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore
import RemotePlatform
import Testing

/// LRCLIB answered from fixed values, with a clock that the test moves. No test asks LRCLIB, but
/// for the last one, which is run by hand. Every track and every line here is made up.
final class FakeLRCLIB: @unchecked Sendable {
    static let none = LRCLIB.Answered(status: 404, body: Data(#"{"message":"Failed to find specified track","name":"TrackNotFound","statusCode":404}"#.utf8))
    static let words = LRCLIB.Answered(status: 200, body: Data(#"{"id":4102,"trackName":"First Light","instrumental":false,"plainLyrics":"This line is made up","syncedLyrics":"[00:12.40] This line is made up\n[00:17.00] "}"#.utf8))

    private let lock = NSLock()
    private var answers: [LRCLIB.Answered?]
    private(set) var asked: [URL] = []
    private(set) var clients: [String] = []
    private(set) var waits: [TimeInterval] = []
    /// The time of day, which a request and a wait move on.
    private(set) var time = Date(timeIntervalSince1970: 1_798_480_000)
    /// How long a request takes.
    var takes: TimeInterval = 0.4
    var chance = 0.0

    init(_ answers: [LRCLIB.Answered?]) { self.answers = answers }

    func later(by seconds: TimeInterval) {
        lock.lock()
        time += seconds
        lock.unlock()
    }

    func set(_ answers: [LRCLIB.Answered?]) {
        lock.lock()
        self.answers = answers
        lock.unlock()
    }

    /// The service as the helper has it, with this in LRCLIB's place.
    var service: LRCLIB {
        LRCLIB(
            client: "a test", ask: { url, client, _ in
                self.lock.lock()
                defer { self.lock.unlock() }
                self.asked.append(url)
                self.clients.append(client)
                self.time += self.takes
                return self.answers.isEmpty ? nil : self.answers.removeFirst()
            },
            now: {
                self.lock.lock()
                defer { self.lock.unlock() }
                return self.time
            },
            wait: { seconds in
                self.lock.lock()
                self.waits.append(seconds)
                self.time += seconds
                self.lock.unlock()
            },
            chance: { self.chance }
        )
    }
}

@Suite struct LRCLIBTests {
    static let track = SungTrack(title: "First Light (Remastered)", artist: "The Harbor Trio", album: "Tidewater", duration: 331)
    static let other = SungTrack(title: "The Long Pier", artist: "The Harbor Trio", album: "Tidewater", duration: 244)
    static let found = LyricsAnswer.words(Lyrics(
        from: "lrclib", credit: "Lyrics from LRCLIB", lines: [.init(at: 12.4, text: "This line is made up"), .init(at: 17, text: "")]
    ))

    @Test func aTrackThatItHasIsAskedForOnce() {
        let fake = FakeLRCLIB([FakeLRCLIB.words])
        let service = fake.service
        #expect(service.name == "lrclib")
        #expect(service.lyrics(of: Self.track) { true } == Self.found)
        #expect(fake.asked.map(\.absoluteString) == [
            "https://lrclib.net/api/get?track_name=First%20Light%20%28Remastered%29&artist_name=The%20Harbor%20Trio&album_name=Tidewater&duration=331"
        ])
        #expect(fake.clients == ["a test"])
        #expect(fake.waits.isEmpty)
    }

    @Test func whereItHasNoRecordItIsAskedWithLessAndThenNoneIsKnown() {
        let fake = FakeLRCLIB([FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.words])
        let service = fake.service
        #expect(service.lyrics(of: Self.track) { true } == Self.found)
        #expect(fake.asked.map { $0.query ?? "" } == [
            "track_name=First%20Light%20%28Remastered%29&artist_name=The%20Harbor%20Trio&album_name=Tidewater&duration=331",
            "track_name=First%20Light%20%28Remastered%29&artist_name=The%20Harbor%20Trio&duration=331",
            "track_name=First%20Light&artist_name=The%20Harbor%20Trio&duration=331"
        ])
        // Each waited until the one before had been over for 0.3 seconds.
        #expect(fake.waits == [0.3, 0.3])

        fake.set([FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.none])
        #expect(service.lyrics(of: Self.track) { true } == .noneKnown)
        #expect(fake.asked.count == 6)
        // A track that it is not asked for is one it knows no words of, with nothing sent.
        #expect(service.lyrics(of: SungTrack(title: "First Light", artist: "", album: "Tidewater", duration: 331)) { true } == .noneKnown)
        #expect(service.lyrics(of: SungTrack(title: "First Light", artist: "The Harbor Trio", album: "Tidewater", duration: nil)) { true } == .noneKnown)
        #expect(fake.asked.count == 6)
    }

    @Test func aTrackByTwoIsAskedForUnderTheFirstNameWhereNothingElseFoundIt() {
        let two = SungTrack(title: "First Light (Live)", artist: "The Harbor Trio & Ada Quill", album: "Tidewater", duration: 331)
        let fake = FakeLRCLIB([FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.words])
        #expect(fake.service.lyrics(of: two) { true } == Self.found)
        #expect(fake.asked.map { $0.query ?? "" } == [
            "track_name=First%20Light%20%28Live%29&artist_name=The%20Harbor%20Trio%20%26%20Ada%20Quill&album_name=Tidewater&duration=331",
            "track_name=First%20Light%20%28Live%29&artist_name=The%20Harbor%20Trio%20%26%20Ada%20Quill&duration=331",
            "track_name=First%20Light&artist_name=The%20Harbor%20Trio%20%26%20Ada%20Quill&duration=331",
            "track_name=First%20Light&artist_name=The%20Harbor%20Trio&duration=331"
        ])
    }

    @Test func aTrackIsGivenUpOnWhereItsQuestionsTakeLongerThanARemoteWaits() {
        let two = SungTrack(title: "First Light (Live)", artist: "The Harbor Trio & Ada Quill", album: "Tidewater", duration: 331)
        let fake = FakeLRCLIB([FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.words])
        // Each answer comes after eight seconds. The fourth question would be put after 24.6, and a remote waits 30 for all of it.
        fake.takes = 8
        let service = fake.service
        #expect(service.lyrics(of: two) { true } == .notNow(why: "LRCLIB took too long"))
        #expect(fake.asked.count == 3)
        // Quick answers are all waited for.
        fake.takes = 0.4
        fake.set([FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.none, FakeLRCLIB.words])
        #expect(service.lyrics(of: two) { true } == Self.found)
        #expect(fake.asked.count == 7)
    }

    @Test func twoRequestsAreAThirdOfASecondApartAndNoMoreThanThat() {
        let fake = FakeLRCLIB([FakeLRCLIB.words, FakeLRCLIB.words, FakeLRCLIB.words])
        let service = fake.service
        _ = service.lyrics(of: Self.track) { true }
        fake.later(by: 0.1)
        _ = service.lyrics(of: Self.other) { true }
        #expect(fake.waits.count == 1)
        #expect(abs((fake.waits.first ?? 0) - 0.2) < 0.001)
        // After a second nothing is waited for.
        fake.later(by: 1)
        _ = service.lyrics(of: Self.track) { true }
        #expect(fake.waits.count == 1)
    }

    @Test func afterA429ItIsLeftAloneWhoeverAsks() {
        let fake = FakeLRCLIB([FakeLRCLIB.none, LRCLIB.Answered(status: 429, retryAfter: "20"), FakeLRCLIB.words, FakeLRCLIB.words])
        fake.chance = 0.5
        let service = fake.service
        // The second question for the track met it, and no third was put.
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "LRCLIB answered 429", after: 23))
        #expect(fake.asked.count == 2)
        fake.later(by: 10)
        #expect(service.lyrics(of: Self.other) { true } == .notNow(why: "LRCLIB is left alone, as it asked", after: 13))
        fake.later(by: 12.5)
        #expect(service.lyrics(of: Self.other) { true } == .notNow(why: "LRCLIB is left alone, as it asked", after: 1))
        #expect(fake.asked.count == 2)
        fake.later(by: 0.5)
        #expect(service.lyrics(of: Self.other) { true } == Self.found)
        #expect(fake.asked.count == 3)

        // With no time named it is a minute.
        fake.set([LRCLIB.Answered(status: 429)])
        fake.chance = 0
        fake.later(by: 5)
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "LRCLIB answered 429", after: 60))
    }

    @Test func whatIsNoAnswerOnTheTrackIsNotTakenForOne() {
        let fake = FakeLRCLIB([nil])
        let service = fake.service
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "no answer from LRCLIB"))
        fake.set([LRCLIB.Answered(status: 503)])
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "LRCLIB: status 503"))
        fake.set([LRCLIB.Answered(status: 200, body: Data("<html>".utf8))])
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "LRCLIB: an answer that is no record"))
        // Sent on to another address, it is not followed, and the answer says nothing of the track.
        fake.set([LRCLIB.Answered(status: 301)])
        #expect(service.lyrics(of: Self.track) { true } == .notNow(why: "LRCLIB: status 301"))
        // None of these stops the next question.
        fake.set([FakeLRCLIB.words])
        #expect(service.lyrics(of: Self.track) { true } == Self.found)
        #expect(fake.asked.count == 5)
    }

    @Test func nothingIsAskedOnceTheTrackIsNotWantedAnyMore() {
        let fake = FakeLRCLIB([FakeLRCLIB.none, FakeLRCLIB.words])
        let service = fake.service
        #expect(service.lyrics(of: Self.track) { false } == .notNow(why: "given up"))
        #expect(fake.asked.isEmpty)
        // Music went on while the first question was out: the second is not put.
        let wanted = Counted()
        #expect(service.lyrics(of: Self.track) { wanted.next() < 2 } == .notNow(why: "given up"))
        #expect(fake.asked.count == 1)
        // An answer that did not come because the track was given up is said to be that.
        fake.set([nil])
        let once = Counted()
        #expect(service.lyrics(of: Self.other) { once.next() < 2 } == .notNow(why: "given up"))
    }

    @Test func theHelperNamesItselfAsLRCLIBRequires() {
        #expect(LRCLIB.client(version: "0.3.19") == "RateCue Remote Helper v0.3.19 (https://github.com/troylefevre65/RateCue-Remote)")
    }

    /// Asks the real LRCLIB, and is run by hand alone:
    /// `RATECUE_REMOTE_ASK_LRCLIB="title|artist|album|seconds" swift test --filter theRealLRCLIB`.
    /// It prints how many lines came, and none of them.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RATECUE_REMOTE_ASK_LRCLIB"] != nil))
    func theRealLRCLIBAnswersAsItIsRead() throws {
        let parts = (ProcessInfo.processInfo.environment["RATECUE_REMOTE_ASK_LRCLIB"] ?? "").split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        try #require(parts.count == 4)
        let service = LRCLIB(client: ProcessInfo.processInfo.environment["RATECUE_REMOTE_LRCLIB_CLIENT"] ?? "a trial by hand")
        let began = Date()
        let answer = service.lyrics(of: SungTrack(title: parts[0], artist: parts[1], album: parts[2], duration: Double(parts[3]))) { true }
        let took = String(format: "%.1f", Date().timeIntervalSince(began))
        switch answer {
        case .words(let lyrics):
            let timed = lyrics.lines.filter { $0.at != nil }
            print("LRCLIB: \(lyrics.lines.count) lines, \(timed.count) with a time, \(lyrics.lines.filter(\.text.isEmpty).count) empty, from \(timed.first?.at ?? -1) to \(timed.last?.at ?? -1), instrumental \(lyrics.isInstrumental), in \(took) s")
            #expect(lyrics.from == "lrclib")
        case .noneKnown: print("LRCLIB: none known, in \(took) s")
        case .notNow(let why, let after): print("LRCLIB: not now, \(why), after \(after ?? -1), in \(took) s")
        }
    }
}

/// Counts how often it was asked.
final class Counted: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return count
    }
}

/// A server on this Mac alone that answers each request with the same lines, and keeps what it was
/// sent. With no answer to give it takes the request and says nothing, for as long as it runs. It
/// stands in for LRCLIB where a test is about what goes over the wire.
final class AnswersOnThisMac: @unchecked Sendable {
    private let listener: NWListener
    /// A queue of its own, which is given a thread while the tests beside this one block as many as the Mac has cores. On the shared
    /// queue the server was not ready within five seconds when all of the helper's tests ran at once.
    private let queue = DispatchQueue(label: "answers-on-this-mac")
    private let lock = NSLock()
    private var received: [String] = []
    private var held: [NWConnection] = []

    /// What it was sent so far, one text for each request.
    var requests: [String] {
        lock.lock()
        defer { lock.unlock() }
        return received
    }

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    init(answer: String?) throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        let queue = self.queue
        listener.newConnectionHandler = { [weak self] connection in
            connection.start(queue: queue)
            self?.read(connection, so: Data(), answer: answer)
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 20) == .success, listener.port != nil else { throw NotReady() }
    }

    private func read(_ connection: NWConnection, so far: Data, answer: String?) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            let all = far + (data ?? Data())
            guard all.range(of: Data("\r\n\r\n".utf8)) == nil, !isComplete, error == nil else {
                self?.lock.lock()
                self?.received.append(String(decoding: all, as: UTF8.self))
                if answer == nil { self?.held.append(connection) }
                self?.lock.unlock()
                guard let answer else { return }
                return connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
            self?.read(connection, so: all, answer: answer)
        }
    }

    struct NotReady: Error {}

    func stop() {
        listener.cancel()
        lock.lock()
        held.forEach { $0.cancel() }
        held = []
        lock.unlock()
    }
}

/// What a request to LRCLIB is on the wire, read by a server on this Mac in LRCLIB's place.
@Suite struct LRCLIBWireTests {
    static func answer(_ status: String, _ headers: [String] = [], body: String = "") -> String {
        (["HTTP/1.1 \(status)"] + headers + ["Content-Length: \(body.utf8.count)", "Connection: close", "", body]).joined(separator: "\r\n")
    }

    @Test func aRequestSaysWhichProgramAsksAndNothingOfTheMacOrTheListener() throws {
        let body = #"{"message":"Too many","name":"RateLimitExceeded","statusCode":429}"#
        let server = try AnswersOnThisMac(answer: Self.answer("429 Too Many Requests", ["Retry-After: 20", "Set-Cookie: seen=yes; Path=/", "Content-Type: application/json"], body: body))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/api/get?track_name=First%20Light&artist_name=The%20Harbor%20Trio&duration=331"))
        for _ in 1...2 {
            let answered = try #require(LRCLIB.overTheNetwork(url, client: "a test") { true })
            #expect(answered.status == 429)
            #expect(answered.retryAfter == "20")
            #expect(String(decoding: answered.body, as: UTF8.self) == body)
        }
        let requests = server.requests
        try #require(requests.count == 2)
        for request in requests {
            let lines = request.components(separatedBy: "\r\n").filter { !$0.isEmpty }
            #expect(lines.first == "GET /api/get?track_name=First%20Light&artist_name=The%20Harbor%20Trio&duration=331 HTTP/1.1")
            let names = Set(lines.dropFirst().compactMap { $0.split(separator: ":").first.map { $0.lowercased() } })
            // The cookie that the first answer set is not sent with the second request, and nothing is sent that the helper did not put there.
            #expect(names == ["host", "user-agent", "accept", "accept-language", "accept-encoding", "connection"], "\(names.sorted())")
            #expect(lines.contains("User-Agent: a test"))
            #expect(lines.contains("Accept: application/json"))
            #expect(lines.contains("Accept-Language: en"))
        }
    }

    @Test func anAnswerThatSendsTheRequestOnIsNotFollowed() throws {
        let elsewhere = try AnswersOnThisMac(answer: Self.answer("200 OK", body: "{}"))
        defer { elsewhere.stop() }
        let server = try AnswersOnThisMac(answer: Self.answer("302 Found", ["Location: http://127.0.0.1:\(elsewhere.port)/api/get?track_name=First%20Light"]))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/api/get?track_name=First%20Light"))
        let answered = try #require(LRCLIB.overTheNetwork(url, client: "a test") { true })
        #expect(answered.status == 302)
        Thread.sleep(forTimeInterval: 0.3)
        #expect(server.requests.count == 1)
        #expect(elsewhere.requests.isEmpty)
    }

    @Test func anAnswerThatDoesNotComeIsGivenUpOnWhenTheTrackIsNotWanted() throws {
        // A server that takes the request and says nothing. Left to itself the request would wait 8 seconds.
        let silent = try AnswersOnThisMac(answer: nil)
        defer { silent.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(silent.port)/api/get?track_name=First%20Light"))
        let began = Date()
        let asked = Counted()
        #expect(LRCLIB.overTheNetwork(url, client: "a test") { asked.next() < 8 } == nil)
        let took = Date().timeIntervalSince(began)
        #expect(took > 0.3 && took < 6, "\(took)")
        #expect(silent.requests.count == 1)
    }
}
