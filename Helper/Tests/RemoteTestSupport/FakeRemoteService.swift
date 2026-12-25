// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// An answer of Music's Remote service to `playqueue-contents`, as it is taken to be made.
public enum MusicsQueue {
    public typealias Part = (kind: String, first: Int, count: Int)
    public typealias Track = (place: Int, title: String, artist: String, album: String)

    public static func answer(parts: [Part], tracks: [Track]) -> Data {
        let listed = parts.map { part in
            DMAP.item("mlit", DMAP.item("ceQk", part.kind) + DMAP.item("ceQi", Int32(part.first)) + DMAP.item("ceQm", Int32(part.count)))
        }
        let lines = tracks.map { track in
            DMAP.item("mlit", DMAP.item("ceQs", Data(repeating: 1, count: 16)) + DMAP.item("ceQn", track.title) + DMAP.item("ceQr", track.artist)
                + DMAP.item("ceQa", track.album) + DMAP.item("astm", Int32(324_500)) + DMAP.item("ceQI", Int32(track.place)))
        }
        let listing = DMAP.item("ceQS", listed.reduce(Data(), +)) + lines.reduce(Data(), +)
        return DMAP.item("ceQR", DMAP.item("mstt", Int32(200)) + DMAP.item("mtco", Int32(50)) + DMAP.item("mrco", Int32(tracks.count))
            + DMAP.item("ceQu", Int8(0)) + DMAP.item("mlcl", listing) + DMAP.item("apsm", Int8(0)) + DMAP.item("aprm", Int8(0)))
    }
}

/// A stand-in for Music's Remote service. It refuses as Music 1.7.3 did on Dec 25, 2026: a login
/// that names no remote it knows with 503, and the queue without a session with 403.
public final class FakeRemoteService: @unchecked Sendable {
    private let lock = NSLock()
    private var opened: [Int] = []
    private var asked: [String] = []
    private var state = State()

    public struct State: Sendable {
        /// The keys of the remotes this Music knows.
        public var knows: Set<String> = []
        public var parts: [MusicsQueue.Part] = [("curr", 0, 1)]
        public var tracks: [MusicsQueue.Track] = [(0, "Blue Rondo À la Turk", "The Dave Brubeck Quartet", "Time Out")]
        /// What the queue is answered with in place of the list, when set.
        public var answersWith: (status: Int, body: Data)?
    }

    public init() {}

    /// What this Music has and how it answers, from any thread.
    public func set(_ change: (inout State) -> Void) {
        lock.lock()
        change(&state)
        lock.unlock()
    }

    /// What was asked of it, each by its path.
    public var paths: [String] {
        lock.lock()
        defer { lock.unlock() }
        return asked
    }

    /// Every session it opened ends, as when a remote was silent for too long.
    public func endSessions() {
        lock.lock()
        opened = opened.map { _ in 0 }
        lock.unlock()
    }

    public func answer(_ path: String) -> (status: Int, body: Data) {
        lock.lock()
        defer { lock.unlock() }
        asked.append(path)
        guard let parts = URLComponents(string: path) else { return (400, Data()) }
        func value(_ name: String) -> String { parts.queryItems?.first { $0.name == name }?.value ?? "" }
        switch parts.path {
        case "/server-info": return (200, DMAP.item("msrv", DMAP.item("mstt", Int32(200)) + DMAP.item("minm", "A library")))
        case "/login":
            guard state.knows.contains(value("pairing-guid")) else { return (503, Data()) }
            opened.append(1_000 + opened.count)
            return (200, DMAP.item("mlog", DMAP.item("mstt", Int32(200)) + DMAP.item("mlid", Int32(opened.last ?? 0))))
        case "/ctrl-int/1/playqueue-contents":
            guard let session = Int(value("session-id")), session > 0, opened.contains(session) else { return (403, Data()) }
            return state.answersWith ?? (200, MusicsQueue.answer(parts: state.parts, tracks: state.tracks))
        default: return (404, Data())
        }
    }
}
