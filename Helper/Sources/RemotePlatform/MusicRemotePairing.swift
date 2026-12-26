// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import CryptoKit
import dnssd
import Foundation
import Network
import RemoteCore

/// Makes the helper one of Music's remotes, which Music has to know it for before it says what it
/// has lined up. It is done once at a Mac, with the person at it.
///
/// A remote that is not paired announces itself, and Music lists it below Devices in its sidebar.
/// The person selects it there and types the four digits the remote shows. Music then asks the
/// remote for its key, with a mark that only the right digits make, and keeps the key. From then on
/// it knows the remote by it.
///
/// All of it stays on the Mac: the helper announces itself to this Mac alone, and answers on the
/// loopback alone, so that no other device sees it or can take its place.
///
/// The announcement does not go while somebody is at work in Music. Music 1.7.3 crashes when a remote
/// goes while a key or a mouse button is held down there, or while an alert of its own stands: it
/// takes the remote off its list twice. It sends the digits off while the key of the fourth is still
/// down, and throws away the key it was given when the remote is gone before it has looked at it.
/// The key held down was met at the development Mac on Dec 25, 2026, with an announcement that went
/// as soon as Music had the key. The rest is from Music's crash report and its program file.
///
/// Nothing here reaches the second way to the same crash. Once Music has stored the key it takes
/// the remote off its list itself, when the OK of the page it then shows is pressed, and an
/// announcement that goes changes nothing any more. Pressed with Return, that is a remote that goes
/// while a key is down. `MusicPairingWords` has what whoever shows the passcode says about it.
public final class MusicRemotePairing: MusicPairing, @unchecked Sendable {
    public enum Failure: Error, Equatable {
        /// The helper could not listen for Music, or could not announce itself.
        case notOpened(String)
    }

    public var passcode: String { queue.sync { digits } }
    public let name: String
    /// How many wrong tries end the pairing.
    public static let mostTries = 5

    /// The key Music is given, and knows the helper by afterwards.
    let key: MusicRemoteKey
    /// What the announcement has and the mark is made with. It is no secret.
    let sign: String
    private let keep: (MusicRemoteKey) throws -> Void
    private let queue = DispatchQueue(label: "org.ratecue.remote.music-pairing")
    // From here on owned by the queue.
    private var digits: String
    private var listener: NWListener?
    private var announced: (service: DNSServiceRef, word: Word)?
    private var wrongTries = 0
    /// How often it was opened and taken back. What one of them left to be done later is not done
    /// once there was another.
    private var turns = 0
    /// When Music last asked for the key, with whatever digits. Nil until it has.
    private var askedAt: Double?
    /// When the announcement goes, once it is to go. In seconds.
    struct Leaving {
        /// So long after Music last asked for the key.
        var afterAQuestion = 5.0
        /// So long after a key or a mouse button last went down at this Mac, in any program.
        var afterAPress = 2.0
        /// And no later than this for the presses: somebody may be writing for an hour. An alert has
        /// no such limit, since nothing gets better in Music while it stands.
        var within = 60.0
    }

    var leaving = Leaving()
    /// Seconds since a key or a mouse button last went down at this Mac, and none while a button is
    /// held. macOS gives it to every program, with no permission asked.
    var secondsSincePress: () -> Double = {
        if [CGMouseButton.left, .right, .center].contains(where: { CGEventSource.buttonState(.combinedSessionState, button: $0) }) { return 0 }
        return [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }
    var musicShowsAnAlert: () -> Bool = { MusicAlert.isShownByMusic }
    /// What is told when it is over. Nil once it was told, and once it was taken back.
    private var ended: ((Bool) -> Void)?

    /// What macOS says of the announcement, which comes after it was taken.
    private final class Word {
        let came = DispatchSemaphore(value: 0)
        var error = DNSServiceErrorType(kDNSServiceErr_NoError)
    }

    /// The kind of service a remote announces itself as, by which Music finds it.
    static let kind = "_touch-remote._tcp"

    /// `keep` puts the key where the helper finds it. Music is given no key that could not be kept.
    public init(name: String = "RateCue Remote", keep: @escaping (MusicRemoteKey) throws -> Void = { try $0.write() }) throws {
        self.name = name
        self.keep = keep
        digits = Self.newDigits()
        sign = String(try HelperFile.newToken().prefix(16)).uppercased()
        guard let key = MusicRemoteKey(pairingGuid: String(try HelperFile.newToken().prefix(16))) else { throw Failure.notOpened("no key could be made") }
        self.key = key
    }

    /// Four digits, and others than the ones given.
    private static func newDigits(otherThan last: String = "") -> String {
        while true {
            let digits = String(format: "%04d", Int.random(in: 0...9_999))
            if digits != last { return digits }
        }
    }

    /// The mark Music makes of the digits that were typed: the MD5 of the announcement's sign and
    /// the digits, each digit followed by a zero byte, as 32 hexadecimal digits.
    static func mark(sign: String, digits: String) -> String {
        var bytes = Data(sign.utf8)
        for digit in digits.utf8 { bytes.append(contentsOf: [digit, 0]) }
        return Insecure.MD5.hash(data: bytes).map { String(format: "%02X", $0) }.joined()
    }

    /// True for the question Music asks once the right passcode was typed.
    private func isRight(_ path: String) -> Bool {
        guard let parts = URLComponents(string: path), parts.path == "/pair",
              let given = parts.queryItems?.first(where: { $0.name == "pairingcode" })?.value else { return false }
        return given.uppercased() == Self.mark(sign: sign, digits: digits)
    }

    /// What gives Music the key.
    private var answer: Data {
        DMAP.item("cmpa", DMAP.item("cmpg", UInt64(key.pairingGuid, radix: 16) ?? 0) + DMAP.item("cmnm", name) + DMAP.item("cmty", "iPod"))
    }

    public func open(ended: @escaping (Bool) -> Void) throws { try open(as: Self.kind, ended: ended) }

    /// Listens for Music and announces the helper as `kind`. The tests announce nothing, or a kind
    /// Music does not look for, and leave the Music on this Mac alone. The port is what was listened on.
    ///
    /// One that was taken back and still stands in Music's sidebar goes on standing there, and takes
    /// the new digits.
    @discardableResult
    func open(as kind: String?, ended: @escaping (Bool) -> Void) throws -> UInt16 {
        let standing = queue.sync { () -> UInt16? in
            turns += 1
            wrongTries = 0
            self.ended = ended
            return listener?.port?.rawValue
        }
        if let standing { return standing }
        let parameters = NWParameters.tcp
        // Both of the loopback's addresses reach it, since Music takes either, and no other does.
        parameters.requiredInterfaceType = .loopback
        let listener = try NWListener(using: parameters)
        let started = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready, .failed, .cancelled: started.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.take(connection) }
        listener.start(queue: queue)
        guard started.wait(timeout: .now() + 5) == .success, case .ready = listener.state, let port = listener.port?.rawValue else {
            listener.cancel()
            throw Failure.notOpened("no port could be listened on")
        }
        queue.sync { self.listener = listener }
        if let kind {
            do {
                try announce(as: kind, port: port)
            } catch {
                // Music has not seen it, so it goes at once.
                queue.sync {
                    self.ended = nil
                    takeBack()
                }
                throw error
            }
        }
        return port
    }

    public func close() {
        queue.sync {
            ended = nil
            digits = Self.newDigits(otherThan: digits)
            turns += 1
            leave(turns, within: Clocks.continuous() + leaving.within)
        }
    }

    /// Takes the announcement back as soon as Music can bear it, unless it was opened again before
    /// that. On the queue.
    private func leave(_ turn: Int, within latest: Double) {
        guard turn == turns else { return }
        let now = Clocks.continuous()
        let asked = askedAt.map { $0 + leaving.afterAQuestion - now } ?? 0
        let pressed = min(leaving.afterAPress - secondsSincePress(), latest - now)
        let wait = max(asked, pressed, musicShowsAnAlert() ? leaving.afterAPress : 0)
        guard wait <= 0 else {
            // Held until then, since whoever closed it has no more use for it.
            return queue.asyncAfter(deadline: .now() + wait) { self.leave(turn, within: latest) }
        }
        takeBack()
    }

    /// On the queue.
    private func takeBack() {
        if let announced { DNSServiceRefDeallocate(announced.service) }
        announced = nil
        listener?.cancel()
        listener = nil
    }

    /// Says how it ended, once. On the queue.
    private func end(_ added: Bool) {
        ended?(added)
        ended = nil
    }

    /// The announcement, as a remote makes it: `Pair` has the sign, and `DvNm` the name Music shows.
    static func record(sign: String, name: String) -> Data {
        var record = Data()
        for field in ["DvNm=\(name)", "RemV=10000", "DvTy=iPod", "RemN=Remote", "txtvers=1", "Pair=\(sign)"] {
            let bytes = Array(field.utf8.prefix(255))
            record.append(UInt8(bytes.count))
            record.append(contentsOf: bytes)
        }
        return record
    }

    private func announce(as kind: String, port: UInt16) throws {
        let record = Self.record(sign: sign, name: name)
        let word = Word()
        var service: DNSServiceRef?
        let error = record.withUnsafeBytes {
            DNSServiceRegister(
                &service, 0, kDNSServiceInterfaceIndexLocalOnly, String((sign + sign + sign).prefix(40)), kind, nil,
                "localhost.", port.bigEndian, UInt16(record.count), $0.baseAddress,
                { _, _, error, _, _, _, context in
                    guard let context else { return }
                    let word = Unmanaged<Word>.fromOpaque(context).takeUnretainedValue()
                    word.error = error
                    word.came.signal()
                }, Unmanaged.passUnretained(word).toOpaque()
            )
        }
        guard error == kDNSServiceErr_NoError, let service else { throw Failure.notOpened("macOS did not take the announcement (\(error))") }
        // Kept until the announcement is taken back, since macOS may have more to say of it.
        queue.sync { announced = (service, word) }
        DNSServiceSetDispatchQueue(service, queue)
        // macOS refuses one that is not allowed only after it took it. That is said in milliseconds.
        _ = word.came.wait(timeout: .now() + 3)
        let refused = queue.sync { word.error }
        guard refused == kDNSServiceErr_NoError else { throw Failure.notOpened("macOS refused the announcement (\(refused))") }
    }

    // MARK: Music's question, on the queue

    private func take(_ connection: NWConnection) {
        connection.start(queue: queue)
        read(connection, Data())
    }

    private func read(_ connection: NWConnection, _ before: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { [weak self] data, _, ended, error in
            guard let self else { return connection.cancel() }
            let request = before + (data ?? Data())
            guard request.range(of: Data("\r\n\r\n".utf8)) != nil else {
                if ended || error != nil || request.count > 16_384 { return connection.cancel() }
                return self.read(connection, request)
            }
            let words = String(decoding: request, as: UTF8.self).split(separator: "\r\n").first?.split(separator: " ") ?? []
            let path = words.count >= 2 && words[0] == "GET" ? String(words[1]) : ""
            let asksForTheKey = path.hasPrefix("/pair")
            if asksForTheKey { self.askedAt = Clocks.continuous() }
            // What it comes to: true for Music to be given the key, and nil while it goes on.
            var added: Bool?
            if self.ended != nil {
                if self.isRight(path) {
                    added = (try? self.keep(self.key)) != nil
                } else if asksForTheKey {
                    self.wrongTries += 1
                    if self.wrongTries >= Self.mostTries { added = false }
                }
            }
            let body = added == true ? self.answer : Data()
            let head = "HTTP/1.1 \(added == true ? "200 OK" : "404 Not Found")\r\nContent-Type: application/x-dmap-tagged\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in
                connection.cancel()
                if let added { self.end(added) }
            })
        }
    }
}
