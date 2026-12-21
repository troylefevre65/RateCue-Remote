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
        /// The longest a client that has said hello waits for a fresh look at Music. After it the
        /// client is told that Music is not answering.
        public var helloWithin = 3.0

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
    /// The clients that have said hello and wait for a fresh look at Music.
    private var greetings: [Greeting] = []
    /// True while a look at Music asked for by a hello is queued or under way.
    private var lookQueuedForHello = false
    /// When the first question Music left unanswered was put to it, while it still does not answer.
    private var unansweredSince: Double?

    /// A client that has said hello and has yet to be told the state. Owned by the server's queue.
    private final class Greeting {
        private var reply: (([String: Any]) -> Void)?

        init(_ reply: @escaping ([String: Any]) -> Void) { self.reply = reply }

        var isAnswered: Bool { reply == nil }

        func answer(_ state: [String: Any]) {
            reply?(state)
            reply = nil
        }
    }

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
            return
        }
        // A fresh look, then, and Music may keep it waiting. Opened again on the Hi-Fi Mac on
        // Dec 21, 2026, Music answered nothing for 66 seconds, each question to it waited its ten,
        // and two clients gave up on a helper that was waiting with them. So the client waits
        // `helloWithin` at most. Then it is told that Music is not answering, and what Music says
        // when it does answer follows as an event.
        let greeting = Greeting(reply)
        greetings.append(greeting)
        serverQueue.asyncAfter(deadline: .now() + parts.helloWithin) { [weak self] in self?.greetWithoutMusic(greeting) }
        // One look serves every client that waits. More would only queue behind it.
        guard !lookQueuedForHello else { return }
        lookQueuedForHello = true
        musicQueue.async {
            let asked = Clocks.continuous()
            let state = self.readState()
            self.serverQueue.async {
                self.lookQueuedForHello = false
                self.took(state, asked: asked)
            }
        }
    }

    /// The client has waited `helloWithin` and no look at Music has come back. On the server's queue.
    private func greetWithoutMusic(_ greeting: Greeting) {
        guard !greeting.isAnswered else { return }
        greetings.removeAll { $0 === greeting }
        // The same state a look gives when Music leaves it unanswered.
        let state = StateBuilder.make(music: .failure(.timedOut), rateCue: parts.rateCue(), now: parts.clock())
        greeting.answer(state.json)
        server.log("Music had not answered in \(Self.seconds(parts.helloWithin)) seconds. A client that said hello was told so.")
        // It is how things stand for every client, and what the next look is held against.
        tell(state, greeted: 1)
    }

    /// Keeps `state` as the last one told when it differs from that one, and sends it when there are
    /// clients besides the `greeted`, who have it in their answer to hello. On the server's queue.
    private func tell(_ state: RemoteState, greeted: Int) {
        if let last = lastState, state.looksTheSame(as: last) { return }
        lastState = state
        guard clients > greeted else { return }
        // Sent in its turn on this queue, and so after the answers to hello just handed over.
        let event = Messages.event("state", state.json)
        serverQueue.async { self.server.broadcast(event) }
    }

    private static func seconds(_ interval: Double) -> String {
        interval == interval.rounded() ? String(Int(interval)) : String(format: "%.1f", interval)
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
        let asked = Clocks.continuous()
        let state = readState()
        serverQueue.async { self.took(state, asked: asked) }
    }

    /// A look at Music, begun at `asked`, has come back. On the server's queue.
    private func took(_ state: RemoteState, asked: Double) {
        lastStateAt = Clocks.continuous()
        noteWhetherMusicAnswers(state, asked: asked)
        // Whoever has said hello and waits is answered with it. The others are told when it differs
        // from what they were last told, as a client told that Music was not answering then is.
        let waiting = greetings
        greetings = []
        waiting.forEach { $0.answer(state.json) }
        tell(state, greeted: waiting.count)
    }

    /// Writes to the helper's log when Music stops answering and when it answers again. Without
    /// these two lines the log said nothing of a minute in which the helper could do nothing.
    private func noteWhetherMusicAnswers(_ state: RemoteState, asked: Double) {
        let unanswered = state.notices.contains("musicNotAnswering")
        if unanswered, unansweredSince == nil {
            unansweredSince = asked
            server.log("Music did not answer when asked what is playing.")
        } else if !unanswered, let since = unansweredSince {
            unansweredSince = nil
            server.log("Music answers again, \(Int((Clocks.continuous() - since).rounded())) seconds after the first question it left unanswered.")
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
