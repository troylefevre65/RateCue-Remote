// SPDX-License-Identifier: GPL-3.0-only

/// The connection itself, which the device supplies. The session calls it on one queue, and every
/// call back must come on that same queue.
public protocol Line: AnyObject {
    /// Begins a new connection. Whatever an earlier one still has to say is no longer wanted.
    func open(_ heard: @escaping (LineEvent) -> Void)

    /// False when the text could not be handed to the connection.
    func send(_ text: String) -> Bool

    func close()
}

public enum LineEvent: Equatable, Sendable {
    case opened
    case text(String)
    /// The connection ended or could not be made. The words are for the screen, where there are any.
    case closed(String?)
}

/// The device's running clock, and a way to be called later. The device supplies it.
public protocol RunningClock: AnyObject {
    /// Milliseconds on a clock that never jumps.
    func tick() -> Int

    func after(_ millis: Int, _ action: @escaping () -> Void) -> any Pending
}

public protocol Pending {
    func cancel()
}

/// What is said about the connection to the helper.
public enum Link: Equatable, Sendable {
    /// Not trying: the app is not on show, or no helper is paired.
    case idle

    /// Looking for the helper: a connection is being made, for the first time or again. `failures`
    /// counts the tries that have failed in a row, and `why` is what the last one said.
    case looking(failures: Int, why: String?)

    /// `helperCommit` is the commit the helper was built from, and nil for a helper whose build does
    /// not say: every build of a version says that version, so the commit is what tells one from the
    /// next.
    case connected(helperVersion: String, helperCommit: String? = nil)

    /// The helper no longer knows this remote. It has to be paired again at the Mac.
    case removed

    /// The helper speaks no version of the protocol that this app does.
    case unsupported(helperSpeaks: [Int])

    public var isConnected: Bool { if case .connected = self { true } else { false } }
    var isLooking: Bool { if case .looking = self { true } else { false } }
}

/// How a request ended.
public enum Outcome: Equatable, Sendable {
    case done(Reply)
    /// The helper answered that it would not, or could not.
    case refused(RemoteError)
    /// No answer came: there is no connection, or the helper did not reply in time.
    case lost(connected: Bool)
}

public protocol SessionListener: AnyObject {
    func linkChanged(_ link: Link)

    /// The state the helper last sent. Nil once the connection is lost: an old state is not shown as
    /// the present one.
    func stateChanged(_ state: RemoteState?)

    func played(_ event: PlayEvent)
}

/// One remote's conversation with the helper: it says hello with the token, keeps the state the
/// helper sends, matches each reply to its request, and when the connection is lost it looks for the
/// helper again until it is told to stop.
///
/// It has no input or output of its own. The line and the clock are handed in, so the tests run it
/// with neither a network nor a clock.
public final class Session {
    private struct Waiting {
        let id: Int
        let done: (Outcome) -> Void
        let timeout: any Pending
    }

    private let line: any Line
    private let clockwork: any RunningClock
    /// The app's version, which `hello` carries.
    private let app: String
    private weak var listener: (any SessionListener)?

    public private(set) var clock = HelperClock()
    public private(set) var link: Link = .idle
    public private(set) var state: RemoteState?

    private var token: String?
    /// Which connection is the present one. What an earlier one says is dropped.
    private var generation = 0
    private var open = false
    private var nextID = 1
    private var helloID = 0
    private var failures = 0
    /// In the order they were asked.
    private var waiting: [Waiting] = []
    private var retry: (any Pending)?
    /// Something has changed since the try under way was begun, which may have been made at the wrong place.
    private var changed = false
    private var helloTimeout: (any Pending)?

    public init(line: any Line, clock: any RunningClock, app: String, listener: any SessionListener) {
        self.line = line
        clockwork = clock
        self.app = app
        self.listener = listener
    }

    /// Connects with `token`, and stays connected until `stop`.
    public func start(token: String) {
        stop()
        self.token = token
        failures = 0
        connect(nil)
    }

    /// Closes the connection and stops looking for the helper.
    public func stop() {
        token = nil
        if end() { show(.idle) }
    }

    /// Tries again now, when the session is waiting to. A try that is under way goes on, since it may be at
    /// the right place, and when it fails the next comes at once. It is called when the network comes back,
    /// and when a helper has appeared or has another address.
    public func tryNow() {
        guard case let .looking(_, why) = link else { return }
        guard let retry else {
            changed = true
            return
        }
        retry.cancel()
        self.retry = nil
        connect(why)
    }

    /// Sends a request. `done` is called once, on the session's queue, however it ends. What is given
    /// back is the request's `id`, by which a `play` event names the request it follows, or nil when
    /// the request could not be sent, and `done` has then been called already.
    @discardableResult
    public func request(_ request: Request, done: @escaping (Outcome) -> Void = { _ in }) -> Int? {
        guard link.isConnected else {
            done(.lost(connected: false))
            return nil
        }
        let id = nextID
        nextID += 1
        guard line.send(request.text(id: id)) else {
            done(.lost(connected: false))
            return nil
        }
        let timeout = clockwork.after(Self.answerWithin(request)) { [weak self] in
            self?.take(id)?.done(.lost(connected: true))
        }
        waiting.append(Waiting(id: id, done: done, timeout: timeout))
        return id
    }

    private func take(_ id: Int) -> Waiting? {
        waiting.firstIndex { $0.id == id }.map { waiting.remove(at: $0) }
    }

    private func connect(_ why: String?) {
        generation += 1
        let mine = generation
        open = false
        changed = false
        show(.looking(failures: failures, why: why))
        guard mine == generation else { return }
        helloTimeout = clockwork.after(Self.helloWithin) { [weak self] in
            guard let self, mine == generation else { return }
            lost("The helper did not answer.")
        }
        line.open { [weak self] event in
            guard let self, mine == generation else { return }
            switch event {
            case .opened: greet()
            case let .text(message): read(message)
            case let .closed(why): lost(why)
            }
        }
    }

    /// The connection is open. The first thing said on it is hello.
    private func greet() {
        guard let token else { return }
        open = true
        helloID = nextID
        nextID += 1
        if !line.send(Request.hello(token: token, app: app).text(id: helloID)) { lost(nil) }
    }

    private func read(_ message: String) {
        // When it came is noted before anything is done with it: a state is told by that where the helper's clock stands. Behind the
        // answer to hello the app draws its page first, and every line of the lyrics was late by as long as that takes.
        let came = clockwork.tick()
        switch Incoming(reading: message) {
        case let .reply(reply):
            if reply.id == helloID, !link.isConnected { greeted(reply, came) } else { answered(reply, came) }
        case let .state(state): if link.isConnected { keep(state, came) }
        case let .play(event): if link.isConnected { listener?.played(event) }
        case .bye("removed"): finish(.removed)
        case .bye("stopping"): lost("The helper has stopped.")
        case .bye: lost(nil)
        case .unread: break
        }
    }

    private func greeted(_ reply: Reply, _ came: Int) {
        helloTimeout?.cancel()
        helloTimeout = nil
        guard let error = reply.error else {
            failures = 0
            show(.connected(helperVersion: reply.helper ?? "", helperCommit: reply.commit))
            if link.isConnected, let state = reply.state { keep(state, came) }
            return
        }
        switch error.code {
        case Errors.unauthorized: finish(.removed)
        case Errors.unsupportedProtocol: finish(.unsupported(helperSpeaks: error.protocols))
        default: lost(error.message)
        }
    }

    private func answered(_ reply: Reply, _ came: Int) {
        guard let id = reply.id, let asked = take(id) else { return }
        asked.timeout.cancel()
        if let error = reply.error {
            asked.done(.refused(error))
        } else {
            if let state = reply.state { keep(state, came) }
            asked.done(.done(reply))
        }
    }

    private func keep(_ next: RemoteState, _ came: Int) {
        if let at = next.atMillis { clock.saw(helperMillis: at, tick: came) }
        guard next != state else { return }
        state = next
        listener?.stateChanged(next)
    }

    /// The connection is gone, or was never made. Look for the helper again, a little later each time.
    private func lost(_ why: String?) {
        let atOnce = changed && link.isLooking
        guard token != nil, end() else { return }
        failures += 1
        // The next try is there before anybody is told, so that one who then stops the session has stopped it.
        retry = clockwork.after(atOnce ? 0 : Self.retryAfter[min(failures, Self.retryAfter.count) - 1]) { [weak self] in
            self?.retry = nil
            self?.connect(why)
        }
        show(.looking(failures: failures, why: why))
    }

    /// The helper has said something that trying again will not change.
    private func finish(_ link: Link) {
        token = nil
        if end() { show(link) }
    }

    /// Lets go of the present connection and of everything that was waiting on it. False when one who was
    /// told of that has stopped the session, or has started it anew: that then stands.
    private func end() -> Bool {
        generation += 1
        let mine = generation
        retry?.cancel()
        retry = nil
        helloTimeout?.cancel()
        helloTimeout = nil
        if open || link.isLooking { line.close() }
        open = false
        clock.forget()
        let asked = waiting
        waiting = []
        for one in asked {
            one.timeout.cancel()
            one.done(.lost(connected: false))
        }
        if state != nil {
            state = nil
            listener?.stateChanged(nil)
        }
        return mine == generation
    }

    private func show(_ next: Link) {
        guard next != link else { return }
        link = next
        listener?.linkChanged(next)
    }

    /// A connection that has not been greeted within this is given up, as the helper gives up one that
    /// has not said hello. In milliseconds, as every time here.
    public static let helloWithin = 5_000

    /// A request with no reply within this is told so. It is longer than the ten seconds the helper
    /// waits for Music, so that the helper's own answer is the one that is shown.
    public static let usualAnswerWithin = 13_000

    static func answerWithin(_ request: Request) -> Int {
        switch request {
        // Asked of Apple by the helper, which waits twenty seconds for it.
        case .home: 23_000
        // Asked of the place the releases are published at, which the helper gives fifteen.
        case .updates: 18_000
        // A track from outside the library goes into the library first, which the helper waits some
        // fourteen seconds for in all.
        case .addToPlaylist: 17_000
        // The cover of a line of Up Next may take the helper four questions to Apple's search service, some two or three seconds. It
        // looks for one after the other, for those of this remote, three at a time, and for those of another.
        case .artwork: 30_000
        // Of a track that has just begun the helper asks Music nothing for up to fifteen seconds.
        case .lyrics: 30_000
        default: usualAnswerWithin
        }
    }

    /// How long to wait before each new try. The last is repeated, so that a helper that comes back is
    /// found within the ten seconds the specification allows.
    static let retryAfter = [500, 1_000, 2_000, 4_000, 5_000]
}
