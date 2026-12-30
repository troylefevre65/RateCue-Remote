// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import RemoteCore

/// The key by which Music knows the helper for one of its remotes. The helper makes it when it is
/// paired with Music at the Mac, and whoever has it can control that Music over the network. So it
/// is in a file beside the helper's other keys, which only this account can read.
public struct MusicRemoteKey: Codable, Equatable, Sendable {
    /// 16 hexadecimal digits.
    public let pairingGuid: String

    public init?(pairingGuid: String) {
        guard Self.isOne(pairingGuid) else { return nil }
        self.pairingGuid = pairingGuid.uppercased()
    }

    static func isOne(_ text: String) -> Bool {
        text.count == 16 && text.contains { $0 != "0" }
            && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("A"..."F").contains($0) || ("a"..."f").contains($0) }
    }

    public static var url: URL { HelperFile.folder.appendingPathComponent("music-remote.json") }

    /// The key that is kept. Nil when there is none, or a file that holds no such key.
    public static func read(from url: URL = MusicRemoteKey.url) -> MusicRemoteKey? {
        guard let data = try? Data(contentsOf: url), let kept = try? JSONDecoder().decode(MusicRemoteKey.self, from: data) else { return nil }
        return MusicRemoteKey(pairingGuid: kept.pairingGuid)
    }

    public func write(to url: URL = MusicRemoteKey.url) throws {
        try HelperFile.writePrivately(try JSONEncoder().encode(self), to: url)
    }
}

/// Music's own Remote service, asked for four things: what Music has lined up, the picture of the
/// track that plays, the numbers that the library's albums have in Apple's store, and to go straight
/// to a track of what is lined up.
///
/// It is the service Apple's Remote app controls Music by. Apple has not published it, and what is
/// known of it in public goes by the name DACP. Music's scripting has no queue, and the list in
/// Music's window has to stand open to be read, so this is where the helper has the queue from.
/// Music's scripting has a picture, which can be another track's: `PlayingPictureReading` has that.
/// And it goes on by one track at a time: `LinedUpPlaying` has what this service does instead. It has
/// no number of Apple's for any track: `LibraryNumbers` has what this service knows of the library's.
///
/// One request changes something, and it is sent for a track somebody chose at a remote. Otherwise
/// the helper asks what the service is, says which of Music's remotes it is, and asks for the list,
/// for what plays and its picture, or for the library's tracks. It asks on the loopback of its own
/// Mac, so no request of it is on the network.
///
/// Used from two queues. The library's tracks are asked for on one of their own, since a large library
/// can take Music long. Both ask in one session, because Music has one for each of its remotes, and a
/// second login would end the first.
public final class MusicsRemoteService: UpNextReading, PlayingPictureReading, LinedUpPlaying, LibraryNumbering {
    /// How it reaches Music. The tests hand it a Music of their own.
    public struct Ways {
        /// Music's process, and nil when Music is not open.
        public var process: () -> pid_t?
        /// The key Music knows the helper by, read each time it is needed.
        public var key: () -> MusicRemoteKey?
        public var ports: (pid_t) -> [UInt16]
        public var get: (_ port: UInt16, _ path: String) throws -> Loopback.Answer

        public init(
            process: @escaping () -> pid_t?, key: @escaping () -> MusicRemoteKey? = { MusicRemoteKey.read() },
            ports: @escaping (pid_t) -> [UInt16] = Loopback.portsListenedOn(by:),
            get: @escaping (UInt16, String) throws -> Loopback.Answer = MusicsRemoteService.ask
        ) {
            self.process = process
            self.key = key
            self.ports = ports
            self.get = get
        }
    }

    private let ways: Ways
    /// Held while the service is looked for and a session is opened, and not while a question waits
    /// for its answer.
    private let lock = NSLock()
    // Under the lock.
    /// Where Music's service was last found, and in which run of Music.
    private var place: (process: pid_t, port: UInt16)?
    /// The session Music opened for the helper, and with which key.
    private var session: (number: Int64, key: MusicRemoteKey)?

    public init(ways: Ways) { self.ways = ways }

    /// One question to Music's service. The header is the one every remote sends with its questions.
    /// A library's tracks are given longer, since nobody waits for them, and may take more room: 255
    /// came within 7 milliseconds in 56 KB, which is some 220 bytes for each, and there are libraries
    /// of more than 100,000.
    public static func ask(port: UInt16, path: String) throws -> Loopback.Answer {
        let bounds = bounds(of: path)
        return try Loopback.get(port: port, path: path, headers: ["Viewer-Only-Client": "1"], within: bounds.within, most: bounds.most)
    }

    /// How many seconds the answer at this path is waited for, and how many bytes of it are read.
    static func bounds(of path: String) -> (within: Double, most: Int) {
        path.hasPrefix("/databases/") ? (30, mostOfALibrary) : (3, Loopback.mostBytes)
    }

    /// The most that is read of the answer with the library's tracks, for some 290,000 of them.
    static let mostOfALibrary = 64 * 1_024 * 1_024

    public func upNext() throws -> UpNext {
        let answer = try answered { "/ctrl-int/1/playqueue-contents?span=\(UpNext.most)&session-id=\($0)" }
        guard answer.status == 200 else { throw UpNextFailure.noAnswer("Music answered \(answer.status) when asked for its queue") }
        guard let list = UpNext(playQueueContents: answer.body) else {
            throw UpNextFailure.noAnswer("Music's answer of \(answer.body.count) bytes could not be read")
        }
        return list
    }

    /// Music is asked for the whole library: it does not heed a `query` for some of its tracks.
    public func libraryNumbers() throws -> LibraryNumbers {
        let bases = try answered { "/databases?session-id=\($0)" }
        guard bases.status == 200, let database = LibraryNumbers.database(in: bases.body) else {
            throw UpNextFailure.noAnswer("Music named no library, and answered \(bases.status)")
        }
        let answer = try answered { "/databases/\(database)/items?type=music&meta=\(LibraryNumbers.fields)&session-id=\($0)" }
        guard answer.status == 200 else { throw UpNextFailure.noAnswer("Music answered \(answer.status) when asked for the library's tracks") }
        guard let numbers = LibraryNumbers(database: database, items: answer.body) else {
            throw UpNextFailure.noAnswer("Music's answer of \(answer.body.count) bytes could not be read")
        }
        return numbers
    }

    /// The answer with the picture does not say whose it is. So the service is asked what it plays
    /// before and after, and the picture is given when it was `track` both times.
    public func playingPicture(of track: TrackInfo) throws -> PictureTiming.Answer {
        guard try plays(track) else { return .otherTrack }
        let side = Wire.pictureSizes.upperBound
        let answer = try answered { "/ctrl-int/1/nowplayingartwork?mw=\(side)&mh=\(side)&session-id=\($0)" }
        guard try plays(track) else { return .otherTrack }
        switch answer.status {
        case 200 where !answer.body.isEmpty: return .picture(answer.body)
        case 200, 204, 404: return .none
        default: return .failed(answer.status)
        }
    }

    /// It is asked what plays, which it answers at once to a remote it knows.
    public func canPlayFurtherOn() -> Bool {
        (try? answered { "/ctrl-int/1/playstatusupdate?revision-number=0&session-id=\($0)" })?.status == 200
    }

    /// The request Apple's Remote sends when a line of Up Next is tapped, with the line's place. On
    /// Dec 25, 2026 the Hi-Fi Mac's Music answered it 204 within 20 ms, with nothing in the answer,
    /// and was on the track 0.3 to 0.6 seconds later.
    public func play(furtherOnBy places: Int) throws -> Bool {
        let answer = try answered { "/ctrl-int/1/playqueue-edit?command=playnow&index=\(places)&session-id=\($0)" }
        return (200..<300).contains(answer.status)
    }

    /// Whether the service says that it plays `track`. In its answer, `cmst`, the title is `cann`
    /// and the album `canl`, and there is neither when nothing plays. Asked with the number 0 it
    /// answers at once, and with the number of its last answer it would wait for a change.
    private func plays(_ track: TrackInfo) throws -> Bool {
        let answer = try answered { "/ctrl-int/1/playstatusupdate?revision-number=0&session-id=\($0)" }
        guard answer.status == 200 else { throw UpNextFailure.noAnswer("Music answered \(answer.status) when asked what it plays") }
        guard let now = DMAP.items(in: answer.body)?["cmst"]?.items else {
            throw UpNextFailure.noAnswer("Music's answer of \(answer.body.count) bytes could not be read")
        }
        return track.goes(by: now["cann"]?.text ?? "", on: now["canl"]?.text ?? "")
    }

    /// The answer to what `path` makes of the number of the helper's session.
    private func answered(_ path: (Int64) -> String) throws -> Loopback.Answer {
        // A session ends when it has not been used for a while, and with Music. Music says so only
        // when it is asked something in it, so that is asked again in a new one, once.
        for _ in 0..<2 {
            let (port, number) = try lock.withLock { try opened() }
            guard let answer = try? ways.get(port, path(number)) else { throw lock.withLock { gone() } }
            guard answer.status == 403 || answer.status == 503 else { return answer }
            // The other queue may have opened a new one meanwhile.
            lock.withLock { if session?.number == number { session = nil } }
        }
        throw UpNextFailure.noAnswer("Music opened a session and did not answer in it")
    }

    /// Where Music's service is, and the number of the helper's session in it. Under the lock, as
    /// what follows here is.
    private func opened() throws -> (port: UInt16, session: Int64) {
        guard let process = ways.process() else {
            place = nil
            session = nil
            throw UpNextFailure.musicNotOpen
        }
        guard let key = ways.key() else {
            session = nil
            throw UpNextFailure.notPaired
        }
        if place?.process != process {
            place = nil
            session = nil
        }
        let port = try port(of: process)
        return (port, try session(at: port, with: key))
    }

    /// Whatever was at the port may be gone. The next asking looks for it afresh.
    private func gone() -> UpNextFailure {
        place = nil
        session = nil
        return .noAnswer("Music's Remote service did not answer")
    }

    /// The port Music's service is at. The system chooses it each time Music is opened.
    private func port(of process: pid_t) throws -> UInt16 {
        if let place { return place.port }
        for port in ways.ports(process) {
            guard let answer = try? ways.get(port, "/server-info"), answer.status == 200,
                  DMAP.items(in: answer.body)?.first?.code == "msrv" else { continue }
            place = (process, port)
            return port
        }
        throw UpNextFailure.noAnswer("Music's Remote service was not found at any port Music listens on")
    }

    private func session(at port: UInt16, with key: MusicRemoteKey) throws -> Int64 {
        if let session, session.key == key { return session.number }
        session = nil
        guard let answer = try? ways.get(port, "/login?pairing-guid=0x\(key.pairingGuid)") else { throw gone() }
        // Music refuses a remote it does not know, and says no more than that.
        guard answer.status == 200 else { throw UpNextFailure.notPaired }
        guard let number = DMAP.items(in: answer.body)?["mlog"]?.items?["mlid"]?.number else {
            throw UpNextFailure.noAnswer("Music opened no session that could be read")
        }
        session = (number, key)
        return number
    }
}
