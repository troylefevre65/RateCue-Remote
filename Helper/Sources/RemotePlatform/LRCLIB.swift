// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// LRCLIB, asked over the network for the words of a track.
///
/// `LRCLIBRecords` has what it is asked and what its answers mean. This is the asking itself, and
/// what its documentation asks of a client:
///
/// - **One request at a time,** and the next no sooner than 0.3 seconds after the one before has
///   ended. It asks for 200 to 500 ms.
/// - **A track is given up on** where its questions have taken 20 seconds and there is another to
///   put. A request has nine at the most, and a remote waits 30 for its answer.
/// - **After a 429 it is left alone** for as long as its `Retry-After` says and up to three tenths
///   more. A track looked for in that time is not asked for, whoever calls.
/// - **It is told which program asks,** in `User-Agent`, which it requires of every client.
///
/// A request carries no account, no key, no cookie and no identifier, and not the languages the
/// Mac is set to. It goes to lrclib.net alone: where the answer would send it on to another
/// address, it is not followed.
public final class LRCLIB: LyricsService, @unchecked Sendable {
    /// An answer as it came: its status, its body, and `Retry-After` where it has one.
    public struct Answered: Sendable {
        public var status: Int
        public var body: Data
        public var retryAfter: String?

        public init(status: Int, body: Data = Data(), retryAfter: String? = nil) {
            self.status = status
            self.body = body
            self.retryAfter = retryAfter
        }
    }

    /// Sends one request and waits for its answer, for as long as `wanted` says so. Nil where no
    /// answer came. The tests answer in its place.
    public typealias Asking = (_ url: URL, _ client: String, _ wanted: () -> Bool) -> Answered?

    /// The least time between the end of one request and the beginning of the next, in seconds.
    public static let apart: TimeInterval = 0.3
    /// After how long no further question is put for a track, in seconds.
    public static let longEnough: TimeInterval = 20
    /// The most an answer may weigh. One with a time for every word of a long song had 30 KB.
    static let mostBytes = 2 * 1_024 * 1_024

    public let name = LRCLIBRecords.name
    /// What LRCLIB is told of the program that asks.
    public let client: String

    private let ask: Asking
    private let now: () -> Date
    private let wait: (TimeInterval) -> Void
    private let chance: () -> Double
    private let lock = NSLock()
    private var lastEnded: Date?
    private var leftAloneUntil: Date?

    /// What the helper says of itself: its name, its version and the page of the project, which is
    /// what LRCLIB requires of a client. It is the same for everybody who has the helper, and says
    /// nothing of the Mac or of the listener.
    public static func client(version: String) -> String {
        "RateCue Remote Helper v\(version) (https://github.com/\(GitHubReleases.repository))"
    }

    public init(
        client: String, ask: @escaping Asking = LRCLIB.overTheNetwork, now: @escaping () -> Date = Date.init,
        wait: @escaping (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }, chance: @escaping () -> Double = { Double.random(in: 0...1) }
    ) {
        self.client = client
        self.ask = ask
        self.now = now
        self.wait = wait
        self.chance = chance
    }

    public func lyrics(of track: SungTrack, while wanted: () -> Bool) -> LyricsAnswer {
        let began = now()
        for question in LRCLIBRecords.questions(for: track) {
            guard wanted() else { return .notNow(why: "given up") }
            guard now().timeIntervalSince(began) <= Self.longEnough else { return .notNow(why: "LRCLIB took too long") }
            if let left = leftAlone() { return .notNow(why: "LRCLIB is left alone, as it asked", after: left) }
            guard let url = LRCLIBRecords.url(for: question) else { continue }
            keepApart()
            let answered = ask(url, client, wanted)
            ended()
            guard let answered else { return .notNow(why: wanted() ? "no answer from LRCLIB" : "given up") }
            switch LRCLIBRecords.read(status: answered.status, body: answered.body, retryAfter: answered.retryAfter) {
            case .found(let lyrics): return .words(lyrics)
            case .unknown: continue
            case .limited(let seconds): return .notNow(why: "LRCLIB answered 429", after: leaveAlone(for: seconds))
            case .failed(let why): return .notNow(why: "LRCLIB: \(why)")
            }
        }
        return .noneKnown
    }

    /// For how many seconds more LRCLIB is left alone. Nil when it can be asked.
    private func leftAlone() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard let until = leftAloneUntil else { return nil }
        // To the hundredth, since a time of day is not kept more exactly than that.
        let left = (until.timeIntervalSince(now()) * 100).rounded() / 100
        if left <= 0 { leftAloneUntil = nil }
        return left > 0 ? left.rounded(.up) : nil
    }

    private func leaveAlone(for seconds: Double?) -> Double {
        let long = LRCLIBRecords.leftAlone(for: seconds, chance: chance())
        lock.lock()
        leftAloneUntil = now().addingTimeInterval(long)
        lock.unlock()
        return long
    }

    /// Waits until the request before this one has been over for long enough.
    private func keepApart() {
        lock.lock()
        let since = lastEnded.map { now().timeIntervalSince($0) }
        lock.unlock()
        if let since, since < Self.apart { wait(Self.apart - max(since, 0)) }
    }

    private func ended() {
        lock.lock()
        lastEnded = now()
        lock.unlock()
    }

    /// One request to LRCLIB, as the helper sends it.
    public static func overTheNetwork(_ url: URL, client: String, while wanted: () -> Bool) -> Answered? {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(client, forHTTPHeaderField: "User-Agent")
        // Left to itself the system names the languages this Mac is set to, which says something of
        // the listener. Seen on Dec 28, 2026 with a server on the same Mac: "en-US,en;q=0.9".
        request.setValue("en", forHTTPHeaderField: "Accept-Language")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 8
        // Nine seconds at the most for one request. No further question is put for a track after 20 seconds, so the last
        // of them ends within the 30 seconds that a remote waits.
        configuration.timeoutIntervalForResource = 9
        // The answer is taken on a queue of this request's own, which is given a thread whatever else the program does.
        let queue = DispatchQueue(label: "lrclib.answer")
        let answers = OperationQueue()
        answers.maxConcurrentOperationCount = 1
        answers.underlyingQueue = queue
        let session = URLSession(configuration: configuration, delegate: StaysThere(), delegateQueue: answers)
        defer { session.invalidateAndCancel() }

        final class Box: @unchecked Sendable {
            var answered: Answered?
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: request) { data, response, error in
            if error == nil, let http = response as? HTTPURLResponse, let data, data.count <= mostBytes {
                box.answered = Answered(status: http.statusCode, body: data, retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
            }
            done.signal()
        }
        task.resume()
        while done.wait(timeout: .now() + .milliseconds(50)) == .timedOut {
            guard wanted() else {
                task.cancel()
                return nil
            }
        }
        return box.answered
    }

    /// Follows no answer that sends the request on to another address, so that what was asked of
    /// LRCLIB goes to nobody else. The answer then comes as it is, with its status.
    private final class StaysThere: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }
    }
}
