// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Network
import RemoteCore

/// What the server hands on: everything but the connections and who may use them. Each method is
/// called on the server's queue.
public protocol RemoteBackend: AnyObject {
    func handle(_ request: Request, id: Int, client: Int, reply: @escaping (String) -> Void)
    /// Hands `reply` the state for the answer to `hello`, read afresh when none is at hand.
    func greet(reply: @escaping ([String: Any]) -> Void)
    func clientsChanged(count: Int)
}

/// The helper's listener: TLS connections that speak the protocol's WebSocket subprotocol and begin
/// with `pair` or `hello`.
///
/// Every connection is encrypted with the helper's own certificate. An address that is not this Mac
/// or the home network is refused before anything is read. Until `hello` carries a token the helper
/// knows, the only other thing answered is `pair`, and that only while the person at the Mac has a
/// pairing open.
public final class RemoteServer {
    /// The version this source is at: the least a build of it calls itself, and what the bare
    /// program the package builds says. `Packaging/Info.plist` has the same.
    public static let sourceVersion = "0.4.0"
    /// The helper's version. Since Dec 24, 2026 each released helper has a number of its own: the
    /// next after the release before it, which `publish-helper.sh` works out and the build writes
    /// into the app. Until then every build said 0.2.0.
    public static let helperVersion: String = stamped("CFBundleShortVersionString", like: #"^[0-9]+\.[0-9]+\.[0-9]+$"#) ?? sourceVersion
    /// The build's number: how many commits led to the one it was built from, so it rises with
    /// every change. Nil for the bare program the package builds.
    public static let helperBuild: Int? = stamped("CFBundleVersion", like: #"^[1-9][0-9]{0,8}$"#).flatMap(Int.init)

    /// A value the build wrote into the helper's own app. Nil in any other program, as the one that
    /// runs the tests is, whatever that program's own bundle says of itself.
    private static func stamped(_ key: String, like pattern: String) -> String? {
        guard Bundle.main.bundleIdentifier == "org.ratecue.remote.helper",
              let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              value.range(of: pattern, options: .regularExpression) != nil else { return nil }
        return value
    }

    /// The commit this helper was built from, which `build-helper.sh` writes into the app. Nil for
    /// the bare program the package builds.
    public static let helperCommit: String? = {
        guard let commit = Bundle.main.object(forInfoDictionaryKey: "RateCueRemoteCommit") as? String,
              !commit.isEmpty, commit.count <= 40 else { return nil }
        return commit
    }()
    public static let serviceType = "_ratecue-remote._tcp"
    /// The most connections from the home network: one for each remote that can be paired, and four
    /// more, for one that is being opened and for one a remote left behind. A device that is put to
    /// sleep says nothing, and its connection counts until `silentFor` is over.
    static let mostFromTheNetwork = HandsetList.most + 4
    /// The most from this Mac itself, which has places of its own. With every place taken by
    /// remotes, the person at the Mac could not even remove the one that takes them. Until
    /// Dec 25, 2026 the two shared eight, with sixteen remotes to pair.
    static let mostFromThisMac = 8
    /// The most of either that have not said hello. When the helper is started again, every remote
    /// comes back in the same moment.
    static let mostStrangers = 8
    static let helloWithin = 5.0
    static let pingEvery = 15.0
    static let silentFor = 45.0
    /// The most requests one client may send in two seconds. A remote sends a handful.
    static let mostRequestsInTwoSeconds = 40

    public enum Reach {
        /// 127.0.0.1 only: nothing but this Mac can connect.
        case thisMacOnly
        /// Every interface, advertised on the local network under this name.
        case homeNetwork(name: String)
    }

    /// Why a connection ended, for the helper's log. A handset that drops off the network does not
    /// say goodbye, so the log tells that apart from a handset that closed the connection itself.
    public enum Leaving: Equatable, Sendable {
        /// The client closed the connection.
        case closed
        /// The connection failed, with what the network said of it.
        case lost(String)
        /// Nothing was heard from the client for this many seconds, pings included.
        case silent(seconds: Int)
        /// The helper ended it: it is stopping, the handset was removed, or the client was refused.
        case ended
    }

    /// The log's line for a client that had said hello and is gone.
    public static func leftLine(_ who: Gatekeeper.Who, _ why: Leaving, connected: Int) -> String {
        let reason: String
        switch why {
        case .closed: reason = "it closed the connection"
        case let .lost(said): reason = "the connection was lost (\(said.prefix(80)))"
        case let .silent(seconds): reason = "nothing was heard from it for \(seconds) seconds"
        case .ended: reason = "the helper ended the connection"
        }
        return "\(inTheLog(who)) left: \(reason). \(connected) connected."
    }

    /// What the log calls a client that has said hello. A remote stands there by its id, and `handsets` at the Mac shows
    /// its name beside that. A report that everybody can read asks for the log, and remotes are named after people.
    private static func inTheLog(_ who: Gatekeeper.Who) -> String {
        switch who {
        case .thisMac: "A client on this Mac"
        case let .handset(handset): "The remote \(handset.id)"
        }
    }

    /// What the log says of a start. The Mac's name is not in it, for the same reason. `paired` is nil where the list of
    /// remotes could not be read.
    public static func startLine(port: UInt16, thisMacOnly: Bool, paired: Int?) -> String {
        "ratecue-remote-helper \(helperVersion)\(helperCommit.map { " (\($0))" } ?? "") is listening on port \(port), "
            + (thisMacOnly ? "for this Mac only." : "on the home network.")
            + (paired.map { " \($0) remote\($0 == 1 ? "" : "s") paired." } ?? " Which remotes are paired is not known.")
    }

    private final class Session {
        let connection: NWConnection
        let scope: PeerScope
        var who: Gatekeeper.Who?
        var lastHeard = Clocks.continuous()
        var lastPing = Clocks.continuous()
        var recentRequests: [Double] = []
        let opened = Clocks.continuous()
        init(_ connection: NWConnection, scope: PeerScope) {
            self.connection = connection
            self.scope = scope
        }
    }

    private let queue: DispatchQueue
    private let identity: HelperIdentity
    private var gatekeeper: Gatekeeper
    /// Whether any remote is paired. On the server's queue.
    var knowsARemote: Bool { !gatekeeper.handsets.handsets.isEmpty }
    /// How many are, and nil where the list of them could not be read yet. On the server's queue.
    public var remotesPaired: Int? { readHandsets == nil ? gatekeeper.handsets.handsets.count : nil }
    public weak var backend: (any RemoteBackend)?
    private var listener: NWListener?
    private var port: UInt16 = 0
    private var sessions: [Int: Session] = [:]
    private var nextClient = 1
    private var timer: DispatchSourceTimer?
    private var stopping = false
    private var lastTended = Clocks.continuous()

    /// Called on the queue with a line for the helper's own log. It carries no token and no search text.
    public var log: (String) -> Void = { _ in }
    /// Called on the queue with the list of handsets as it is to be, to keep it. Only then is it so: where
    /// this throws, the pairing or the removal is refused, and the list stays as it was. Otherwise a remote
    /// would be told that it is paired, or somebody at the Mac that it is not any more, until the helper is
    /// started again.
    public var keepHandsets: (HandsetList) throws -> Void = { _ in }
    /// Set where the list of handsets could not be read as the helper started. It is called on the queue each
    /// time that list is needed, until it gives one. Up to then a remote is told of that, and not that the
    /// helper does not know it: an app would take it for removed, and stop asking.
    private var readHandsets: (() -> (list: HandsetList?, problem: String?))?
    /// What the log last had of a list that could not be read, so that a reason is said once and not at every asking.
    private var saidOfTheList: String?
    /// Where a connection comes from. The tests replace it, since every test connection is from this Mac.
    public var scope: (NWEndpoint) -> PeerScope = RemoteServer.scope(of:)
    /// Called on the queue when the listener has failed after it had started, as it may when the
    /// network under it goes. The helper then ends, and is started again by what started it.
    public var listenerFailed: (String) -> Void = { _ in }
    /// How many are served, and how long one may go without a hello. The tests make them small, or long.
    var mostFromTheNetwork = RemoteServer.mostFromTheNetwork
    var mostStrangers = RemoteServer.mostStrangers
    var helloWithin = RemoteServer.helloWithin
    /// When the log last said that there was no room.
    private var saidNoRoom = -Double.infinity
    /// When the log last said that a connection got nothing, by the line it had for it.
    private var saidRefused: [String: Double] = [:]
    /// Makes a new token: 256 random bits. The tests replace it.
    public var newToken: () throws -> String = { try HelperFile.newToken() }

    public init(identity: HelperIdentity, gatekeeper: Gatekeeper, queue: DispatchQueue) {
        self.identity = identity
        self.gatekeeper = gatekeeper
        self.queue = queue
    }

    /// Starts listening and returns the port. Port 0 lets the system choose one.
    public func start(port: UInt16 = 0, reach: Reach) throws -> UInt16 {
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.autoReplyPing = true
        webSocket.maximumMessageSize = Wire.longestRequest
        webSocket.setClientRequestHandler(queue) { subprotocols, headers in
            // A web page is not a handset: a browser always sends Origin, and a handset never does.
            let fromBrowser = headers.contains { $0.name.lowercased() == "origin" }
            if ProcessInfo.processInfo.environment["RATECUE_REMOTE_DEBUG"] == "1" {
                FileHandle.standardError.write(Data("remote server: subprotocols \(subprotocols), headers \(headers.map { "\($0.name): \($0.value)" })\n".utf8))
            }
            guard !fromBrowser, subprotocols.contains(Wire.subprotocol) else {
                return NWProtocolWebSocket.Response(status: .reject, subprotocol: nil)
            }
            return NWProtocolWebSocket.Response(status: .accept, subprotocol: Wire.subprotocol)
        }
        let tls = NWProtocolTLS.Options()
        guard let ours = sec_identity_create(identity.identity) else { throw NWError.posix(.EINVAL) }
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, ours)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        parameters.allowLocalEndpointReuse = true

        let wanted = NWEndpoint.Port(rawValue: port) ?? .any
        let listener: NWListener
        switch reach {
        case .thisMacOnly:
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: wanted)
            parameters.acceptLocalOnly = true
            listener = try NWListener(using: parameters)
        case let .homeNetwork(name):
            listener = try NWListener(using: parameters, on: wanted)
            var record = NWTXTRecord()
            record["v"] = String(Wire.version)
            record["id"] = String(identity.fingerprint.prefix(16))
            listener.service = NWListener.Service(name: name, type: Self.serviceType, domain: nil, txtRecord: record)
        }

        let ready = DispatchSemaphore(value: 0)
        var failure: NWError?
        listener.stateUpdateHandler = { state in
            switch state {
            case .ready: ready.signal()
            case let .failed(error):
                failure = error
                ready.signal()
            default: break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in self?.accept(connection) }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, failure == nil, let assigned = listener.port?.rawValue else {
            listener.cancel()
            throw failure ?? NWError.posix(.ETIMEDOUT)
        }
        self.listener = listener
        self.port = assigned
        // From here on a failure is not a failure to start: it is the listener going away under a
        // helper that is running, and nothing would be heard again if it were left at that.
        listener.stateUpdateHandler = { [weak self] state in
            guard let self, !self.stopping else { return }
            switch state {
            case let .failed(error): self.listenerFailed("\(error)")
            case .cancelled: self.listenerFailed("it was cancelled")
            case let .waiting(error): self.log("The listener is waiting for the network: \(error)")
            case .ready: self.log("The listener is ready again.")
            default: break
            }
        }

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.tend() }
        timer.resume()
        self.timer = timer
        return assigned
    }

    /// Sends an event to every client that has said hello.
    public func broadcast(_ text: String) {
        for (client, session) in sessions where session.who != nil { send(text, to: client) }
    }

    public func send(_ text: String, to client: Int) {
        guard let session = sessions[client] else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        session.connection.send(content: Data(text.utf8), contentContext: context, isComplete: true, completion: .idempotent)
    }

    /// Tells every client the helper is going, and stops listening.
    public func stop(reason: String = "stopping") {
        stopping = true
        broadcast(Messages.event("bye", ["reason": reason]))
        timer?.cancel()
        listener?.cancel()
        for client in Array(sessions.keys) { drop(client, after: 0.2) }
    }

    public var clientCount: Int { sessions.values.filter { $0.who != nil }.count }

    /// Where a connection comes from, by the address it has.
    public static func scope(of endpoint: NWEndpoint) -> PeerScope {
        guard case let .hostPort(host, _) = endpoint else { return .outside }
        switch host {
        case let .ipv4(address): return PeerScope.classify("\(address)")
        case let .ipv6(address): return PeerScope.classify("\(address)")
        default: return .outside
        }
    }

    // MARK: Connections

    private func accept(_ connection: NWConnection) {
        let from = scope(connection.endpoint)
        guard from != .outside else {
            log("A connection from outside the home network was refused.")
            connection.cancel()
            return
        }
        let open = sessions.values.filter { $0.scope == from }
        let strangers = open.filter { $0.who == nil }.count
        guard open.count < (from == .thisMac ? Self.mostFromThisMac : mostFromTheNetwork), strangers < mostStrangers else {
            sayThereWasNoRoom(from, open: open.count, strangers: strangers)
            connection.cancel()
            return
        }
        let client = nextClient
        nextClient += 1
        sessions[client] = Session(connection, scope: from)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case let .failed(error): self?.forget(client, why: .lost("\(error)"))
            case .cancelled: self?.forget(client, why: .ended)
            default: break
            }
        }
        connection.start(queue: queue)
        receive(client)
    }

    /// Says in the log that a connection found no room, once a minute at most: a remote that finds
    /// none tries again every few seconds. Until Dec 25, 2026 nothing was said, and such a remote
    /// could not be told from one that never reached the helper.
    private func sayThereWasNoRoom(_ from: PeerScope, open: Int, strangers: Int) {
        let now = Clocks.continuous()
        guard now - saidNoRoom >= 60 else { return }
        saidNoRoom = now
        log("A connection from \(Self.place(from)) was turned away for want of room: \(open) are open, and \(strangers) of them have not said hello.")
    }

    /// Says in the log that a connection which never said a good hello got nothing, and why: each such
    /// line once a minute at most. Until Dec 27, 2026 nothing was said, and a remote the helper does
    /// not know could not be told from one that never reached it.
    private func sayItGotNothing(_ session: Session, _ why: String) {
        let line = "A connection from \(Self.place(session.scope)) \(why)", now = Clocks.continuous()
        guard now - (saidRefused[line] ?? -.infinity) >= 60 else { return }
        saidRefused[line] = now
        log(line)
    }

    private static func place(_ scope: PeerScope) -> String { scope == .thisMac ? "this Mac" : "the home network" }

    private func receive(_ client: Int) {
        guard let session = sessions[client] else { return }
        session.connection.receiveMessage { [weak self] data, context, _, error in
            guard let self, let session = self.sessions[client] else { return }
            if let error {
                self.forget(client, why: .lost("\(error)"))
                return
            }
            session.lastHeard = Clocks.continuous()
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            switch metadata?.opcode {
            case .text?:
                if let data { self.read(String(decoding: data, as: UTF8.self), from: client) }
            case .close?:
                self.forget(client, why: .closed)
                return
            default: break  // pings are answered by the framework; pongs only say the client is there
            }
            self.receive(client)
        }
    }

    private func read(_ text: String, from client: Int) {
        guard let session = sessions[client] else { return }
        switch Messages.decode(text) {
        case let .failure(unreadable):
            send(Messages.failure(id: unreadable.id, unreadable.error), to: client)
            if session.who == nil {
                // Without the words of the refusal, which may have some of what was sent.
                sayItGotNothing(session, "was refused: what it sent is no request.")
                drop(client, after: 0.2)
            }
        case let .success((id, request)):
            switch request {
            case let .pair(offered, name):
                pair(offered: offered, name: name, id: id, client: client, session: session)
            case let .hello(token, version, app):
                hello(token: token, version: version, app: app, id: id, client: client, session: session)
            default:
                guard let who = session.who else {
                    refuse(id, client, RemoteError(.unauthorized, "Say hello first."))
                    return
                }
                // A remote sends a handful of requests. One that sends them without end is broken,
                // and is let go before its requests pile up in front of everyone else's.
                let now = Clocks.continuous()
                session.recentRequests = session.recentRequests.filter { now - $0 < 2 } + [now]
                guard session.recentRequests.count <= Self.mostRequestsInTwoSeconds else {
                    log("A client sent more than \(Self.mostRequestsInTwoSeconds) requests in two seconds and was dropped.")
                    refuse(id, client, RemoteError(.badRequest, "Too many requests at once."))
                    return
                }
                if request.isForTheMacOnly {
                    guard who == .thisMac else {
                        send(Messages.failure(id: id, RemoteError(.unauthorized, "That is done at the Mac.")), to: client)
                        return
                    }
                    atTheMac(request, id: id, client: client)
                    return
                }
                backend?.handle(request, id: id, client: client) { [weak self] answer in
                    self?.queue.async { self?.send(answer, to: client) }
                }
            }
        }
    }

    private func hello(token: String, version: Int, app: String, id: Int, client: Int, session: Session) {
        let unread = readTheList("It lets none in until it can, and tries each time one asks.")
        guard let who = gatekeeper.admit(token: token, from: session.scope) else {
            refuse(id, client, unread ?? RemoteError(.unauthorized, "The helper does not know this remote."))
            return
        }
        guard version == Wire.version else {
            refuse(id, client, RemoteError(.unsupportedProtocol, "The helper speaks protocol \(Wire.version)."))
            return
        }
        session.who = who
        log("\(Self.inTheLog(who)) said hello (\(app.prefix(40))). \(clientCount) connected.")
        backend?.clientsChanged(count: clientCount)
        let answer: ([String: Any]) -> Void = { [weak self] state in
            self?.queue.async {
                var fields: [String: Any] = ["helper": Self.helperVersion, "protocols": [Wire.version], "state": state]
                if let commit = Self.helperCommit { fields["commit"] = commit }
                self?.send(Messages.reply(id: id, fields), to: client)
            }
        }
        if let backend { backend.greet(reply: answer) } else { answer([:]) }
    }

    private func pair(offered: String, name: String, id: Int, client: Int, session: Session) {
        let now = Clocks.continuous()
        guard gatekeeper.pairingIsOpen(at: now), let token = try? newToken() else {
            refuse(id, client, RemoteError(.unauthorized, "No pairing is open for this."))
            return
        }
        var after = gatekeeper
        let paired = after.pair(offered: offered, name: name, token: token, from: session.scope, at: now, date: Date())
        if case .success = paired, let refusal = keep(after.handsets, "No remote was paired.") {
            gatekeeper.endPairing(because: refusal.message)
            refuse(id, client, refusal)
            return
        }
        gatekeeper = after
        switch paired {
        case let .success(handset):
            log("Paired the remote \(handset.id).")
            send(Messages.reply(id: id, ["token": token, "helper": helperName(), "handset": handset.id]), to: client)
        case let .failure(error):
            // The remote is told the same as with no pairing open, so that a guess learns nothing. The log is this Mac's
            // own, and says which of the two it was.
            // A remote too many had the code, and the pairing ends with it as well.
            let wrongCode = error.code == .unauthorized
            if !wrongCode { gatekeeper.endPairing(because: error.message) }
            refuse(id, client, error, told: wrongCode ? "was refused: it has not the code of the pairing that is open." : nil)
            if wrongCode, !gatekeeper.pairingIsOpen(at: now) { log("The pairing was ended by wrong tries.") }
        }
    }

    /// Has the list of handsets come from the file at `url` and be kept there. For before the start.
    public func goByTheHandsets(in url: URL = HandsetFile.url) {
        let kept = HandsetFile.load(from: url)
        if let problem = kept.problem { log(problem) }
        saidOfTheList = kept.problem.map(Self.reason)
        if let list = kept.list { gatekeeper.know(list) } else { readHandsets = { HandsetFile.load(from: url) } }
        keepHandsets = { try HandsetFile.write($0, to: url) }
    }

    /// Reads the list of handsets where that could not be done yet. Nil when the helper has it. Otherwise what is
    /// said of it, and `so` for what that means.
    private func readTheList(_ so: String) -> RemoteError? {
        guard let readHandsets else { return nil }
        let kept = readHandsets()
        guard let handsets = kept.list else {
            // Another reason than the log has: a file that can be read now and is damaged, and cannot be moved aside.
            if let problem = kept.problem, Self.reason(problem) != saidOfTheList {
                log(problem)
                saidOfTheList = Self.reason(problem)
            }
            return RemoteError(.handsetsUnavailable, "The helper cannot read its list of remotes on the Mac. \(so)")
        }
        self.readHandsets = nil
        gatekeeper.know(handsets)
        // A list that comes with something to say was damaged and has been moved aside. That, where it went, and that
        // every remote has to pair again, is what the log needs then.
        log(kept.problem ?? "The list of remotes could be read now. Remotes paired: \(handsets.handsets.count).")
        return nil
    }

    /// The reason in what `HandsetFile.load` says, without the system's words after it: those name a file by the
    /// second, and so differ from one reading to the next.
    private static func reason(_ problem: String) -> String { String(problem.prefix { $0 != ":" }) }

    /// Keeps the list as it is to be. Where that fails, what is said of it, and `nothing` for what was not done.
    private func keep(_ handsets: HandsetList, _ nothing: String) -> RemoteError? {
        do {
            try keepHandsets(handsets)
            return nil
        } catch {
            log("The list of remotes could not be kept, and stays as it was: \(error)")
            return RemoteError(.handsetsUnavailable, "The helper could not write its list of remotes on the Mac. \(nothing)")
        }
    }

    /// What the person at the Mac asks through the helper's own commands.
    private func atTheMac(_ request: Request, id: Int, client: Int) {
        let now = Clocks.continuous()
        switch request {
        case .openPairing:
            // Kept without having been read, a list with one more on it would take the place of the whole one.
            if let unread = readTheList("No remote can be paired until it can.") {
                send(Messages.failure(id: id, unread), to: client)
                return
            }
            guard let secret = try? newToken() else {
                send(Messages.failure(id: id, RemoteError(.playFailed, "No random numbers could be had.")), to: client)
                return
            }
            let code = String(format: "%06d", UInt32.random(in: 0..<1_000_000))
            let window = gatekeeper.openPairing(code: code, secret: String(secret.prefix(32)), at: now)
            log("A pairing was opened at the Mac, for \(Int(PairingWindow.lifetime)) seconds.")
            send(Messages.reply(id: id, pairingFields(window, now: now)), to: client)
        case .pairingState:
            var fields: [String: Any] = ["open": gatekeeper.pairingIsOpen(at: now), "seconds": gatekeeper.window?.secondsLeft(at: now) ?? 0]
            if let paired = gatekeeper.lastPaired { fields["paired"] = ["id": paired.id, "name": paired.name] }
            if let problem = gatekeeper.lastProblem { fields["problem"] = problem }
            send(Messages.reply(id: id, fields), to: client)
        case .handsets:
            if let unread = readTheList("It tries again each time it is asked.") {
                send(Messages.failure(id: id, unread), to: client)
                return
            }
            let connected = Set(sessions.values.compactMap { session -> String? in
                if case let .handset(handset)? = session.who { return handset.id }
                return nil
            })
            send(Messages.reply(id: id, ["handsets": gatekeeper.handsets.handsets.map { handset in
                ["id": handset.id, "name": handset.name, "pairedAt": Messages.stamp(handset.pairedAt), "connected": connected.contains(handset.id)] as [String: Any]
            }]), to: client)
        case let .forget(handsetID):
            if let unread = readTheList("No remote was removed.") {
                send(Messages.failure(id: id, unread), to: client)
                return
            }
            var after = gatekeeper
            guard after.forget(id: handsetID) else {
                send(Messages.failure(id: id, RemoteError(.badRequest, "No remote has that identifier.")), to: client)
                return
            }
            if let refusal = keep(after.handsets, "The remote is still paired, and its token still works.") {
                send(Messages.failure(id: id, refusal), to: client)
                return
            }
            gatekeeper = after
            log("The remote \(handsetID) was removed at the Mac.")
            // A handset that was removed is told so, and its connections are closed.
            for (other, session) in sessions {
                if case let .handset(handset)? = session.who, handset.id == handsetID {
                    send(Messages.event("bye", ["reason": "removed"]), to: other)
                    drop(other, after: 0.2)
                }
            }
            send(Messages.reply(id: id), to: client)
        case .homeLeave, .windowAccess, .homeCheck, .updatesSwitch:
            // About Apple Music, Music's window and the check for updates, and not about who may
            // connect: the backend has the answer.
            guard let backend else {
                let none = if case .updatesSwitch = request { RemoteError(UpdatesFailure.notInThisHelper) } else { RemoteError(HomeFailure.notInThisHelper) }
                send(Messages.failure(id: id, none), to: client)
                return
            }
            backend.handle(request, id: id, client: client) { [weak self] answer in
                self?.queue.async { self?.send(answer, to: client) }
            }
        default: break
        }
    }

    private func pairingFields(_ window: PairingWindow, now: Double) -> [String: Any] {
        let hosts = LocalAddresses.ipv4()
        var fields: [String: Any] = [
            "digits": TypedCode(code: window.code, certificate: identity.fingerprint).digits,
            "code": window.code, "seconds": window.secondsLeft(at: now), "certificate": identity.fingerprint,
            "check": Fingerprint.checkNumber(forCertificate: identity.fingerprint), "port": Int(port), "hosts": hosts
        ]
        if let host = hosts.first {
            fields["link"] = PairingLink(host: host, port: Int(port), certificate: identity.fingerprint, secret: window.secret).text
        }
        return fields
    }

    private func helperName() -> String {
        listener?.service?.name ?? Host.current().localizedName ?? "RateCue Remote helper"
    }

    private func refuse(_ id: Int, _ client: Int, _ error: RemoteError, told why: String? = nil) {
        if let session = sessions[client], session.who == nil { sayItGotNothing(session, why ?? "was refused with \"\(error.message)\"") }
        send(Messages.failure(id: id, error), to: client)
        drop(client, after: 0.2)
    }

    /// Once a second: close what has not said hello in time or has gone silent, and ping the rest.
    private func tend() {
        let now = Clocks.continuous()
        // This runs every second. A long gap means the helper was not running: the Mac slept, or the
        // helper was held. No client could have been heard in that time, so none is blamed for it:
        // each is given the full silence again, and pinged at once to learn whether it is still there.
        if now - lastTended > 10 {
            log("The helper was not running for \(Int(now - lastTended)) seconds. \(sessions.count) connection\(sessions.count == 1 ? "" : "s") kept, to be checked.")
            for session in sessions.values {
                session.lastHeard = now
                session.lastPing = now - Self.pingEvery
            }
        }
        lastTended = now
        for (client, session) in sessions {
            if session.who == nil, now - session.opened > helloWithin {
                sayItGotNothing(session, "was closed, since no good hello came in time.")
                drop(client, after: 0)
            } else if now - session.lastHeard > Self.silentFor {
                drop(client, after: 0, why: .silent(seconds: Int(Self.silentFor)))
            } else if session.who != nil, now - session.lastPing >= Self.pingEvery {
                session.lastPing = now
                let metadata = NWProtocolWebSocket.Metadata(opcode: .ping)
                let context = NWConnection.ContentContext(identifier: "ping", metadata: [metadata])
                session.connection.send(content: Data(), contentContext: context, isComplete: true, completion: .idempotent)
            }
        }
    }

    private func drop(_ client: Int, after delay: Double, why: Leaving = .ended) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            // Forgotten before the connection is cancelled, so that the reason given here is the
            // one the log has, and not the cancelling.
            self?.forget(client, why: why)
        }
    }

    private func forget(_ client: Int, why: Leaving) {
        guard let session = sessions.removeValue(forKey: client) else { return }
        session.connection.cancel()
        if let who = session.who {
            log(Self.leftLine(who, why, connected: clientCount))
            backend?.clientsChanged(count: clientCount)
        }
    }
}
