// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import MusicKit
import RemoteCore

/// What the helper asks about Apple Music's Home. The tests answer it from records.
public protocol HomeProviding {
    /// Where macOS's leave stands. Nobody is asked, and nothing is sent anywhere.
    func leave() -> HomeLeave
    /// Has macOS ask the person at the Mac whether the helper may use Apple Music, and returns the
    /// answer. It takes as long as the person does. Once answered, macOS does not ask again.
    func askLeave() -> HomeLeave
    /// What Apple Music has picked for the account Music is signed in to. Apple is asked.
    func recommendations() throws -> [HomeRecommendation]
    /// Asks Apple afresh whether it knows the helper: whether it gives it what says which developer
    /// asks. It throws why not. Nothing of the listener's is asked for.
    func knownToApple() throws
}

/// The tokens MusicKit asks for, with one change: after a refusal, the next asking goes to Apple.
///
/// MusicKit keeps what Apple last answered about the helper, also when that was a refusal. On
/// Dec 23, 2026 Apple's token service did not know the helper's identifier yet and answered 404.
/// MusicKit logged "Updated MusicKit tokens cache with new error", and 50 seconds later answered
/// the helper's next asking from that, with no request made of Apple. So a helper refused before
/// Apple knew it went on saying so until somebody restarted it. This asks MusicKit to pass its
/// kept answer over for as long as the last answer was a refusal, and not otherwise: a token Apple
/// gave is kept by MusicKit as before.
final class FreshAfterRefusal: MusicUserTokenProvider, MusicDeveloperTokenProvider, @unchecked Sendable {
    private let apple = DefaultMusicTokenProvider()
    private let lock = NSLock()
    private var refused = false

    /// True while the last asking for the developer's token was refused.
    var wasRefused: Bool {
        lock.lock()
        defer { lock.unlock() }
        return refused
    }

    private func note(refused new: Bool) {
        lock.lock()
        refused = new
        lock.unlock()
    }

    /// The token that says which developer's program asks. It is the one Apple refused on that day.
    /// The listener's token is MusicKit's own to fetch: its class leaves that method closed.
    func developerToken(options: MusicTokenRequestOptions) async throws -> String {
        let fresh = wasRefused ? options.union(.ignoreCache) : options
        do {
            let token = try await apple.developerToken(options: fresh)
            note(refused: false)
            return token
        } catch {
            note(refused: true)
            throw error
        }
    }
}

/// Whether the person at the Mac has turned Apple Music's Home on, kept in a file beside the
/// helper's other files, which only its account can read. No file, or one that cannot be read, is
/// off.
public enum HomeSwitchFile {
    public static var url: URL { HelperFile.folder.appendingPathComponent("home.json") }

    public static func read(from url: URL = HomeSwitchFile.url) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return false }
        return fields["on"] as? Bool == true
    }

    public static func write(_ on: Bool, to url: URL = HomeSwitchFile.url) throws {
        try HelperFile.writePrivately(Data(Messages.text(["on": on]).utf8), to: url)
    }
}

/// Apple Music, asked with MusicKit from the helper's Mac.
///
/// This is the one place where the helper speaks to Apple in the name of the listener's account.
/// MusicKit sends two tokens with the request. One says which developer's program asks: Apple makes
/// it for a program whose bundle identifier is registered for MusicKit with the developer's
/// account, and no key for it is in the helper or on the Mac. The other says for which listener:
/// MusicKit has it from the account Music is signed in to, once macOS's leave has been given at the
/// Mac. The helper sees neither token, and keeps nothing of the account.
///
/// `recommendations()` asks nothing of Apple while macOS says the helper may not. That is not the
/// helper's own switch, which the runtime looks at before it comes here.
public struct AppleMusicHome: HomeProviding {
    /// The longest Apple is waited for, in seconds, for the whole of an answer: when Apple is asked
    /// about the helper before it is asked for Home, the two share it. A handset waits a little
    /// longer than this for the reply to `home`, and the protocol has the figure.
    public var answerWithin = 20.0
    /// How many of Apple Music's recommendations are asked for. Each is a section of Home.
    public var sections = 30
    /// Given what MusicKit says of a refusal, for the helper's log: the kind of failure and
    /// MusicKit's own words for it. Apple's reason was in the system log alone before.
    public var log: (@Sendable (String) -> Void)?

    /// One for the helper, since MusicKit has one place for it. Every request MusicKit makes of
    /// Apple asks it for its tokens.
    private static let tokens: FreshAfterRefusal = {
        let tokens = FreshAfterRefusal()
        MusicDataRequest.tokenProvider = tokens
        return tokens
    }()

    public init() {
        _ = Self.tokens
    }

    public func knownToApple() throws {
        try knownToApple(within: answerWithin)
    }

    private func knownToApple(within seconds: Double) throws {
        let leave = leave()
        guard leave == .allowed else { throw HomeFailure.leave(leave) }
        let log = log
        let answer: Result<Void, HomeFailure>? = Self.wait(seconds) {
            do {
                // Passed over MusicKit's kept answer: this is to be Apple's word now.
                _ = try await Self.tokens.developerToken(options: .ignoreCache)
                return .success(())
            } catch {
                log?(Self.words(of: error))
                return .failure(Self.failure(error))
            }
        }
        guard let answer else { throw HomeFailure.noAnswer("no answer about the helper in \(Int(seconds)) seconds") }
        try answer.get()
    }

    public func leave() -> HomeLeave {
        Self.leave(MusicAuthorization.currentStatus)
    }

    public func askLeave() -> HomeLeave {
        // Nobody is hurried: the question stays on the Mac's screen until it is answered.
        let status = Self.wait(nil) { await MusicAuthorization.request() }
        return status.map(Self.leave) ?? leave()
    }

    public func recommendations() throws -> [HomeRecommendation] {
        let leave = leave()
        guard leave == .allowed else { throw HomeFailure.leave(leave) }
        // After a refusal Apple is asked afresh whether it knows the helper, before Home is asked
        // for: MusicKit's kept refusal is not to answer in Apple's place.
        let began = ProcessInfo.processInfo.systemUptime
        if Self.tokens.wasRefused { try knownToApple(within: answerWithin) }
        // What is left of the one wait, so that the whole answer comes inside it.
        let left = answerWithin - (ProcessInfo.processInfo.systemUptime - began)
        guard left >= 1 else { throw HomeFailure.noAnswer("Apple's answer about the helper left no time to ask for Home") }
        let sections = sections
        let log = log
        let answer: Result<[HomeRecommendation], HomeFailure>? = Self.wait(left) {
            do {
                var request = MusicPersonalRecommendationsRequest()
                request.limit = sections
                let response = try await request.response()
                return .success(response.recommendations.map(Self.recommendation))
            } catch {
                log?(Self.words(of: error))
                return .failure(Self.failure(error))
            }
        }
        guard let answer else { throw HomeFailure.noAnswer("no answer in \(Int(answerWithin)) seconds") }
        return try answer.get()
    }

    // MARK: From MusicKit's values to the helper's

    static func leave(_ status: MusicAuthorization.Status) -> HomeLeave {
        switch status {
        case .notDetermined: .notAsked
        case .authorized: .allowed
        case .denied: .refused
        case .restricted: .restricted
        @unknown default: .refused
        }
    }

    static func recommendation(_ recommendation: MusicPersonalRecommendation) -> HomeRecommendation {
        HomeRecommendation(title: recommendation.title, reason: recommendation.reason, picks: recommendation.items.compactMap { item in
            switch item {
            case let .album(album):
                HomePick(kind: .album, id: album.id.rawValue, title: album.title, artist: album.artistName, trackCount: album.trackCount)
            case let .playlist(playlist):
                HomePick(kind: .playlist, id: playlist.id.rawValue, title: playlist.name, artist: playlist.curatorName ?? "")
            case let .station(station):
                HomePick(kind: .station, id: station.id.rawValue, title: station.name)
            @unknown default:
                nil
            }
        })
    }

    /// What went wrong, in the helper's terms. The word kept for the log names the kind of failure
    /// and a number, and nothing of the account or of what Apple sent.
    static func failure(_ error: any Error) -> HomeFailure {
        if let token = error as? MusicTokenRequestError {
            switch token {
            case .permissionDenied: return .leave(.refused)
            case .userNotSignedIn: return .notSignedIn
            case .privacyAcknowledgementRequired: return .privacyNoticeNotAgreed
            case .developerTokenRequestFailed: return .developerNotKnown
            case .userTokenRequestFailed, .userTokenRevoked: return .accountRefused
            case .unknown: return .noAnswer("MusicKit's token request failed, it does not say how")
            @unknown default: return .noAnswer("MusicKit's token request failed in a way this helper does not know")
            }
        }
        if let subscription = error as? MusicSubscription.Error {
            switch subscription {
            case .permissionDenied: return .leave(.refused)
            case .privacyAcknowledgementRequired: return .privacyNoticeNotAgreed
            case .unknown: return .noAnswer("MusicKit could not read the subscription")
            @unknown default: return .noAnswer("MusicKit could not read the subscription")
            }
        }
        if let request = error as? MusicDataRequest.Error {
            // 401 and 403 are Apple's refusals of whoever asks: no subscription, or a token it does not take.
            return [401, 403].contains(request.status) ? .accountRefused : .noAnswer("Apple answered with status \(request.status), code \(request.code)")
        }
        if let network = error as? URLError { return .noAnswer("the network gave error \(network.code.rawValue)") }
        return .noAnswer("an error of the kind \(type(of: error))")
    }

    /// MusicKit's own words for what went wrong, for the helper's log. They name the kind of failure
    /// and what MusicKit suggests, and nothing of the account.
    static func words(of error: any Error) -> String {
        var parts = ["MusicKit: \(type(of: error))", (error as NSError).localizedDescription]
        if let localized = error as? any LocalizedError {
            parts += [localized.failureReason, localized.recoverySuggestion].compactMap { $0 }
        }
        return String(parts.filter { !$0.isEmpty }.joined(separator: " | ").prefix(600))
    }

    // MARK: Waiting

    private final class Waited<Value>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value?

        func set(_ new: Value) {
            lock.lock()
            value = new
            lock.unlock()
        }

        func get() -> Value? {
            lock.lock()
            defer { lock.unlock() }
            return value
        }
    }

    /// Runs `work` and waits for it on the calling thread, for `seconds` at most, or without end
    /// when that is nil. Nil when it had not ended in time. The helper's queues are not Swift's
    /// tasks, and the queue that asks for Home waits here for MusicKit.
    private static func wait<Value: Sendable>(_ seconds: Double?, _ work: @escaping @Sendable () async -> Value) -> Value? {
        let waited = Waited<Value>()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            waited.set(await work())
            done.signal()
        }
        if let seconds {
            _ = done.wait(timeout: .now() + seconds)
        } else {
            done.wait()
        }
        return waited.get()
    }
}
