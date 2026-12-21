// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// The helper: it answers each request of the protocol, watches Music and RateCue's status while a
/// handset is connected, and sends the state when it changes.
///
/// Three queues share the work. The server's queue owns the connections and the last state sent.
/// The Music queue is the only place Music is talked to, and a play sequence holds it until it ends
/// or is replaced. The search queue asks Apple's search service, one request at a time.
public final class HelperRuntime: RemoteBackend {
    public struct Parts {
        public var music: any MusicControlling
        public var pacing: any Pacing
        public var rateCue: () -> RateCueStatus?
        public var catalog: any CatalogSearching
        /// The picture of the current track as Music holds it, with the track's database identifier.
        public var artwork: () throws -> (databaseID: Int, data: Data)?
        public var country = "us"
        public var clock: () -> Date = { Date() }

        public init(
            music: any MusicControlling, pacing: any Pacing, rateCue: @escaping () -> RateCueStatus?,
            catalog: any CatalogSearching, artwork: @escaping () throws -> (databaseID: Int, data: Data)?
        ) {
            self.music = music
            self.pacing = pacing
            self.rateCue = rateCue
            self.catalog = catalog
            self.artwork = artwork
        }
    }

    private let parts: Parts
    private let service: MusicService
    private let server: RemoteServer
    private let serverQueue: DispatchQueue
    private let musicQueue: DispatchQueue
    private let searchQueue = DispatchQueue(label: "org.ratecue.remote.search")

    // Owned by the server's queue.
    private var lastState: RemoteState?
    private var lastStateAt = 0.0
    private var clients = 0
    /// How old a state may be and still be the first thing a client is told.
    public static let freshFor = 2.0

    // Owned by the Music queue.
    private var timer: DispatchSourceTimer?
    private var ticksSincePoll = 0
    private var lastPlayer = PlayerState.stopped
    /// When Music was first seen "paused" with nothing loaded, if it still is.
    private var stuckSince: Double?
    static let stuckAfter = 3.0

    // Owned by the search queue.
    private var limiter = SearchLimiter()
    private var songAnswers = RecentAnswers<[CatalogTrack]>()
    private var albumAnswers = RecentAnswers<[CatalogAlbumSummary]>()
    private var albums = RecentAnswers<CatalogAlbum>()

    /// Each choice and each transport command gets the next number. A play sequence stops when the
    /// number has moved on from its own.
    private let generationLock = NSLock()
    private var generation = 0
    /// True while a play sequence holds the Music queue. Guarded by the same lock.
    private var sequenceRunning = false

    /// `musicQueue` is the main queue in the helper, because AppleScript is run on the main thread.
    public init(parts: Parts, server: RemoteServer, serverQueue: DispatchQueue, musicQueue: DispatchQueue) {
        self.parts = parts
        self.server = server
        self.serverQueue = serverQueue
        self.musicQueue = musicQueue
        service = MusicService(music: parts.music, pacing: parts.pacing)
        server.backend = self
    }

    /// Starts the once-a-second look at Music. It does nothing while no handset is connected.
    public func start() {
        let timer = DispatchSource.makeTimerSource(queue: musicQueue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    // MARK: RemoteBackend, on the server's queue

    public func greet(reply: @escaping ([String: Any]) -> Void) {
        // With no client connected the helper does not look at Music, so what it last saw may be
        // hours old. That is told only when it is fresh, or when the Music queue is held by a play
        // sequence and a fresh look would keep the client waiting for the sequence to end.
        let fresh = Clocks.continuous() - lastStateAt <= Self.freshFor
        if let lastState, fresh || isSequenceRunning() {
            reply(lastState.json)
            musicQueue.async { self.poll() }
        } else {
            musicQueue.async {
                let state = self.readState()
                self.serverQueue.async {
                    self.lastState = state
                    self.lastStateAt = Clocks.continuous()
                    reply(state.json)
                }
            }
        }
    }

    public func clientsChanged(count: Int) {
        clients = count
    }

    private func currentState() -> [String: Any] {
        lastState?.json ?? [:]
    }

    public func handle(_ request: Request, id: Int, client: Int, reply: @escaping (String) -> Void) {
        switch request {
        case .hello, .pair, .openPairing, .pairingState, .handsets, .forget:
            // The server answers these itself: they are about who may connect, not about Music.
            reply(Messages.failure(id: id, RemoteError(.badRequest, "That request is not for here.")))
        case .state:
            reply(Messages.reply(id: id, ["state": currentState()]))
        case let .transport(action):
            newGeneration()
            onMusic(id, reply) { try self.service.transport(action); return [:] }
        case let .musicVolume(percent):
            onMusic(id, reply) { try self.service.setVolume(percent); return [:] }
        case .playlists:
            onMusic(id, reply) { ["playlists": try self.service.playlists().map(\.json)] }
        case let .search(text, .library, _, limit):
            onMusic(id, reply) { ["results": try self.service.searchLibrary(text, limit: limit).map(\.json)] }
        case let .search(text, .catalog, kind, limit):
            searchQueue.async { reply(self.searchCatalog(id: id, text: text, kind: kind, limit: limit)) }
        case let .album(reference):
            searchQueue.async {
                guard case let .catalog(albumID, _) = reference else { return }
                switch self.album(albumID) {
                case let .success(album):
                    reply(Messages.reply(id: id, ["album": [
                        "title": album.title, "artist": album.artist,
                        "item": ItemReference.catalog(albumID: album.albumID, trackID: nil).json,
                        "tracks": album.tracks.map { ResultItem(track: $0).json }
                    ] as [String: Any]]))
                case let .failure(error): reply(Messages.failure(id: id, error))
                }
            }
        case let .play(reference):
            let mine = newGeneration()
            reply(Messages.reply(id: id))
            play(reference, request: id, client: client, generation: mine)
        case let .artwork(ref, size):
            onMusic(id, reply) {
                guard let picture = try self.parts.artwork(), ref == "track-\(picture.databaseID)",
                      let jpeg = ArtworkScaler.jpeg(from: picture.data, side: size) else {
                    throw RemoteError(.badRequest, "There is no picture for that.")
                }
                return ["mime": "image/jpeg", "data": jpeg.base64EncodedString()]
            }
        }
    }

    // MARK: Playing

    private func play(_ reference: ItemReference, request: Int, client: Int, generation mine: Int) {
        let send: (String) -> Void = { text in self.serverQueue.async { self.server.send(text, to: client) } }
        let failed: (RemoteError) -> Void = { error in
            send(Messages.playEvent(request: request, stage: .failed(.musicDidNotStart), reason: error))
        }
        let onMusic: (CatalogAlbum?) -> Void = { album in
            self.musicQueue.async {
                guard self.currentGeneration() == mine else {
                    failed(RemoteError(.replaced, "Another choice took this one's place."))
                    return
                }
                self.setSequenceRunning(true)
                defer { self.setSequenceRunning(false) }
                do {
                    let result = try self.service.play(
                        reference, album: album, country: self.parts.country,
                        isCancelled: { self.currentGeneration() != mine },
                        report: { stage in
                            // The last stage is sent below, with what went wrong.
                            switch stage {
                            case .playing, .failed: break
                            default: send(Messages.playEvent(request: request, stage: stage))
                            }
                        }
                    )
                    if let error = result.error {
                        send(Messages.playEvent(request: request, stage: .failed(.musicDidNotStart), reason: error, leftOn: result.outcome.leftOn))
                    } else {
                        send(Messages.playEvent(request: request, stage: .playing))
                    }
                } catch let error as RemoteError {
                    failed(error)
                } catch {
                    failed(RemoteError(.playFailed, "\(error)"))
                }
                self.pollNowAndAgain()
            }
        }
        if case let .catalog(albumID, _) = reference {
            searchQueue.async {
                switch self.album(albumID) {
                case let .success(album): onMusic(album)
                case let .failure(error): failed(error)
                }
            }
        } else {
            onMusic(nil)
        }
    }

    @discardableResult
    private func newGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        generation += 1
        return generation
    }

    private func currentGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return generation
    }

    private func setSequenceRunning(_ running: Bool) {
        generationLock.lock()
        sequenceRunning = running
        generationLock.unlock()
    }

    private func isSequenceRunning() -> Bool {
        generationLock.lock()
        defer { generationLock.unlock() }
        return sequenceRunning
    }

    // MARK: Music, on the Music queue

    /// Runs `work` on the Music queue, answers with what it returns or with its error, and looks at
    /// Music again, since the request may have changed what is playing.
    private func onMusic(_ id: Int, _ reply: @escaping (String) -> Void, _ work: @escaping () throws -> [String: Any]) {
        musicQueue.async {
            do {
                reply(Messages.reply(id: id, try work()))
            } catch let error as RemoteError {
                reply(Messages.failure(id: id, error))
            } catch let error as MusicError {
                reply(Messages.failure(id: id, RemoteError(error)))
            } catch {
                reply(Messages.failure(id: id, RemoteError(.playFailed, "\(error)")))
            }
            self.pollNowAndAgain()
        }
    }

    /// Music goes on reporting its old state for a moment after a command. So it is looked at now,
    /// and again shortly, without waiting for the next tick.
    private func pollNowAndAgain() {
        poll()
        // Most often Music has caught up in under half a second. Now and then it takes longer.
        musicQueue.asyncAfter(deadline: .now() + 0.4) { self.poll() }
        musicQueue.asyncAfter(deadline: .now() + 1.0) { self.poll() }
    }

    /// Music is asked once a second while it plays and once every five seconds while it does not.
    private func tick() {
        ticksSincePoll += 1
        guard lastPlayer == .playing || ticksSincePoll >= 5 else { return }
        serverQueue.async {
            guard self.clients > 0 else { return }
            self.musicQueue.async { self.poll() }
        }
    }

    private func poll() {
        let state = readState()
        serverQueue.async {
            self.lastStateAt = Clocks.continuous()
            if let last = self.lastState, state.looksTheSame(as: last) { return }
            self.lastState = state
            self.server.broadcast(Messages.event("state", state.json))
        }
    }

    /// Asks Music what is playing and reads RateCue's status. On the Music queue.
    private func readState() -> RemoteState {
        ticksSincePoll = 0
        let music: Result<NowPlaying, MusicError>
        do {
            music = .success(try parts.music.nowPlaying())
        } catch let error as MusicError {
            music = .failure(error)
        } catch {
            music = .failure(.unreadableReply)
        }
        if case let .success(now) = music { lastPlayer = now.state } else { lastPlayer = .stopped }
        // Music passes through "paused" with nothing loaded for a moment as it quits. Only a Music
        // that stays there is said to be not responding.
        var confirmed = false
        if case let .success(now) = music, MusicFitness.looksStuck(now) {
            let since = stuckSince ?? Clocks.continuous()
            stuckSince = since
            confirmed = Clocks.continuous() - since >= Self.stuckAfter
            // Looked at again soon, so that the notice comes when it is due and not five seconds late.
            if !confirmed { lastPlayer = .playing }
        } else {
            stuckSince = nil
        }
        return StateBuilder.make(music: music, rateCue: parts.rateCue(), now: parts.clock(), stuckIsConfirmed: confirmed)
    }

    // MARK: The catalog, on the search queue

    private func searchCatalog(id: Int, text: String, kind: SearchKind, limit: Int) -> String {
        let key = "\(kind.rawValue)|\(limit)|\(text.lowercased())"
        let now = ProcessInfo.processInfo.systemUptime
        do {
            switch kind {
            case .songs:
                if let kept = songAnswers.value(for: key, at: now) {
                    return Messages.reply(id: id, ["results": kept.map { ResultItem(track: $0).json }])
                }
                try admit(now)
                let found = try parts.catalog.songs(matching: text, limit: limit)
                songAnswers.keep(found, for: key, at: now)
                return Messages.reply(id: id, ["results": found.map { ResultItem(track: $0).json }])
            case .albums:
                if let kept = albumAnswers.value(for: key, at: now) {
                    return Messages.reply(id: id, ["results": kept.map { ResultItem(album: $0).json }])
                }
                try admit(now)
                let found = try parts.catalog.albums(matching: text, limit: limit)
                albumAnswers.keep(found, for: key, at: now)
                return Messages.reply(id: id, ["results": found.map { ResultItem(album: $0).json }])
            }
        } catch let error as RemoteError {
            return Messages.failure(id: id, error)
        } catch {
            return Messages.failure(id: id, RemoteError(.searchUnavailable, "Apple's search service did not answer."))
        }
    }

    private func album(_ albumID: Int) -> Result<CatalogAlbum, RemoteError> {
        let now = ProcessInfo.processInfo.systemUptime
        if let kept = albums.value(for: String(albumID), at: now) { return .success(kept) }
        do {
            try admit(now)
            let album = try parts.catalog.album(albumID)
            albums.keep(album, for: String(albumID), at: now)
            return .success(album)
        } catch let error as RemoteError {
            return .failure(error)
        } catch {
            return .failure(RemoteError(.searchUnavailable, "Apple's search service did not answer."))
        }
    }

    private func admit(_ now: Double) throws {
        if let wait = limiter.admit(at: now) {
            throw RemoteError(.searchLimited, "Too many searches in a short time.", retryAfter: wait)
        }
    }
}
