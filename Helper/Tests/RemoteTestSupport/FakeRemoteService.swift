// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// An answer of Music's Remote service to `playqueue-contents`, made as Music 1.7.3 made one at the
/// Hi-Fi Mac on Dec 25, 2026.
public enum MusicsQueue {
    public typealias Part = (kind: String, first: Int, count: Int)
    /// `place` is counted as the parts count: 0 for the track that plays. In a track's own line Music
    /// writes one more.
    public typealias Track = (place: Int, title: String, artist: String, album: String)

    public static func answer(parts: [Part], tracks: [Track]) -> Data {
        let listed = parts.map { part in
            DMAP.item("mlit", DMAP.item("ceQk", part.kind) + DMAP.item("ceQi", Int32(part.first)) + DMAP.item("ceQm", Int32(part.count)))
        }
        let lines = tracks.map { track in
            let fields: [Data] = [
                DMAP.item("ceQs", Data(repeating: 1, count: 16)), DMAP.item("ceQn", track.title), DMAP.item("ceQr", track.artist),
                DMAP.item("ceQa", track.album), DMAP.item("ceQg", "Jazz"), DMAP.item("cmmk", Int32(1)), DMAP.item("astm", Int32(324_500)),
                DMAP.item("casc", Int8(1)), DMAP.item("caks", Int8(6)), DMAP.item("casa", Int32(1)), DMAP.item("ceQI", Int32(track.place + 1))
            ]
            return DMAP.item("mlit", fields.reduce(Data(), +))
        }
        let listing = DMAP.item("ceQS", listed.reduce(Data(), +)) + lines.reduce(Data(), +)
        return DMAP.item("ceQR", DMAP.item("mstt", Int32(200)) + DMAP.item("mtco", Int32(50)) + DMAP.item("mrco", Int32(tracks.count))
            + DMAP.item("ceQu", Int8(0)) + DMAP.item("mlcl", listing) + DMAP.item("apsm", Int8(0)) + DMAP.item("aprm", Int8(0)))
    }
}

/// A stand-in for Music's Remote service. It refuses as Music 1.7.3 did on Dec 25, 2026: a login
/// that names no remote it knows with 503, and the queue without a session with 403. It has one
/// session for each remote, and a login of the same remote ends the one before. What it plays is
/// the track at place 0, and its answers to what plays and for the picture are in the form Music
/// gave them in that day. Told to play a line of its list it answers 204 with nothing in it, and is
/// on that track, as Music did that evening.
public final class FakeRemoteService: @unchecked Sendable {
    private let lock = NSLock()
    private var opened = 0
    /// The session of each remote, by the remote's key.
    private var sessions: [String: Int] = [:]
    private var asked: [String] = []
    private var state = State()

    public struct State: Sendable {
        /// The keys of the remotes this Music knows.
        public var knows: Set<String> = []
        public var parts: [MusicsQueue.Part] = [("curr", 0, 1)]
        public var tracks: [MusicsQueue.Track] = [(0, "Blue Rondo À la Turk", "The Dave Brubeck Quartet", "Time Out")]
        /// What the queue is answered with in place of the list, when set.
        public var answersWith: (status: Int, body: Data)?
        /// The picture of the track that plays, and nil when it has none.
        public var picture: Data?
        /// The track it goes on to once it was asked for the picture.
        public var goesOnTo: MusicsQueue.Track?
        /// What the question for what plays is answered with in place of it, when set.
        public var playsAnswersWith: (status: Int, body: Data)?
        /// What it says when it is told to play a line of its list, when it is not to do it.
        public var refusesToGoOnWith: Int?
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
        sessions = [:]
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
            let key = value("pairing-guid")
            guard state.knows.contains(key) else { return (503, Data()) }
            let number = 1_000 + opened
            opened += 1
            sessions[key] = number
            return (200, DMAP.item("mlog", DMAP.item("mstt", Int32(200)) + DMAP.item("mlid", Int32(number))))
        case "/ctrl-int/1/playqueue-contents":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            return state.answersWith ?? (200, MusicsQueue.answer(parts: state.parts, tracks: state.tracks))
        case "/ctrl-int/1/playstatusupdate":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            return state.playsAnswersWith ?? (200, Self.plays(state.tracks.first { $0.place == 0 }))
        case "/ctrl-int/1/playqueue-edit":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            guard value("command") == "playnow", let places = Int(value("index")), places > 0 else { return (400, Data()) }
            if let status = state.refusesToGoOnWith { return (status, Data()) }
            state.tracks = state.tracks.filter { $0.place >= places }.map { ($0.place - places, $0.title, $0.artist, $0.album) }
            return (204, Data())
        case "/ctrl-int/1/nowplayingartwork":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            defer { if let next = state.goesOnTo { state.tracks = [next] } }
            return state.picture.map { (200, $0) } ?? (404, Data())
        default: return (404, Data())
        }
    }

    /// What it says it plays: the words of the track, how long it is and how much of it is left. With
    /// nothing playing it has none of them.
    private static func plays(_ track: MusicsQueue.Track?) -> Data {
        let state = [DMAP.item("mstt", Int32(200)), DMAP.item("cmsr", Int32(3_984)), DMAP.item("caps", Int8(track == nil ? 2 : 4))]
        let words = track.map {
            [DMAP.item("canp", Data(repeating: 0, count: 12) + Data([0, 0, 0x28, 0x56])), DMAP.item("cann", $0.title), DMAP.item("cana", $0.artist),
             DMAP.item("canl", $0.album), DMAP.item("cant", Int32(200_000)), DMAP.item("cast", Int32(324_500))]
        }
        return DMAP.item("cmst", (state + (words ?? [])).reduce(Data(), +))
    }
}
