// SPDX-License-Identifier: GPL-3.0-only
import Combine
import CoreGraphics
import Foundation
import ImageIO
@_exported import RemoteTestSupport
import Testing
import UniformTypeIdentifiers
@testable import RemoteModel
@testable import RemoteRules

/// A remote in a test's hands: its device, the controller that every screen shows, and the helper's part of what the two say.
final class HandRemote {
    let device: HandDevice
    private(set) var controller: Controller
    /// The session's connection.
    private(set) var line: HandLine
    /// How often the screens were told that there is something else to show.
    private(set) var told = 0

    private var telling: AnyCancellable?
    /// The requests that were answered, or are not waited for any more, by their `id`.
    private var over: Set<Int> = []

    init(_ device: HandDevice = HandDevice()) {
        self.device = device
        (controller, line) = Self.start(on: device)
        listen()
    }

    deinit {
        // What is still being written is written first, so that the device's folder goes for good.
        let written = DispatchSemaphore(value: 0)
        controller.keeper.then { written.signal() }
        written.wait()
    }

    /// The session makes its connection when it is first needed. That is now, so that it is the first one made.
    private static func start(on device: HandDevice) -> (Controller, HandLine) {
        let controller = Controller(device.surroundings)
        _ = controller.session
        return (controller, device.lines[device.lines.count - 1])
    }

    private func listen() { telling = controller.objectWillChange.sink { [unowned self] in told += 1 } }

    /// The app is closed once it has nothing to write any more, and is started again on the same device.
    func startAgain() async {
        await written()
        controller.hidden()
        (controller, line) = Self.start(on: device)
        over = []
        listen()
    }

    /// Waits until what the controller handed to the queue for its files is done, and what came of it has been taken. A picture
    /// is read on that queue, and may be written there once it was taken, so this waits for both.
    func written() async {
        for _ in 0..<2 {
            await withCheckedContinuation { done in controller.keeper.then { DispatchQueue.main.async { done.resume() } } }
        }
    }

    // MARK: The clock

    func pass(_ millis: Int) { device.clock.pass(millis) }

    // MARK: The connection

    /// The app comes on show, and the helper answers its hello with this state.
    func connect(_ state: Playing? = Playing()) {
        controller.shown()
        greet(state)
    }

    /// The connection is there, and the helper answers the hello on it. What was asked on an earlier one is over.
    func greet(_ state: Playing? = Playing()) {
        line.hear(.opened)
        passOver()
        var hello: JSONObject = ["id": .whole(line.lastID), "ok": true, "helper": "0.3.4", "protocols": [0]]
        hello["state"] = state.map { .object($0.fields) }
        line.hear(hello)
    }

    /// The connection ends, and nobody has said why.
    func lose() { line.hear(.closed(nil)) }

    /// The connection ends, and is made again at the first try.
    func reconnect(_ state: Playing? = Playing()) {
        lose()
        pass(500)
        greet(state)
    }

    // MARK: What the helper hears and says

    private var sent: [JSONObject] { line.sent.compactMap { JSON(parsing: $0)?.asObject } }

    /// The requests of this type that have no answer yet, in the order they came. `with` names fields they are to have.
    func asked(_ type: String, _ with: JSONObject = [:]) -> [JSONObject] {
        sent.filter { one in
            one.text("type") == type && !over.contains(one.whole("id") ?? 0) && with.allSatisfy { one[$0.key] == $0.value }
        }
    }

    /// What was asked until now is not waited for. What is asked from here on is.
    func passOver() { over.formUnion(sent.compactMap { $0.whole("id") }) }

    /// The helper does what the oldest request of this type asks, and these are the fields of its answer.
    func answer(_ type: String, _ fields: JSONObject = [:], to with: JSONObject = [:], _ here: SourceLocation = #_sourceLocation) {
        reply(type, with, fields.merging(["ok": true]) { $1 }, here)
    }

    /// The helper does not do what the oldest request of this type asks, and says why.
    func refuse(
        _ type: String, _ code: String, _ message: String, retryAfter: Int? = nil, to with: JSONObject = [:],
        _ here: SourceLocation = #_sourceLocation
    ) {
        var fields: JSONObject = ["ok": false, "error": .text(code), "message": .text(message)]
        fields["retryAfter"] = retryAfter.map(JSON.whole)
        reply(type, with, fields, here)
    }

    /// The helper was built before there was such a request.
    func doesNotKnow(_ type: String, to with: JSONObject = [:], _ here: SourceLocation = #_sourceLocation) {
        refuse(type, Errors.badRequest, "\(RemoteError.unknownRequest) \"\(type)\".", to: with, here)
    }

    private func reply(_ type: String, _ with: JSONObject, _ fields: JSONObject, _ here: SourceLocation) {
        guard let id = asked(type, with).first?.whole("id") else {
            Issue.record("Nothing of the type \(type) waits for an answer.", sourceLocation: here)
            return
        }
        over.insert(id)
        line.hear(fields.merging(["id": .whole(id)]) { $1 })
    }

    /// The helper sends a state.
    func tell(_ state: Playing) { line.hear(state.fields.merging(["type": "state"]) { $1 }) }

    /// The helper tells how it goes with the choice that was sent last.
    func stage(_ stage: String, _ more: JSONObject = [:]) {
        let request = sent.last { ["play", "playShuffled"].contains($0.text("type")) }?.whole("id") ?? 0
        line.hear(["type": "play", "request": .whole(request), "stage": .text(stage)].merging(more) { $1 })
    }
}

extension Controller {
    // What the list in front shows.
    var found: [Entry]? { finding.lines }
    var foundAlbums: [Entry]? { finding.albums }
    var foundArtists: [Entry]? { finding.artists }
    var searchSaid: String? { finding.said }
    var searchFailed: Bool { finding.failed }
    var shelfSaid: Said? { said(on: shelf) }
}

/// What Music is doing, as these tests have the helper tell it. Every title and name here and below is made up.
struct Playing {
    /// Nil when Music has no track.
    var title: String? = "First Song"
    var artist = "The Made-up Quartet"
    var album = "A Made-up Album"
    /// The helper's name for the track's picture.
    var picture: String? = "track-1"
    var favorite: Bool? = false
    /// Where Music has the track, and how long it is, in seconds.
    var position: Double?
    var duration: Double?
    /// When the helper read that, by its own clock.
    var readAt: String?
    var player = "playing"
    /// What Music turns the track down or up to, in percent, and whether a station plays.
    var level: Int?
    var station: Bool?
    var running = true
    var shuffle = false
    var repeats = "off"
    var notices: [String] = []
    /// Nil from a helper built before it opened Music.
    var canOpen: Bool?
    /// What RateCue says of the device. Nil where it has none chosen.
    var device: JSONObject?

    static let nothing = Playing(title: nil, player: "stopped")
    /// Music is not open at the Mac.
    static let closed = Playing(title: nil, player: "stopped", running: false)
    /// The same, and the helper opens it when it is asked.
    static let closedAndCanOpen = Playing(title: nil, player: "stopped", running: false, canOpen: true)
    /// Music did not answer the helper's last look, so the state has nothing of it.
    static let unanswered = Playing(title: nil, player: "stopped", notices: [Notices.musicNotAnswering])
    static let second = Playing(title: "Second Song", picture: "track-2")
    static let ofAnotherAlbum = Playing(title: "A Far Song", album: "Another Made-up Album", picture: "track-9")

    var fields: JSONObject {
        var music: JSONObject = [
            "running": .flag(running), "allowed": true, "player": .text(player), "volume": 100, "shuffle": .flag(shuffle), "repeat": .text(repeats)
        ]
        music["canOpen"] = canOpen.map(JSON.flag)
        music["soundCheckLevel"] = level.map(JSON.whole)
        music["station"] = station.map(JSON.flag)
        var state: JSONObject = ["music": .object(music), "format": ["available": false], "notices": .list(notices.map(JSON.text))]
        if let title {
            var track: JSONObject = ["title": .text(title), "artist": .text(artist), "album": .text(album), "from": "catalog"]
            track["artwork"] = picture.map(JSON.text)
            track["favorite"] = favorite.map(JSON.flag)
            track["position"] = position.map(JSON.number)
            track["positionAt"] = readAt.map(JSON.text)
            track["duration"] = duration.map(JSON.number)
            state["track"] = .object(track)
        }
        state["device"] = device.map(JSON.object)
        return state
    }
}

/// Lines of a list, as the helper gives them.
enum Listed {
    /// A song of Apple Music. With no `cover` its line names none.
    static func song(_ title: String, _ number: Int = 1, on album: String = "A Made-up Album", cover: String? = nil) -> JSONObject {
        var line: JSONObject = [
            "kind": "song", "title": .text(title), "artist": "The Made-up Quartet", "album": .text(album), "trackNumber": .whole(number),
            "item": ["source": "catalog", "albumId": 100, "trackId": .whole(100 + number)]
        ]
        line["artwork"] = cover.map(JSON.text)
        return line
    }

    static func album(_ title: String, _ id: Int = 100) -> JSONObject {
        [
            "kind": "album", "title": .text(title), "artist": "The Made-up Quartet", "trackCount": 3,
            "item": ["source": "catalog", "albumId": .whole(id)]
        ]
    }

    static func artist(_ name: String) -> JSONObject {
        ["kind": "artist", "title": .text(name), "artist": "", "item": ["source": "catalogArtist", "artistId": 7]]
    }

    static func playlist(_ title: String, _ id: String = "A1", tracks: Int = 12, takes: Bool = false) -> JSONObject {
        [
            "kind": "playlist", "title": .text(title), "artist": "", "trackCount": .whole(tracks), "takesTracks": .flag(takes),
            "item": ["source": "playlist", "playlistId": .text(id)]
        ]
    }

    /// An artist, an album, a genre or a composer of the listener's library.
    static func part(_ kind: String, _ title: String) -> JSONObject {
        ["kind": .text(kind), "title": .text(title), "artist": "", "item": ["source": "librarySet", kind: .text(title)]]
    }
}

extension Entry {
    /// A line as the app has read it.
    static func read(_ line: JSONObject) -> Entry { Entry(line)! }
}

extension JSON: ExpressibleByBooleanLiteral, ExpressibleByFloatLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(booleanLiteral value: Bool) { self = .flag(value) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(arrayLiteral elements: JSON...) { self = .list(elements) }
    public init(dictionaryLiteral elements: (String, JSON)...) { self = .object(Dictionary(uniqueKeysWithValues: elements)) }
}

/// A small picture in one color.
enum Drawn {
    static func bytes(_ color: Int, side: Int = 4, as type: UTType = .png) -> Data {
        let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        func part(_ shift: Int) -> CGFloat { CGFloat(color >> shift & 0xFF) / 255 }
        context.setFillColor(red: part(16), green: part(8), blue: part(0), alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        let data = NSMutableData()
        let file = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(file, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(file))
        return data as Data
    }

    /// The fields of an answer that has these bytes for its picture.
    static func sent(_ bytes: Data) -> JSONObject { ["mime": "image/png", "data": .text(bytes.base64EncodedString())] }
    static func sent(_ color: Int, side: Int = 4) -> JSONObject { sent(bytes(color, side: side)) }
}

/// Waits until something is so, for what is done on a queue of its own. False when it was not so within ten seconds.
@MainActor func soon(_ so: () -> Bool) async -> Bool {
    for _ in 0..<2_000 {
        if so() { return true }
        try? await Task.sleep(nanoseconds: 5_000_000)
    }
    return so()
}
