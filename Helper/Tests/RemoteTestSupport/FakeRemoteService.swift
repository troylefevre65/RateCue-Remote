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
    /// Which track of which database a line is, as OwnTone's source has it. It was not seen yet.
    public typealias InLibrary = (database: Int32, item: Int32)

    /// Which track a line is, as Music wrote it for those of a station and of an album of the catalog:
    /// a count from 1000 on in the last of four numbers, and nothing in the others. `library` has the
    /// lines, by their places, that are tracks of the library.
    public static func answer(parts: [Part], tracks: [Track], library: [Int: InLibrary] = [:]) -> Data {
        let listed = parts.map { part in
            DMAP.item("mlit", DMAP.item("ceQk", part.kind) + DMAP.item("ceQi", Int32(part.first)) + DMAP.item("ceQm", Int32(part.count)))
        }
        let lines = tracks.enumerated().map { number, track in
            let which: [Int32] = library[track.place].map { [$0.database, 1, Int32(track.place), $0.item] } ?? [0, 0, 0, Int32(1_000 + number)]
            let fields: [Data] = [
                DMAP.item("ceQs", numbers(which)), DMAP.item("ceQn", track.title), DMAP.item("ceQr", track.artist),
                DMAP.item("ceQa", track.album), DMAP.item("ceQg", "Jazz"), DMAP.item("cmmk", Int32(1)), DMAP.item("astm", Int32(324_500)),
                DMAP.item("casc", Int8(1)), DMAP.item("caks", Int8(6)), DMAP.item("casa", Int32(1)), DMAP.item("ceQI", Int32(track.place + 1))
            ]
            return DMAP.item("mlit", fields.reduce(Data(), +))
        }
        let listing = DMAP.item("ceQS", listed.reduce(Data(), +)) + lines.reduce(Data(), +)
        return DMAP.item("ceQR", DMAP.item("mstt", Int32(200)) + DMAP.item("mtco", Int32(50)) + DMAP.item("mrco", Int32(tracks.count))
            + DMAP.item("ceQu", Int8(0)) + DMAP.item("mlcl", listing) + DMAP.item("apsm", Int8(0)) + DMAP.item("aprm", Int8(0)))
    }

    /// Four numbers in sixteen bytes, the highest byte of each first.
    public static func numbers(_ four: [Int32]) -> Data {
        four.reduce(Data()) { data, number in data + withUnsafeBytes(of: number.bigEndian) { Data($0) } }
    }
}

/// What Music's Remote service answers about the library, in the form Music 1.7.3 gave it at the
/// Hi-Fi Mac on Dec 26, 2026.
public enum MusicsLibrary {
    /// `album` is the album's number in Apple's store, and nil for a track that has none.
    public typealias Track = (item: Int32, title: String, artist: String, album: String, albumID: UInt32?)

    /// The answer to `/databases`, with the library as the one of the kind 1.
    public static func databases(_ listed: [(number: Int32, kind: Int32)] = [(61, 1)]) -> Data {
        let lines = listed.map { DMAP.item("mlit", DMAP.item("miid", $0.number) + DMAP.item("mdbk", $0.kind) + DMAP.item("minm", "A library")) }
        return DMAP.item("avdb", header(lines.count) + DMAP.item("mlcl", lines.reduce(Data(), +)))
    }

    /// The answer to `/databases/<n>/items`. A track that did not come from Apple has 0 for a number.
    public static func items(_ tracks: [Track]) -> Data {
        let lines = tracks.reduce(into: Data()) { lines, track in
            lines.append(DMAP.item("mlit", DMAP.item("miid", track.item) + DMAP.item("minm", track.title) + DMAP.item("asar", track.artist)
                + DMAP.item("asal", track.album) + DMAP.item("aePI", track.albumID ?? 0)))
        }
        return DMAP.item("adbs", header(tracks.count) + DMAP.item("mlcl", lines))
    }

    private static func header(_ count: Int) -> Data {
        DMAP.item("mstt", Int32(200)) + DMAP.item("muty", Int8(0)) + DMAP.item("mtco", Int32(count)) + DMAP.item("mrco", Int32(count))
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
        /// The library's tracks, and what the question for them is answered with in place of them, when set.
        public var library: [MusicsLibrary.Track] = []
        public var libraryAnswersWith: (status: Int, body: Data)?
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
        case "/databases":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            return (200, MusicsLibrary.databases())
        case "/databases/61/items":
            guard let session = Int(value("session-id")), sessions.values.contains(session) else { return (403, Data()) }
            return state.libraryAnswersWith ?? (200, MusicsLibrary.items(state.library))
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
