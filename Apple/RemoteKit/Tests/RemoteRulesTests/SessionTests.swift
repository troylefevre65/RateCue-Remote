// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct SessionTests {
    /// What the session told, in its order.
    private final class Heard: SessionListener {
        private(set) var links: [Link] = []
        private(set) var states: [RemoteState?] = []
        private(set) var plays: [PlayEvent] = []

        func linkChanged(_ link: Link) { links.append(link) }
        func stateChanged(_ state: RemoteState?) { states.append(state) }
        func played(_ event: PlayEvent) { plays.append(event) }
    }

    /// Keeps every connection that was opened, for a test that speaks for one that is gone.
    private final class LineOfMany: Line {
        private(set) var connections: [(LineEvent) -> Void] = []
        private(set) var sent: [String] = []

        func open(_ heard: @escaping (LineEvent) -> Void) { connections.append(heard) }
        func close() {}

        func send(_ text: String) -> Bool {
            sent.append(text)
            return true
        }
    }

    private let line = HandLine()
    private let clock = HandClock()
    private let heard = Heard()
    private let session: Session
    private let replies: [String: JSONObject]
    private let events: [String: JSONObject]

    init() throws {
        session = Session(line: line, clock: clock, app: "0.1.0 (1)", listener: heard)
        replies = try Fixtures.read("replies.json")
        events = try Fixtures.read("events.json")
    }

    /// The helper's good answer to the hello sent last. The `id` is the session's own, so the reply is
    /// made to match.
    private func greet(_ more: JSONObject = [:]) throws {
        let reply = try #require(replies["hello"])
        line.hear(reply.merging(["id": .whole(line.lastID)]) { $1 }.merging(more) { $1 })
    }

    /// Plays the helper's part up to a good hello.
    private func connect() throws {
        session.start(token: "token")
        line.hear(.opened)
        try greet()
    }

    /// The app draws its first page as it hears that it is connected. The state that came with that is no older for it.
    @Test func theHelpersClockIsReadByWhenItsAnswerCameAndNotByWhenTheAppGotToIt() throws {
        final class Drawing: SessionListener {
            let clock: HandClock
            init(_ clock: HandClock) { self.clock = clock }
            func linkChanged(_ link: Link) { if link.isConnected { clock.pass(80) } }
            func stateChanged(_: RemoteState?) {}
            func played(_: PlayEvent) {}
        }
        let app = Drawing(clock)
        let session = Session(line: line, clock: clock, app: "0.1.0 (1)", listener: app)
        session.start(token: "token")
        line.hear(.opened)
        try greet()
        let at = try #require(session.state?.atMillis)
        #expect(session.clock.millis(at: clock.now) == at + 80)
        withExtendedLifetime(app) {}
    }

    @Test func itSaysHelloWithTheTokenAndIsConnectedWhenTheHelperAnswers() throws {
        session.start(token: "the token")
        #expect(session.link == .looking(failures: 0, why: nil))
        #expect(line.opened == 1)
        #expect(line.sent.isEmpty, "Nothing is sent before the connection is open.")

        line.hear(.opened)
        #expect(line.last.text("type") == "hello")
        #expect(line.last.text("token") == "the token")
        #expect(line.last.whole("protocol") == 0)
        #expect(line.last.text("app") == "0.1.0 (1)")

        try greet()
        #expect(session.link == .connected(helperVersion: "0.1.0"))
        #expect(session.state?.track?.title == "Take Five")
        #expect(heard.links == [.looking(failures: 0, why: nil), .connected(helperVersion: "0.1.0")])
        #expect(heard.states.count == 1)
    }

    @Test func aStateEventReplacesTheStateAndTheSameStateIsNotToldTwice() throws {
        try connect()
        line.hear(try #require(events["stateWithoutRateCue"]))
        #expect(session.state?.music.player == .paused)
        #expect(session.state?.format.available == false)
        line.hear(try #require(events["stateWithoutRateCue"]))
        #expect(heard.states.count == 2)
    }

    @Test func aHandsetTheHelperDoesNotKnowIsToldSoAndDoesNotTryAgain() {
        session.start(token: "an old token")
        line.hear(.opened)
        line.hear(.text(#"{"id":\#(line.lastID),"ok":false,"error":"unauthorized","message":"The helper does not know this handset."}"#))
        #expect(session.link == .removed)
        clock.pass(60_000)
        #expect(line.opened == 1)
        #expect(session.link == .removed)
    }

    @Test func aHelperOfAnotherProtocolIsToldSoAndNotTriedAgain() {
        session.start(token: "token")
        line.hear(.opened)
        line.hear(.text(
            #"{"id":\#(line.lastID),"ok":false,"error":"unsupportedProtocol","message":"The helper speaks protocol 1.","protocols":[1,2]}"#
        ))
        #expect(session.link == .unsupported(helperSpeaks: [1, 2]))
        clock.pass(60_000)
        #expect(line.opened == 1)
    }

    @Test func aLostConnectionIsLookedForAgainAndNeverLongerThanFiveSecondsApart() throws {
        try connect()
        line.hear(.closed("The network is gone."))
        #expect(session.link == .looking(failures: 1, why: "The network is gone."))
        #expect(session.state == nil, "An old state is not shown as the present one.")
        let told = try #require(heard.states.last)
        #expect(told == nil)

        var last = clock.now
        var gaps: [Int] = []
        for _ in 0..<8 {
            let before = line.opened
            while line.opened == before, clock.now - last < 60_000 { clock.pass(100) }
            gaps.append(clock.now - last)
            last = clock.now
            line.hear(.closed(nil))
        }
        #expect(gaps == [500, 1_000, 2_000, 4_000, 5_000, 5_000, 5_000, 5_000])
    }

    @Test func theCommitTheHelperWasBuiltFromIsKeptWhenItsHelloSaysIt() throws {
        session.start(token: "token")
        line.hear(.opened)
        try greet(["commit": "77c95fa-dirty"])
        #expect(session.link == .connected(helperVersion: "0.1.0", helperCommit: "77c95fa-dirty"))

        // The helper is changed for one whose build does not say, and the commit of the other is not kept.
        line.hear(.closed(nil))
        clock.pass(500)
        line.hear(.opened)
        try greet()
        #expect(session.link == .connected(helperVersion: "0.1.0", helperCommit: nil))
    }

    @Test func aHelperThatComesBackIsFoundAndTheCountStartsOver() throws {
        try connect()
        line.hear(.closed(nil))
        clock.pass(500)
        #expect(line.opened == 2)
        line.hear(.opened)
        try greet()
        #expect(session.link == .connected(helperVersion: "0.1.0"))
        line.hear(.closed(nil))
        #expect(session.link == .looking(failures: 1, why: nil))
    }

    @Test func aConnectionThatIsNeverGreetedIsGivenUpAfterFiveSeconds() {
        session.start(token: "token")
        line.hear(.opened)
        clock.pass(4_999)
        #expect(session.link == .looking(failures: 0, why: nil))
        clock.pass(1)
        #expect(session.link == .looking(failures: 1, why: "The helper did not answer."))
        #expect(line.closed == 1)
    }

    @Test func whatAnEarlierConnectionSaysIsDropped() throws {
        let line = LineOfMany()
        let session = Session(line: line, clock: clock, app: "0.1.0 (1)", listener: heard)
        session.start(token: "token")
        let first = try #require(line.connections.first)
        first(.closed(nil))
        clock.pass(500)
        #expect(line.connections.count == 2)
        first(.opened)
        first(.text(JSON.object(try #require(replies["hello"])).written))
        #expect(session.link.isLooking)
        #expect(line.sent.isEmpty, "A hello is not sent because a dead connection said it was open.")
    }

    @Test func aRequestIsAnsweredByTheReplyWithItsId() throws {
        try connect()
        var outcomes: [Outcome] = []
        session.request(.transport(.next)) { outcomes.append($0) }
        session.request(.musicVolume(60)) { outcomes.append($0) }
        let volume = line.lastID
        let next = volume - 1
        line.hear(.text(#"{"id":\#(volume),"ok":false,"error":"volumeLocked","message":"Only 100."}"#))
        line.hear(.text(#"{"id":\#(next),"ok":true}"#))
        try #require(outcomes.count == 2)
        guard case let .refused(error) = outcomes[0] else { Issue.record("The first was not refused: \(outcomes[0])"); return }
        #expect(error.code == Errors.volumeLocked)
        guard case .done = outcomes[1] else { Issue.record("The second was not done: \(outcomes[1])"); return }
        // A second reply with the same id has no request left to answer.
        line.hear(.text(#"{"id":\#(next),"ok":true}"#))
        #expect(outcomes.count == 2)
    }

    @Test func aRequestWithNoReplyIsToldSoOnceTheHelperWouldHaveAnswered() throws {
        try connect()
        var outcome: Outcome?
        session.request(.state) { outcome = $0 }
        // The helper answers `musicTimeout` at ten seconds. The remote waits for that answer.
        #expect(Session.usualAnswerWithin > 10_000)
        clock.pass(Session.usualAnswerWithin - 1)
        #expect(outcome == nil)
        clock.pass(1)
        #expect(outcome == .lost(connected: true))
    }

    @Test func homeIsWaitedForLongerThanTheHelperWaitsForApple() throws {
        try connect()
        var outcome: Outcome?
        session.request(.home) { outcome = $0 }
        let id = line.lastID
        // The helper waits twenty seconds for Apple. An answer that comes in the nineteenth is taken,
        // where other requests are given up at thirteen.
        let within = Session.answerWithin(.home)
        #expect(within > 20_000)
        clock.pass(19_000)
        #expect(outcome == nil)
        line.hear(.text(#"{"id":\#(id),"ok":true,"home":{"sections":[]}}"#))
        guard case let .done(reply)? = outcome else { Issue.record("Home was not taken: \(String(describing: outcome))"); return }
        #expect(try #require(reply.home).sections.isEmpty)

        // With no answer at all it is told so, once the helper would have said that Apple Music did not
        // answer.
        var second: Outcome?
        session.request(.home) { second = $0 }
        clock.pass(within - 1)
        #expect(second == nil)
        clock.pass(1)
        #expect(second == .lost(connected: true))
    }

    @Test func aCoverThatTheHelperHasToLookForIsWaitedForLonger() throws {
        try connect()
        var outcome: Outcome?
        session.request(.artwork(ref: "words-a095e9867329d74a", size: Wire.lineArtwork)) { outcome = $0 }
        // It stood behind the covers that another handset asked for.
        let id = line.lastID
        clock.pass(20_000)
        #expect(outcome == nil)
        line.hear(.text(#"{"id":\#(id),"ok":true,"mime":"image/jpeg","data":"/9j/4AAQ"}"#))
        guard case let .done(reply)? = outcome else { Issue.record("The cover was not taken: \(String(describing: outcome))"); return }
        #expect(reply.artworkData == "/9j/4AAQ")

        var second: Outcome?
        session.request(.artwork(ref: "words-a095e9867329d74a", size: Wire.lineArtwork)) { second = $0 }
        clock.pass(29_999)
        #expect(second == nil)
        clock.pass(1)
        #expect(second == .lost(connected: true))
    }

    @Test func aRequestIsNotSentWithoutAConnectionAndOneInFlightIsToldWhenItIsLost() throws {
        var outcome: Outcome?
        session.request(.state) { outcome = $0 }
        #expect(outcome == .lost(connected: false))
        #expect(line.sent.isEmpty)

        try connect()
        outcome = nil
        session.request(.transport(.play)) { outcome = $0 }
        line.hear(.closed(nil))
        #expect(outcome == .lost(connected: false))
    }

    @Test func byeSaysWhetherToLookAgain() throws {
        try connect()
        line.hear(try #require(events["bye"]))
        #expect(session.link == .looking(failures: 1, why: "The helper has stopped."))

        try connect()
        line.hear(.text(#"{"type":"bye","reason":"removed"}"#))
        #expect(session.link == .removed)
        clock.pass(60_000)
        #expect(session.link == .removed)
    }

    @Test func aPlayEventIsPassedOn() throws {
        try connect()
        line.hear(try #require(events["playSkipping"]))
        #expect(heard.plays == [PlayEvent(request: 7, stage: .skipping, track: 2, of: 3)])
    }

    @Test func stoppingClosesTheConnectionAndLooksNoMore() throws {
        try connect()
        session.stop()
        #expect(session.link == .idle)
        #expect(line.closed == 1)
        #expect(session.state == nil)
        line.hear(try #require(events["state"]))
        #expect(session.state == nil)
        clock.pass(60_000)
        #expect(line.opened == 1)
    }

    @Test func tryNowDoesNotWaitOutTheDelay() throws {
        try connect()
        for _ in 0..<5 {
            line.hear(.closed(nil))
            clock.pass(5_000)
        }
        line.hear(.closed(nil))
        let opened = line.opened
        session.tryNow()
        #expect(line.opened == opened + 1)
        // And it begins no other while a try is already under way.
        session.tryNow()
        #expect(line.opened == opened + 1)
    }

    @Test func whatChangesDuringATryIsTriedAsSoonAsThatOneHasFailed() throws {
        try connect()
        for _ in 0..<5 {
            line.hear(.closed(nil))
            clock.pass(5_000)
        }
        // Bonjour shows the helper at another address while a try is under way at the old one.
        let opened = line.opened
        session.tryNow()
        #expect(line.opened == opened)
        line.hear(.closed("No route to host"))
        clock.pass(1)
        #expect(line.opened == opened + 1)
        // Once for what has changed. After that the delay is what it was.
        line.hear(.closed("No route to host"))
        clock.pass(4_999)
        #expect(line.opened == opened + 1)
        clock.pass(1)
        #expect(line.opened == opened + 2)
    }

    @Test func whatChangedDuringATryThatGotThroughHastensNothingLater() throws {
        session.start(token: "token")
        session.tryNow()
        line.hear(.opened)
        line.hear(.text(#"{"id":\#(line.lastID),"ok":true,"helper":"0.3.10","protocols":[0]}"#))
        #expect(session.link.isConnected)
        line.hear(.closed(nil))
        clock.pass(499)
        #expect(line.opened == 1)
        clock.pass(1)
        #expect(line.opened == 2)
    }

    // MARK: What is odd

    @Test func eachRequestIsWaitedForAsLongAsTheHelperMayTakeOverIt() throws {
        try connect()
        let nothing = ItemReference([:])
        for (request, within) in [
            (Request.home, 23_000), (.updates(), 18_000), (.addToPlaylist(ref: "track-4102", playlist: nothing), 17_000), (.playNext(nothing), 13_000)
        ] {
            var outcome: Outcome?
            session.request(request) { outcome = $0 }
            clock.pass(within - 1)
            #expect(outcome == nil, "\(request)")
            clock.pass(1)
            #expect(outcome == .lost(connected: true), "\(request)")
        }
    }

    @Test func whatComesBeforeHelloIsAnsweredIsPassedOver() throws {
        session.start(token: "token")
        line.hear(.opened)
        line.hear(try #require(events["state"]))
        line.hear(try #require(events["playSkipping"]))
        line.hear(.text(#"{"id":\#(line.lastID + 1),"ok":true,"helper":"0.1.0"}"#))
        #expect(session.link == .looking(failures: 0, why: nil))
        #expect(session.state == nil && heard.states.isEmpty && heard.plays.isEmpty)
        try greet()
        #expect(session.link.isConnected)
    }

    @Test func theHelpersClockIsKnownFromItsStatesForAsLongAsItIsConnected() throws {
        try connect()
        let made = 1_797_871_325_120
        #expect(session.clock.millis(at: clock.now) == made)
        // One made a second later that took a second and a half to come says nothing better.
        clock.pass(2_500)
        line.hear(.text(#"{"type":"state","at":"2026-12-21T16:42:06.120Z","music":{"running":true}}"#))
        #expect(session.clock.millis(at: clock.now) == made + 2_500)
        line.hear(.closed(nil))
        #expect(session.clock.millis(at: clock.now) == nil)
    }

    @Test func whyThereIsNoConnectionIsSaidUntilTheNextTryHasEnded() throws {
        session.start(token: "token")
        line.hear(.opened)
        line.hear(.text(#"{"id":\#(line.lastID),"ok":false,"error":"badRequest","message":"Not now."}"#))
        #expect(session.link == .looking(failures: 1, why: "Not now."))
        clock.pass(500)
        #expect(line.opened == 2)
        #expect(session.link == .looking(failures: 1, why: "Not now."))
        session.tryNow()
        #expect(line.opened == 2, "A try is under way already.")
        line.hear(.closed("The network is gone."))
        session.tryNow()
        #expect(line.opened == 3)
        #expect(session.link == .looking(failures: 2, why: "The network is gone."))
        // The try that was waited for is not made as well.
        clock.pass(4_999)
        #expect(line.opened == 3)
        // A bye for a reason this build does not know is a connection lost, and there is nothing to say of it.
        line.hear(.opened)
        try greet()
        line.hear(.text(#"{"type":"bye","reason":"protocol"}"#))
        #expect(session.link == .looking(failures: 1, why: nil))
    }

    @Test func whatTheLineDoesNotTakeIsLostAtOnce() throws {
        try connect()
        line.takes = false
        var outcomes: [Outcome] = []
        #expect(session.request(.state) { outcomes.append($0) } == nil)
        #expect(outcomes == [.lost(connected: false)])
        clock.pass(60_000)
        #expect(outcomes.count == 1)
        // A hello that is not taken is a try that has failed, and the line is closed.
        line.hear(.closed(nil))
        clock.pass(500)
        let closed = line.closed
        line.hear(.opened)
        #expect(session.link == .looking(failures: 2, why: nil))
        #expect(line.closed == closed + 1)
    }

    @Test func nothingIsWaitedForOnceItHasEnded() throws {
        try connect()
        #expect(clock.waiting == 0, "The hello was answered.")
        session.request(.state)
        #expect(clock.waiting == 1)
        line.hear(.text(#"{"id":\#(line.lastID),"ok":true}"#))
        #expect(clock.waiting == 0)
        session.request(.state)
        session.stop()
        #expect(clock.waiting == 0)
    }

    /// The three ways a loss is told: the state is gone, a request has no answer, the helper is looked for.
    private enum Told: CaseIterable { case state, request, link }

    /// Does something once, as it is told of one of them.
    private final class Acting: SessionListener {
        var due: Told?
        var act: () -> Void = {}

        func told(_ by: Told) {
            guard by == due else { return }
            due = nil
            act()
        }

        func linkChanged(_ link: Link) { if case .looking(failures: 1, why: _) = link { told(.link) } }
        func stateChanged(_ state: RemoteState?) { if state == nil { told(.state) } }
        func played(_ event: PlayEvent) {}
    }

    @Test(arguments: Told.allCases, [false, true])
    private func whoStopsOrStartsItAsItTellsOfALossIsHeard(_ told: Told, starts: Bool) throws {
        let acting = Acting()
        let session = Session(line: line, clock: clock, app: "0.1.0 (1)", listener: acting)
        acting.act = { [unowned session] in if starts { session.start(token: "another") } else { session.stop() } }
        session.start(token: "token")
        line.hear(.opened)
        try greet()
        session.request(.upNext) { [unowned acting] _ in acting.told(.request) }
        acting.due = told
        let opened = line.opened
        line.hear(.closed(nil))
        #expect(acting.due == nil, "It was told.")
        // A connection that is not greeted is given up after five seconds, and another is made.
        clock.pass(starts ? 4_000 : 60_000)
        #expect(line.opened == opened + (starts ? 1 : 0))
        #expect(session.link == (starts ? .looking(failures: 0, why: nil) : .idle))
    }

    /// As it begins to look, and as it is connected.
    @Test(arguments: [Link.looking(failures: 0, why: nil), .connected(helperVersion: "0.1.0")])
    func whoStopsItAsItTellsWhereItIsIsHeard(_ at: Link) throws {
        final class Stopping: SessionListener {
            weak var session: Session?
            private(set) var states = 0
            private let at: Link
            init(_ at: Link) { self.at = at }
            func linkChanged(_ link: Link) { if link == at { session?.stop() } }
            func stateChanged(_ state: RemoteState?) { states += 1 }
            func played(_ event: PlayEvent) {}
        }
        let stopping = Stopping(at)
        let session = Session(line: line, clock: clock, app: "0.1.0 (1)", listener: stopping)
        stopping.session = session
        session.start(token: "token")
        line.hear(.opened)
        if !line.sent.isEmpty { try greet() }
        clock.pass(60_000)
        #expect(session.link == .idle)
        #expect(line.opened == (at.isConnected ? 1 : 0))
        #expect(stopping.states == 0, "A session that was stopped has no state to tell.")
        #expect(session.state == nil)
        #expect(clock.waiting == 0)
    }

    @Test func stoppingWhileItLooksClosesTheConnectionBeingMade() {
        session.start(token: "token")
        session.stop()
        #expect(line.closed == 1)
        line.hear(.opened)
        #expect(line.sent.isEmpty)
        clock.pass(60_000)
        #expect(session.link == .idle && line.opened == 1)
    }

    @Test func theStateInAReplyIsToldBeforeTheRequestEnds() throws {
        try connect()
        var player: Player?
        let id = session.request(.state) { [session] _ in player = session.state?.music.player }
        #expect(id == line.lastID)
        line.hear(.text(#"{"id":\#(line.lastID),"ok":true,"state":{"music":{"running":true,"player":"paused"}}}"#))
        #expect(player == .paused)
    }

    // MARK: Pairing

    /// An attempt under way and how it ended. The app has to hold an attempt, since neither the line nor
    /// the clock does.
    private final class Attempt {
        private(set) var attempt: PairingAttempt?
        private(set) var result: PairingAttempt.Result?

        init(_ line: HandLine, _ clock: HandClock, _ proof: Proof, name: String = "Remote") {
            attempt = PairingAttempt(line: line, clock: clock, proof: proof, name: name) { [weak self] in self?.result = $0 }
            attempt?.start()
        }
    }

    @Test func pairingSendsTheSecretAndIsGivenAToken() throws {
        let secret = "0123456789abcdef0123456789abcdef"
        let pairing = Attempt(line, clock, .secret(secret), name: "Living room remote")
        line.hear(.opened)
        #expect(line.last.text("type") == "pair")
        #expect(line.last.whole("id") == 1)
        #expect(line.last.text("secret") == secret)
        #expect(line.last["code"] == nil)
        #expect(line.last.text("name") == "Living room remote")
        line.hear(try #require(replies["paired"]))
        let token = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
        #expect(pairing.result == .paired(token: token, helper: "Hi-Fi Mac", handset: "5a1b2c3d"))
        #expect(line.closed == 1, "The pairing's connection is closed. The session opens its own.")
    }

    @Test func pairingByTheTypedCodeSendsTheCodeAndNoSecret() {
        let pairing = Attempt(line, clock, .code("123456"))
        line.hear(.opened)
        #expect(line.last.text("code") == "123456")
        #expect(line.last["secret"] == nil)
        line.hear(.text(#"{"id":1,"ok":true,"token":"abc","helper":"Hi-Fi Mac","handset":"5a1b2c3d"}"#))
        #expect(pairing.result == .paired(token: "abc", helper: "Hi-Fi Mac", handset: "5a1b2c3d"))
    }

    @Test func pairingThatIsRefusedOrUnansweredSaysWhich() throws {
        let refused = Attempt(line, clock, .code("000000"))
        line.hear(.opened)
        line.hear(try #require(replies["refusedPairing"]))
        #expect(refused.result == .refused(code: Errors.unauthorized, message: "No pairing is open for this."))

        let unanswered = Attempt(line, clock, .code("000000"))
        line.hear(.opened)
        clock.pass(Session.usualAnswerWithin)
        #expect(unanswered.result == .lost("The helper did not answer."))

        let gone = Attempt(line, clock, .code("000000"))
        line.hear(.opened)
        line.hear(.closed("The helper cannot be reached."))
        #expect(gone.result == .lost("The helper cannot be reached."))

        // These were sent nothing, so another helper may be the one that is meant.
        let unreached = Attempt(line, clock, .code("000000"))
        line.hear(.closed("The helper cannot be reached."))
        #expect(unreached.result == .failed("The helper cannot be reached."))

        let silent = Attempt(line, clock, .code("000000"))
        clock.pass(Session.usualAnswerWithin)
        #expect(silent.result == .failed("The helper did not answer."))
    }

    @Test func aPairingTellsOfItsConnectionBeforeAnythingIsSent() {
        var sentThen: [Int] = []
        let attempt = PairingAttempt(line: line, clock: clock, proof: .code("123456"), name: "Remote", connected: { [line] in sentThen.append(line.sent.count) }) { _ in }
        attempt.start()
        #expect(sentThen.isEmpty)
        line.hear(.opened)
        #expect(sentThen == [0])
        #expect(line.sent.count == 1)
    }

    @Test func aPairingThatWasCancelledSaysNothingMore() {
        let pairing = Attempt(line, clock, .code("123456"))
        line.hear(.opened)
        pairing.attempt?.cancel()
        line.hear(.text(#"{"id":1,"ok":true,"token":"abc","helper":"Hi-Fi Mac","handset":"5a1b2c3d"}"#))
        clock.pass(20_000)
        #expect(pairing.result == nil)
    }

    /// A reply to something else, one with an empty token, and a line that does not take the request.
    @Test func pairingTakesTheReplyToItsOwnRequestAndNoneWithoutAToken() {
        let pairing = Attempt(line, clock, .code("123456"))
        line.hear(.opened)
        line.hear(.text(#"{"id":2,"ok":true,"token":"abc"}"#))
        #expect(pairing.result == nil)
        line.hear(.text(#"{"id":1,"ok":true,"token":""}"#))
        #expect(pairing.result == .refused(code: Errors.badRequest, message: "The helper gave no token."))

        line.takes = false
        let unsent = Attempt(line, clock, .code("123456"))
        line.hear(.opened)
        #expect(unsent.result == .failed(nil))
    }
}
