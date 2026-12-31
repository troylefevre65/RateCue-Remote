// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the demo says of itself.
public enum Demo {
    /// The mark that stands on every screen of it.
    public static let mark = "Demo"
    /// The button on the first screen, what it leads to, and the way back.
    public static let begin = "Try without a Mac"
    public static let beginSaid = "A demo with made-up music. Nothing is played or sent."
    public static let leave = "Leave the demo"
    /// Beside the mark, in a line of its own.
    public static let said = "Made-up music, no Mac"
    /// What Settings says of it.
    public static let about =
        "The music, the covers and the lyrics are made up, and nothing is heard. No Mac is looked for, and nothing is sent. With a Mac and the two free apps for it, this remote controls Apple Music there."
    /// The word for `Format.level`. By it the format has a color of its own: RateCue confirmed none and estimated none.
    static let level = "demo"
    static let certainty = "Made up for the demo. With a Mac, RateCue says here how sure it is."
    static let credit = "Made up for the demo"
    static func nothingFound(_ text: String) -> String { "The demo has eight made-up albums, and nothing in them for \"\(text)\". Try \"light\", \"rain\" or \"night\"." }
    static let unknown = "The demo does not have this. It needs a Mac."
}

extension RemoteState.Format {
    /// True for a format of the demo, which is neither confirmed nor an estimate.
    public var isOfTheDemo: Bool { level == Demo.level }
}

/// The helper of the demo: it answers what a helper on a Mac would, out of made-up music, from within the app.
///
/// It is a connection that goes nowhere. So the session, the rules and every screen are the ones that a real helper has, and what the demo
/// shows is what the app does. It has no input and no output but the covers it is given, asks nobody for anything, and plays nothing: where
/// the music would be is worked out from the clock.
public final class DemoHelper: Line {
    /// A track by its number: that of its album times a hundred, and its place there, from 1.
    typealias Number = Int
    /// How long its answers take. A Mac on the home network is about as quick.
    static let answers = 40, searches = 300
    /// The stages of a choice, by when each comes after it.
    static let stages: [(PlayStage, Int)] = [(.opening, 150), (.starting, 600), (.playing, 1_400)]

    private struct Queued { let number: Number; var putNext = false }

    private let clock: any RunningClock
    private let cover: (_ name: String) -> Data?
    private var heard: ((LineEvent) -> Void)?
    /// What is still to be said on the present connection.
    private var pending: [any Pending] = []
    private var sequence: [any Pending] = []
    private var ends: (any Pending)?

    /// What plays and what comes after it, and what of it has played.
    private var queue: [Queued] = []
    private var at = 0
    /// The order that shuffle is taken back to.
    private var order: [Number] = []
    private var plays = true
    /// Where the track was at `since`.
    private var position = 0.0
    private var since: Int
    private var shuffle = false
    private var repeats = MusicRepeat.off
    private var favorites: Set<Number> = [102]
    private var playlists: [(title: String, tracks: [Number])]

    /// `cover` gives the picture of an album by the name of its cover, such as `tidewater`.
    public init(clock: any RunningClock, cover: @escaping (_ name: String) -> Data?) {
        self.clock = clock
        self.cover = cover
        since = clock.tick()
        playlists = DemoMusic.playlists.map { list in (list.title, list.tracks.compactMap(Self.numbered)) }
        begin(Self.tracks(of: 0), at: 1)
        position = 38
    }

    // MARK: The connection

    public func open(_ heard: @escaping (LineEvent) -> Void) {
        close()
        self.heard = heard
        later(Self.answers) { [weak self] in
            self?.goOn()
            self?.heard?(.opened)
        }
    }

    public func close() {
        heard = nil
        (pending + sequence).forEach { $0.cancel() }
        pending = []
        sequence = []
        ends?.cancel()
        ends = nil
    }

    public func send(_ text: String) -> Bool {
        guard heard != nil, let fields = JSON(parsing: text)?.asObject, let id = fields.whole("id") else { return false }
        let type = fields.text("type") ?? ""
        later(type == "search" ? Self.searches : Self.answers) { [weak self] in
            guard let self else { return }
            goOn()
            var reply = answer(type, fields, id)
            reply["id"] = .whole(id)
            if reply["ok"] == nil { reply["ok"] = .flag(true) }
            say(reply)
            if Self.changes.contains(type) { sayState() }
        }
        return true
    }

    /// What is followed by a state, as something of it may be another now.
    private static let changes: Set<String> = ["transport", "shuffle", "repeat", "favorite", "playNext", "musicVolume"]

    private func later(_ millis: Int, _ act: @escaping () -> Void) { pending.append(clock.after(millis, act)) }
    private func say(_ fields: JSONObject) { heard?(.text(JSON.object(fields).written)) }

    private func sayState() {
        var state = stateNow
        state["type"] = .text("state")
        say(state)
        waitForTheEnd()
    }

    /// The next track comes by itself.
    private func waitForTheEnd() {
        ends?.cancel()
        ends = nil
        guard heard != nil, plays, let left = track.map({ $0.seconds - positionNow }) else { return }
        ends = clock.after(max(1, Int(left * 1_000) + 1)) { [weak self] in
            self?.goOn()
            self?.sayState()
        }
    }

    // MARK: What plays

    private var number: Number? { queue.indices.contains(at) ? queue[at].number : nil }
    private var track: DemoMusic.Track? { number.map(Self.track) }
    private var positionNow: Double { position + (plays ? Double(clock.tick() - since) / 1_000 : 0) }

    private func put(_ position: Double) {
        self.position = position
        since = clock.tick()
    }

    /// Goes on past every track that has ended by now, also while nobody looked.
    private func goOn() {
        while plays, let track, positionNow >= track.seconds {
            let over = positionNow - track.seconds
            if repeats != .one { next() }
            put(plays ? over : 0)
        }
    }

    /// To the track after this one. After the last one it stands at the first, unless everything is repeated.
    private func next() {
        if at + 1 < queue.count { at += 1 } else {
            at = 0
            plays = repeats == .all
        }
        put(0)
    }

    private func begin(_ numbers: [Number], at place: Int = 0) {
        order = numbers
        queue = numbers.map { Queued(number: $0) }
        at = place
        plays = true
        put(0)
        if shuffle { mix() }
    }

    /// The tracks that are still to come in another order, but for those that were put next.
    private func mix() {
        let comes = queue[(at + 1)...]
        queue = queue[...at] + comes.filter(\.putNext) + comes.filter { !$0.putNext }.shuffled()
    }

    private func unmix() {
        let comes = queue[(at + 1)...], rest = comes.filter { !$0.putNext }.map(\.number)
        queue = queue[...at] + comes.filter(\.putNext) + order.filter(rest.contains).map { Queued(number: $0) }
    }

    /// A choice has its stages, as with a Mac, and what plays goes on until the last of them.
    private func choose(_ numbers: [Number], shuffled: Bool, _ id: Int) {
        sequence.forEach { $0.cancel() }
        sequence = Self.stages.map { stage, millis in
            clock.after(millis) { [weak self] in
                guard let self else { return }
                if stage == .playing {
                    begin(shuffled ? numbers.shuffled() : numbers)
                    sayState()
                }
                say(["type": .text("play"), "request": .whole(id), "stage": .text(stage.rawValue)])
            }
        }
    }

    // MARK: The state

    private var stateNow: JSONObject {
        let now = Self.stamp(clock.tick())
        var music: JSONObject = [
            "running": .flag(true), "allowed": .flag(true), "player": .text(plays ? "playing" : "paused"), "volume": .whole(100),
            "shuffle": .flag(shuffle), "repeat": .text(repeats.rawValue)
        ]
        guard let number, let track else {
            music["player"] = .text("stopped")
            return ["at": .text(now), "music": .object(music), "format": .object(["available": .flag(true)]), "notices": .list([])]
        }
        let album = Self.album(of: number)
        return [
            "at": .text(now), "music": .object(music), "notices": .list([]),
            "track": .object([
                "title": .text(track.title), "artist": .text(album.artist), "album": .text(album.title), "duration": .number(track.seconds),
                "position": .number(positionNow), "positionAt": .text(now), "from": .text("catalog"), "artwork": .text(Self.name(number)),
                "favorite": .flag(favorites.contains(number))
            ]),
            // Never confirmed, and with no device beside it: nothing was measured, and there is none.
            "format": .object([
                "available": .flag(true), "text": .text("\(Demo.mark): \(FormatWords.format(album.rateHz, album.bitDepth))"),
                "level": .text(Demo.level), "confirmed": .flag(false), "certainty": .text(Demo.certainty)
            ])
        ]
    }

    // MARK: The answers

    private func answer(_ type: String, _ fields: JSONObject, _ id: Int) -> JSONObject {
        switch type {
        case "hello":
            waitForTheEnd()
            return ["helper": .text("Demo"), "state": .object(stateNow)]
        case "state": return ["state": .object(stateNow)]
        case "transport": return transport(fields)
        case "shuffle":
            shuffle = fields.flag("on") == true
            shuffle ? mix() : unmix()
            return [:]
        case "repeat":
            repeats = fields.text("mode").flatMap(MusicRepeat.init(rawValue:)) ?? .off
            return [:]
        case "musicVolume": return [:]
        case "favorite":
            guard let number, fields.text("ref") == Self.name(number) else { return Self.refusal(Errors.wrongTrack, "Another track plays by now. Nothing was changed.") }
            if fields.flag("on") == true { favorites.insert(number) } else { favorites.remove(number) }
            return [:]
        case "addToPlaylist":
            guard let number, fields.text("ref") == Self.name(number), let list = fields.part("playlist")?.whole("number"), playlists.indices.contains(list) else {
                return Self.refusal(Errors.notAdded, "Another track plays by now. Nothing was added.")
            }
            playlists[list].tracks.append(number)
            return ["addedToLibrary": .flag(false)]
        case "play", "playShuffled":
            guard let numbers = chosen(fields.part("item") ?? [:]), !numbers.isEmpty else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            choose(numbers, shuffled: type == "playShuffled", id)
            return [:]
        case "playNext":
            guard let item = fields.part("item"), item.text("demo") == "song", let number = item.whole("number") else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            queue.insert(Queued(number: number, putNext: true), at: min(at + 1, queue.count))
            return [:]
        case "upNext": return ["upNext": .object(upNext)]
        case "search": return search(fields)
        case "album":
            guard let album = fields.part("album")?.whole("number"), DemoMusic.albums.indices.contains(album) else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            var listing = Self.line(ofAlbum: album)
            listing["tracks"] = .list(Self.tracks(of: album).map { .object(Self.line($0, within: .album)) })
            return ["album": .object(listing)]
        case "artist":
            guard let artist = fields.part("artist")?.text("name") else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            let albums = DemoMusic.albums.indices.filter { DemoMusic.albums[$0].artist == artist }
            return ["artist": .object(["title": .text(artist), "item": Self.item(.artist, artist), "albums": .list(albums.map { .object(Self.line(ofAlbum: $0)) })])]
        case "playlists": return ["playlists": .list(playlists.indices.map { .object(line(ofPlaylist: $0)) })]
        case "playlist":
            guard let number = fields.part("playlist")?.whole("number"), playlists.indices.contains(number) else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            let tracks = playlists[number].tracks.enumerated().map { Self.line($1, within: .playlist, list: number, place: $0) }
            return ["playlist": .object(Self.page(tracks, "tracks", fields).merging(["title": .text(playlists[number].title), "item": Self.item(.playlist, number)]) { $1 })]
        case "library":
            guard let list = fields.text("list").flatMap(LibraryList.init(rawValue:)) else { return Self.refusal(Errors.badRequest, Demo.unknown) }
            return ["library": .object(Self.page(Self.library(list, within: fields.part("within")), "items", fields).merging(["list": .text(list.rawValue), "revision": .text("demo")]) { $1 })]
        case "home": return ["home": .object(Self.home)]
        case "lyrics":
            guard let number, let track, fields.text("ref") == Self.name(number) else { return Self.refusal(Errors.wrongTrack, "Another track plays by now.") }
            let lines = DemoWords.timed(track.seconds).map { JSON.object(["at": .number($0.at), "text": .text($0.text)]) }
            return ["lyrics": .object(["lines": .list(lines), "credit": .text(Demo.credit), "from": .text(Demo.level)])]
        case "artwork":
            guard let album = Self.album(named: fields.text("ref") ?? ""), let data = cover(album.cover) else { return Self.refusal(Errors.badRequest, "There is no picture by this name.") }
            return ["data": .text(data.base64EncodedString())]
        // As a helper from before a request says it. The screens then have nothing of it, as with the check for releases.
        default: return Self.refusal(Errors.badRequest, "\(RemoteError.unknownRequest). \(Demo.unknown)")
        }
    }

    private static func refusal(_ code: String, _ words: String) -> JSONObject { ["ok": .flag(false), "error": .text(code), "message": .text(words)] }

    private func transport(_ fields: JSONObject) -> JSONObject {
        let action = fields.text("action") ?? ""
        if action == "seek" {
            put(min(max(0, fields.number("position") ?? 0), track?.seconds ?? 0))
            return [:]
        }
        switch TransportAction(rawValue: action) {
        case .play: turn(true)
        case .pause: turn(false)
        case .playpause: turn(!plays)
        case .next: next()
        // A player goes to the start of the track first, and to the one before from there.
        case .back where positionNow > 3: put(0)
        case .back, .previous:
            at = max(0, at - 1)
            put(0)
        case nil: return Self.refusal(Errors.badRequest, Demo.unknown)
        }
        return [:]
    }

    private func turn(_ on: Bool) {
        put(positionNow)
        plays = on
    }

    /// The tracks that a choice plays, from the chosen one on.
    private func chosen(_ item: JSONObject) -> [Number]? {
        guard let kind = item.text("demo").flatMap(Kind.init(rawValue:)) else { return nil }
        let number = item.whole("number") ?? -1
        switch kind {
        case .song:
            if let list = item.whole("list"), let place = item.whole("place"), playlists.indices.contains(list), playlists[list].tracks.indices.contains(place) {
                return Array(playlists[list].tracks[place...])
            }
            return DemoMusic.albums.indices.contains(number / 100) ? Self.tracks(of: number / 100).filter { $0 >= number } : nil
        case .album: return DemoMusic.albums.indices.contains(number) ? Self.tracks(of: number) : nil
        case .playlist: return playlists.indices.contains(number) ? playlists[number].tracks : nil
        // One track of every album, from the album it is named after on.
        case .station:
            let count = DemoMusic.albums.count
            return (0..<count * 2).map { i in (number + i) % count * 100 + 1 + i * 3 % DemoMusic.albums[(number + i) % count].tracks.count }
        case .artist, .genre, .composer: return nil
        }
    }

    private var upNext: JSONObject {
        let lines = queue.dropFirst(at + 1).map { one -> JSON in
            let album = Self.album(of: one.number), track = Self.track(one.number)
            return .object([
                "title": .text(track.title), "artist": .text(album.artist), "album": .text(album.title), "duration": .number(track.seconds),
                "artwork": .text(Self.name(ofAlbum: one.number / 100)), "putNext": .flag(one.putNext)
            ])
        }
        return ["tracks": .list(Array(lines.prefix(UpNextListing.most))), "more": .flag(lines.count > UpNextListing.most), "from": .text("music")]
    }

    private func search(_ fields: JSONObject) -> JSONObject {
        let text = (fields.text("text") ?? "").trimmed, words = text.lowercased()
        func has(_ names: String...) -> Bool { names.contains { $0.lowercased().contains(words) } }
        let albums = DemoMusic.albums.indices.filter { i in
            has(DemoMusic.albums[i].title, DemoMusic.albums[i].artist) || DemoMusic.albums[i].tracks.contains { has($0.title) }
        }
        let found: [JSONObject]
        switch fields.text("kind").flatMap(SearchKind.init(rawValue:)) ?? .songs {
        case .songs:
            let named = Self.every.filter { has(Self.track($0).title) }
            let others = Self.every.filter { !named.contains($0) && has(Self.album(of: $0).title, Self.album(of: $0).artist) }
            found = (named + others).map { Self.line($0, within: .album) }
        case .albums: found = albums.map(Self.line(ofAlbum:))
        case .artists: found = albums.filter { has(DemoMusic.albums[$0].artist) }.map { ["kind": .text("artist"), "title": .text(DemoMusic.albums[$0].artist), "genre": .text(DemoMusic.albums[$0].genre), "item": Self.item(.artist, DemoMusic.albums[$0].artist)] }
        }
        // The library is searched for three kinds, and says by itself that it has none of them.
        if found.isEmpty, fields.text("scope") != SearchScope.library.rawValue { return Self.refusal(Errors.searchUnavailable, Demo.nothingFound(text)) }
        return ["results": .list(found.prefix(fields.whole("limit") ?? 50).map(JSON.object)), "originals": .flag(true)]
    }
}

// MARK: The music

extension DemoHelper {
    private enum Kind: String { case song, album, playlist, artist, genre, composer, station }

    private static func item(_ kind: Kind, _ number: Int, list: Int? = nil, place: Int? = nil) -> JSON {
        var fields: JSONObject = ["demo": .text(kind.rawValue), "number": .whole(number)]
        fields["list"] = list.map(JSON.whole)
        fields["place"] = place.map(JSON.whole)
        return .object(fields)
    }
    private static func item(_ kind: Kind, _ name: String) -> JSON { .object(["demo": .text(kind.rawValue), "name": .text(name)]) }

    static func tracks(of album: Int) -> [Number] { DemoMusic.albums[album].tracks.indices.map { album * 100 + $0 + 1 } }
    static let every: [Number] = DemoMusic.albums.indices.flatMap(tracks(of:))
    static func album(of number: Number) -> DemoMusic.Album { DemoMusic.albums[number / 100] }
    static func track(_ number: Number) -> DemoMusic.Track { album(of: number).tracks[number % 100 - 1] }
    static func numbered(_ title: String) -> Number? { every.first { track($0).title == title } }

    /// The names of the pictures. A track has one of its own, since by it the app knows which track plays.
    static func name(_ number: Number) -> String { "demo track \(number)" }
    static func name(ofAlbum album: Int) -> String { "demo album \(album)" }
    private static func album(named name: String) -> DemoMusic.Album? {
        let parts = name.split(separator: " ")
        guard parts.count == 3, parts[0] == "demo", let number = Int(parts[2]) else { return nil }
        let album = parts[1] == "track" ? number / 100 : number
        return DemoMusic.albums.indices.contains(album) ? DemoMusic.albums[album] : nil
    }

    private static func line(_ number: Number, within: Kind, list: Int? = nil, place: Int? = nil) -> JSONObject {
        let album = album(of: number), track = track(number)
        return [
            "kind": .text("song"), "title": .text(track.title), "artist": .text(album.artist), "album": .text(album.title), "trackNumber": .whole(number % 100),
            "duration": .number(track.seconds), "artwork": .text(name(ofAlbum: number / 100)), "item": item(.song, number, list: list, place: place)
        ]
    }

    private static func line(ofAlbum number: Int) -> JSONObject {
        let album = DemoMusic.albums[number]
        return [
            "kind": .text("album"), "title": .text(album.title), "artist": .text(album.artist), "trackCount": .whole(album.tracks.count), "year": .whole(album.year),
            "artwork": .text(name(ofAlbum: number)), "item": item(.album, number)
        ]
    }

    private func line(ofPlaylist number: Int) -> JSONObject {
        [
            "kind": .text("playlist"), "title": .text(playlists[number].title), "trackCount": .whole(playlists[number].tracks.count), "takesTracks": .flag(true),
            "item": Self.item(.playlist, number)
        ]
    }

    private static func page(_ lines: [JSONObject], _ key: String, _ asked: JSONObject) -> JSONObject {
        let offset = min(max(0, asked.whole("offset") ?? 0), lines.count), limit = max(0, asked.whole("limit") ?? Wire.page)
        return [key: .list(lines.dropFirst(offset).prefix(limit).map(JSON.object)), "offset": .whole(offset), "total": .whole(lines.count)]
    }

    private static func library(_ list: LibraryList, within: JSONObject?) -> [JSONObject] {
        let kind = within?.text("demo").flatMap(Kind.init(rawValue:)), name = within?.text("name")
        let albums = DemoMusic.albums.indices.filter { i in
            switch kind {
            case .artist, .composer: DemoMusic.albums[i].artist == name
            case .genre: DemoMusic.albums[i].genre == name
            case .album: i == within?.whole("number")
            default: true
            }
        }
        /// A list goes by its names, and "The" does not count.
        func sorted(_ lines: [JSONObject]) -> [JSONObject] {
            func word(_ line: JSONObject) -> String { (line.text("title") ?? "").lowercased().replacingOccurrences(of: "the ", with: "", options: .anchored) }
            return lines.sorted { word($0) < word($1) }
        }
        func parts(_ kind: Kind, _ name: (DemoMusic.Album) -> String) -> [JSONObject] {
            Dictionary(grouping: albums) { name(DemoMusic.albums[$0]) }.map { title, its in
                [
                    "kind": .text(kind.rawValue), "title": .text(title), "albumCount": .whole(its.count),
                    "trackCount": .whole(its.reduce(0) { $0 + DemoMusic.albums[$1].tracks.count }), "item": item(kind, title)
                ]
            }
        }
        switch list {
        case .artists: return sorted(parts(.artist) { $0.artist })
        case .genres: return sorted(parts(.genre) { $0.genre })
        case .composers: return sorted(parts(.composer) { $0.artist })
        case .albums: return sorted(albums.map(line(ofAlbum:)))
        case .songs:
            let songs = albums.flatMap(tracks(of:)).map { line($0, within: .album) }
            return kind == .album ? songs : sorted(songs)
        }
    }

    private static let home: JSONObject = ["sections": .list(DemoMusic.home.map { shelf in
        let lines = shelf.picks.compactMap { pick -> JSON? in
            guard let number = DemoMusic.albums.firstIndex(where: { $0.title == pick.album ?? pick.plays }) else { return nil }
            guard let station = pick.station else { return .object(line(ofAlbum: number)) }
            return .object(["kind": .text("station"), "title": .text(station), "item": item(.station, number)])
        }
        var section: JSONObject = ["title": .text(shelf.title), "items": .list(lines)]
        section["reason"] = shelf.reason.map(JSON.text)
        return .object(section)
    })]

    /// The demo's own clock, in the protocol's form. It runs with the device's running clock and has nothing of the time of day.
    static func stamp(_ tick: Int) -> String {
        let form = ISO8601DateFormatter()
        form.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return form.string(from: Date(timeIntervalSince1970: 1_800_000_000 + Double(tick) / 1_000))
    }
}

/// The words of every track in the demo. They are from no song: they were made up for the stand-in that the app for Android is tried with,
/// and stand there as `MadeUpWords`.
enum DemoWords {
    private static let verse = ["The kettle hums before the street is light", "A paper map is folded on the chair", "You said the road would still be here tonight", "And half of what we need is nearly there"]
    private static let chorus = ["So turn it up, the needle finds the line", "The room is small, the evening takes its time", "Every window holds a different sign", "And none of them is mine"]
    private static let second = ["The ferry leaves a ribbon on the bay", "The harbor lamps are counting down to four", "I wrote it out and put the pen away", "And left the letter lying by the door"]

    /// A line every four and a half seconds, and a rest after each half. It goes on until shortly before the end.
    static func timed(_ seconds: Double) -> [(at: Double, text: String)] {
        var lines: [(at: Double, text: String)] = [], at = 12.4
        let whole = verse + chorus + [""] + second + chorus + [""]
        for i in 0... {
            guard at <= seconds - 15 else { break }
            let text = whole[i % whole.count]
            lines.append((at, text))
            at += text.isEmpty ? 12 : 4.5
        }
        if lines.last?.text.isEmpty == false { lines.append((at, "")) }
        return lines
    }
}
