// SPDX-License-Identifier: GPL-3.0-only

/// One of Music's transport commands, as the protocol names them.
public enum TransportAction: String, Sendable {
    case play, pause, playpause, next
    /// To the start of the track, or to the track before when already at the start.
    case back
    case previous
}

public enum SearchScope: String, Sendable { case catalog, library }

/// What a search is for. One request gives one kind.
public enum SearchKind: String, CaseIterable, Codable, Sendable { case songs, albums, artists }

/// What a remote asks of the helper.
public enum Request: Equatable, Sendable {
    /// The first message on a connection.
    case hello(token: String, app: String)

    /// The one thing a remote that has not paired may ask, and the first message on its connection.
    /// `name` is what the Mac's list of remotes calls this one, of 60 characters at most.
    case pair(Proof, name: String)

    case state

    /// Has the helper open Music on the Mac, where it is closed. Nothing is played, and the helper opens Music for this alone.
    /// The answer says that macOS was asked. That Music is open is for the state to say.
    case openMusic

    case transport(TransportAction)
    case seek(Double)
    case search(String, SearchScope, SearchKind, limit: Int? = nil)
    case album(ItemReference)

    /// The albums of an artist of Apple Music's catalog, by the reference a search for artists gave.
    case artist(ItemReference)

    case playlists

    /// One list of the listener's library, or of the part of it that `within` names: the reference of
    /// an artist, an album, a genre or a composer from an earlier list. The helper passes over
    /// `offset` lines and sends `limit` at most. `fresh` has it read the library from Music again.
    case library(LibraryList, within: ItemReference? = nil, offset: Int = 0, limit: Int = Wire.page, fresh: Bool = false)

    /// The tracks of one of the listener's playlists, in the playlist's own order, a page at a time.
    case playlist(ItemReference, offset: Int = 0, limit: Int = Wire.page, fresh: Bool = false)

    /// What Apple Music has picked for the listener whose account it is. The helper has it from Apple
    /// and not from Music, so it needs neither Music running nor anything playing.
    case home

    case play(ItemReference)

    /// Has one track play after the one that plays, with what Music was on going on after it. The
    /// answer is the whole of it: it comes when Music has taken the track, which is seconds after the
    /// request, and no event follows it.
    case playNext(ItemReference)

    /// What comes after the playing track. It is shown and not changed.
    case upNext

    /// The passcode by which Music at the Mac takes the helper for one of its remotes, which it does
    /// once, before it says what plays next. With `open` true the helper makes one and waits for
    /// somebody to type it in Music. With nil it says how that stands and changes nothing.
    case musicPairing(open: Bool? = nil)

    /// Plays a playlist in an order Music makes up for the one playing. It is answered as `play` is.
    case playShuffled(ItemReference)

    /// Turns Music's shuffle on or off, and changes nothing else. The state that follows says how it
    /// stands.
    case shuffle(Bool)

    /// Sets Music's repeat, and changes nothing else. The state that follows says how it stands.
    case repeats(MusicRepeat)

    /// Marks the track that plays as a favorite, or takes the mark off. `ref` is the `artwork` the
    /// state gave with the track: the helper marks nothing when Music has gone on to another. The
    /// state that follows says how the mark stands, and the star is filled from that and not from the
    /// answer.
    case favorite(ref: String, on: Bool)

    /// Adds the track that plays to one of the listener's playlists. `ref` is as for the star, and
    /// `playlist` the reference of a line of `playlists` that takes tracks. This and the star are all
    /// that a remote may change in the listener's library.
    case addToPlaylist(ref: String, playlist: ItemReference)

    /// Whether a newer helper is released. With `fresh` the helper looks now, but not within five
    /// minutes of its last look.
    case updates(fresh: Bool = false)

    /// The words of the track that plays. `ref` is as for the star. They are asked for while a page shows them. `ask` names the
    /// services on the web that the listener has said the helper may ask for them, and is left out where there is none.
    case lyrics(ref: String, ask: [String] = [])

    case artwork(ref: String, size: Int)
    case musicVolume(Int)

    /// The request as the text of one message.
    public func text(id: Int) -> String {
        var fields = self.fields
        fields["id"] = .whole(id)
        return JSON.object(fields).written
    }

    private var fields: JSONObject {
        switch self {
        case let .hello(token, app):
            ["type": .text("hello"), "token": .text(token), "protocol": .whole(Wire.version), "app": .text(app)]
        case let .pair(.secret(secret), name): ["type": .text("pair"), "secret": .text(secret), "name": .text(Self.shortened(name))]
        case let .pair(.code(digits), name): ["type": .text("pair"), "code": .text(digits), "name": .text(Self.shortened(name))]
        case .state: ["type": .text("state")]
        case .openMusic: ["type": .text("openMusic")]
        case let .transport(action): ["type": .text("transport"), "action": .text(action.rawValue)]
        case let .seek(position): ["type": .text("transport"), "action": .text("seek"), "position": .number(position)]
        case let .search(text, scope, kind, limit):
            Self.with(["type": .text("search"), "text": .text(text), "scope": .text(scope.rawValue), "kind": .text(kind.rawValue)], "limit", limit.map(JSON.whole))
        case let .album(album): ["type": .text("album"), "album": .object(album.fields)]
        case let .artist(artist): ["type": .text("artist"), "artist": .object(artist.fields)]
        case .playlists: ["type": .text("playlists")]
        case let .library(list, within, offset, limit, fresh):
            Self.with(
                Self.with(
                    ["type": .text("library"), "list": .text(list.rawValue), "offset": .whole(offset), "limit": .whole(limit)],
                    "within", within.map { .object($0.fields) }
                ),
                "fresh", fresh ? .flag(true) : nil
            )
        case let .playlist(playlist, offset, limit, fresh):
            Self.with(
                ["type": .text("playlist"), "playlist": .object(playlist.fields), "offset": .whole(offset), "limit": .whole(limit)],
                "fresh", fresh ? .flag(true) : nil
            )
        case .home: ["type": .text("home")]
        case let .play(item): ["type": .text("play"), "item": .object(item.fields)]
        case let .playNext(item): ["type": .text("playNext"), "item": .object(item.fields)]
        case .upNext: ["type": .text("upNext")]
        case let .musicPairing(open): Self.with(["type": .text("musicPairing")], "open", open.map(JSON.flag))
        case let .playShuffled(item): ["type": .text("playShuffled"), "item": .object(item.fields)]
        case let .shuffle(on): ["type": .text("shuffle"), "on": .flag(on)]
        case let .repeats(mode): ["type": .text("repeat"), "mode": .text(mode.rawValue)]
        case let .favorite(ref, on): ["type": .text("favorite"), "ref": .text(ref), "on": .flag(on)]
        case let .addToPlaylist(ref, playlist): ["type": .text("addToPlaylist"), "ref": .text(ref), "playlist": .object(playlist.fields)]
        case let .updates(fresh): Self.with(["type": .text("updates")], "fresh", fresh ? .flag(true) : nil)
        case let .lyrics(ref, ask): Self.with(["type": .text("lyrics"), "ref": .text(ref)], "ask", ask.isEmpty ? nil : .list(ask.map(JSON.text)))
        case let .artwork(ref, size): ["type": .text("artwork"), "ref": .text(ref), "size": .whole(size)]
        case let .musicVolume(percent): ["type": .text("musicVolume"), "percent": .whole(percent)]
        }
    }

    private static func with(_ fields: JSONObject, _ key: String, _ value: JSON?) -> JSONObject {
        var fields = fields
        if let value { fields[key] = value }
        return fields
    }

    /// The longest name the helper lists a remote under. It counts in UTF-16, as the protocol was
    /// written with.
    public static let longestName = 60

    /// `name` cut to the longest the helper keeps, and never through the middle of a character.
    static func shortened(_ name: String) -> String {
        var short = name.trimmed
        while short.utf16.count > longestName { short.removeLast() }
        return short
    }
}

/// A failure as the helper tells of it: a code from the protocol and words for the screen.
public struct RemoteError: Error, Equatable, Sendable {
    /// One of `Errors`, or a code of a later protocol that this build does not know.
    public var code: String
    public var message: String
    /// With `searchLimited`: how many seconds to wait.
    public var retryAfter: Int?
    /// With `unsupportedProtocol`: the versions the helper speaks.
    public var protocols: [Int]

    public init(code: String, message: String, retryAfter: Int? = nil, protocols: [Int] = []) {
        self.code = code
        self.message = message
        self.retryAfter = retryAfter
        self.protocols = protocols
    }

    /// How the helper begins when it refuses a request it does not know, by the protocol.
    public static let unknownRequest = "The helper does not know the request"

    /// True when the helper says it does not know the request. A helper built before a request was
    /// added answers so, in these words, and by them a remote tells that the helper it has found is the
    /// older of the two. The helper's version does not say it.
    public var isUnknownRequest: Bool { isBadRequest && message.hasPrefix(Self.unknownRequest) }

    /// True when the helper says the request is not one it takes as it was written.
    public var isBadRequest: Bool { code == Errors.badRequest }
}

public enum Errors {
    public static let unauthorized = "unauthorized"
    public static let unsupportedProtocol = "unsupportedProtocol"
    public static let badRequest = "badRequest"
    public static let musicNotRunning = "musicNotRunning"
    /// For `lyrics`: the words would come from a service on the web, and the request did not say that it may be asked. Nothing was sent.
    public static let lyricsNotAllowed = "lyricsNotAllowed"
    /// For `lyrics`: the service gave no answer, or is left alone for a while. `retryAfter` says for how long, where that is known.
    public static let lyricsUnavailable = "lyricsUnavailable"
    /// For `openMusic`: macOS did not open Music, and the words say why.
    public static let musicNotOpened = "musicNotOpened"
    public static let musicRefused = "musicRefused"
    public static let musicTimeout = "musicTimeout"
    public static let musicVolumeZero = "musicVolumeZero"
    public static let musicNotResponding = "musicNotResponding"
    public static let searchUnavailable = "searchUnavailable"
    public static let searchLimited = "searchLimited"
    public static let notStreamable = "notStreamable"
    public static let wrongTrack = "wrongTrack"
    /// For `addToPlaylist`: Music has not added the track, and the words say why.
    public static let notAdded = "notAdded"
    /// For `addToPlaylist`: Music was told to add the track, and the helper could not see what came of it. The playlist says.
    public static let notConfirmed = "notConfirmed"
    public static let playFailed = "playFailed"
    public static let replaced = "replaced"
    /// For a station: Music was handed its link and goes on with what it was playing, as it does when
    /// that station is on already. It is the `reason` of a `failed` stage, and no fault of anybody's.
    public static let musicWentOn = "musicWentOn"
    public static let volumeLocked = "volumeLocked"
    public static let tooManyHandsets = "tooManyHandsets"
    /// For `home`: Home is not turned on at the Mac, or macOS has not let the helper use Apple Music.
    public static let homeNotAllowed = "homeNotAllowed"
    /// For `home`: there is no Home to give, and the words say why.
    public static let homeUnavailable = "homeUnavailable"
    /// For `upNext`: Music did not say what plays next, or this helper has no way to ask it.
    public static let upNextUnavailable = "upNextUnavailable"
    /// For `upNext`: Music says what plays next to the remotes it knows, and the helper is none of them
    /// yet. A passcode mends it.
    public static let musicNotPaired = "musicNotPaired"
    /// For `updates`: the check for updates is turned off at the Mac, and nobody was asked anything.
    public static let updatesOff = "updatesOff"
    /// For `updates`: the releases could not be looked at, and the words say why.
    public static let updatesUnavailable = "updatesUnavailable"
}

public enum PlayStage: String, Sendable { case opening, starting, skipping, playing, failed }

/// One stage of a play sequence, as the helper reports it while it happens.
public struct PlayEvent: Equatable, Sendable {
    public struct Left: Equatable, Sendable {
        public var title: String
        public var album: String

        public init(title: String, album: String) {
            self.title = title
            self.album = album
        }
    }

    /// The `id` of the `play` request this belongs to.
    public var request: Int
    public var stage: PlayStage
    /// With `skipping`: the track this skip goes to and the chosen one, each by its place on the album.
    public var track: Int?
    public var of: Int?
    /// With `failed`: a code from `Errors`, and words for the screen.
    public var reason: String?
    public var message: String?
    /// With `failed`: what Music was left playing, when it is not what was chosen.
    public var playingInstead: Left?

    public init(request: Int, stage: PlayStage, track: Int? = nil, of: Int? = nil, reason: String? = nil, message: String? = nil, playingInstead: Left? = nil) {
        self.request = request
        self.stage = stage
        self.track = track
        self.of = of
        self.reason = reason
        self.message = message
        self.playingInstead = playingInstead
    }

    /// `playing` and `failed` end the sequence.
    public var ends: Bool { stage == .playing || stage == .failed }

    init?(_ fields: JSONObject) {
        guard let request = fields.whole("request"), let stage = fields.text("stage").flatMap(PlayStage.init(rawValue:)) else { return nil }
        self.init(
            request: request, stage: stage, track: fields.whole("track"), of: fields.whole("of"), reason: fields.text("reason"), message: fields.text("message"),
            playingInstead: fields.part("playingInstead").map { Left(title: $0.text("title") ?? "", album: $0.text("album") ?? "") }
        )
    }
}

/// The answer to the request with the same `id`. `error` is nil when the helper did as asked.
public struct Reply: Equatable, Sendable {
    public var id: Int?
    public var fields: JSONObject
    public var error: RemoteError?

    public init(id: Int?, fields: JSONObject = [:], error: RemoteError? = nil) {
        self.id = id
        self.fields = fields
        self.error = error
    }

    /// The state in the reply to `hello` and to `state`.
    public var state: RemoteState? { fields.part("state").flatMap(RemoteState.init) }

    /// The helper's version, in the reply to `hello`. Its name, in the reply to `pair`.
    public var helper: String? { fields.text("helper") }

    /// The commit the helper was built from, in the reply to `hello`, where its build wrote it down. It
    /// is one word of forty characters at the most.
    public var commit: String? { Releases.word(fields.text("commit")) }

    /// The token for this remote, in the reply to `pair`.
    public var token: String? { fields.text("token") }

    /// What the Mac's list calls this remote by, in the reply to `pair`: eight hexadecimal digits.
    public var handset: String? { fields.text("handset") }

    /// The picture in the reply to `artwork`, still in base64.
    public var artworkData: String? { fields.text("data") }

    /// What a `search` found. An empty list is a search that found nothing, and nil a reply with no list.
    public var results: [Entry]? { Entry.list(fields, "results") }

    /// True where a search of Apple Music for songs or for albums looked for the explicit ones as well, which
    /// Apple's public search leaves out. An older helper does not look for them, and a newer one does not say so of a
    /// search in which it could not.
    public var originals: Bool { fields.flag("originals") == true }

    /// Beside what a search found: after how many seconds the same search has what is missing from this answer, which is the
    /// explicit ones. Nil where nothing is missing, and from an older helper.
    public var retryAfter: Int? { fields.whole("retryAfter") }

    /// The listener's own playlists, in the reply to `playlists`.
    public var playlists: [Entry]? { Entry.list(fields, "playlists") }

    public var album: AlbumListing? { fields.part("album").flatMap(AlbumListing.init) }
    public var artist: ArtistListing? { fields.part("artist").flatMap(ArtistListing.init) }
    public var library: LibraryPage? { fields.part("library").flatMap(LibraryPage.init) }
    public var playlist: PlaylistListing? { fields.part("playlist").flatMap(PlaylistListing.init) }
    public var home: HomeListing? { fields.part("home").flatMap(HomeListing.init) }
    public var upNext: UpNextListing? { fields.part("upNext").flatMap(UpNextListing.init) }
    public var passcode: Passcode? { fields.part("musicPairing").flatMap(Passcode.init) }
    public var releases: Releases? { fields.part("updates").map(Releases.init) }

    /// The words of a track, in the reply to `lyrics`. With no lines none are known for it. Nil is a reply with no list.
    public var lyrics: Lyrics? { fields.part("lyrics").flatMap(Lyrics.init) }

    /// True in the reply to `addToPlaylist` when Music put the track in the library as well: a track of
    /// Apple Music that was not there, which Music adds to no playlist from outside.
    public var addedToLibrary: Bool { fields.flag("addedToLibrary") == true }
}

/// What the helper sends: a reply to a request, or an event.
public enum Incoming: Equatable, Sendable {
    case reply(Reply)
    case state(RemoteState)
    case play(PlayEvent)
    /// Sent before the helper closes the connection on purpose: `stopping`, `removed` or `protocol`.
    case bye(String)
    /// A message this build does not know or cannot read. The protocol asks that it be ignored.
    case unread(String)

    /// Reads one message of the helper's.
    public init(reading text: String) {
        guard case let .object(fields)? = JSON(parsing: text) else {
            self = .unread("The message is not a JSON object.")
            return
        }
        if let ok = fields.flag("ok") {
            self = .reply(Reply(id: fields.whole("id"), fields: fields, error: ok ? nil : RemoteError(fields)))
            return
        }
        self = switch fields.text("type") {
        case "state"?: RemoteState(fields).map(Incoming.state) ?? .unread("The state has no music.")
        case "play"?: PlayEvent(fields).map(Incoming.play) ?? .unread("The play event has no request or stage.")
        case "bye"?: .bye(fields.text("reason") ?? "")
        case nil: .unread("The message has no type.")
        case let type?: .unread("This build does not know the event \"\(type.prefix(40))\".")
        }
    }
}

extension RemoteError {
    init(_ fields: JSONObject) {
        self.init(
            code: fields.text("error") ?? "",
            message: fields.text("message").flatMap { $0.isBlank ? nil : $0 } ?? "The helper refused the request.",
            retryAfter: fields.whole("retryAfter"),
            protocols: (fields.list("protocols") ?? []).compactMap(\.asWhole)
        )
    }
}
