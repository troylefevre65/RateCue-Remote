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
    /// The longest Apple is waited for, in seconds.
    public var answerWithin = 20.0
    /// How many of Apple Music's recommendations are asked for. Each is a section of Home.
    public var sections = 30

    public init() {}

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
        let sections = sections
        let answer: Result<[HomeRecommendation], HomeFailure>? = Self.wait(answerWithin) {
            do {
                var request = MusicPersonalRecommendationsRequest()
                request.limit = sections
                let response = try await request.response()
                return .success(response.recommendations.map(Self.recommendation))
            } catch {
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
