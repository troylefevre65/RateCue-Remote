// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

/// The passcode by which Music at the Mac takes the helper for one of its remotes: the request, how its
/// answer is read, when the helper is asked how it stands, and what there is to show.
@Suite struct PasscodeTests {
    /// What the watch asked for and told.
    private final class Told {
        var sent: [PasscodeWatch.Asking] = []
        var changes = 0
        var taken = 0
    }

    private let clock = HandClock()
    private let told = Told()
    private let watch: PasscodeWatch
    private let screen = "Up Next"

    init() {
        let told = self.told
        watch = PasscodeWatch(clock: clock, send: { told.sent.append($0) }, changed: { told.changes += 1 }, taken: { told.taken += 1 })
    }

    private var sent: [PasscodeWatch.Asking] { told.sent }
    private var asked: [Bool?] { told.sent.map(\.open) }

    private func reply(_ fields: String, _ here: SourceLocation = #_sourceLocation) -> Reply {
        guard case let .reply(reply) = Incoming(reading: #"{"id":47,"ok":true,"musicPairing":{\#(fields)}}"#) else {
            Issue.record("This makes no reply: \(fields)", sourceLocation: here)
            return Reply(id: nil)
        }
        return reply
    }

    private func waiting(_ digits: String = "4821", seconds: Int = 300) -> Reply {
        reply(#""open":true,"added":false,"passcode":"\#(digits)","name":"RateCue Remote","seconds":\#(seconds)"#)
    }

    private func waits(_ digits: String = "4821", seconds: Int = 300) -> Outcome { .done(waiting(digits, seconds: seconds)) }
    private var added: Outcome { .done(reply(#""open":false,"added":true"#)) }
    private var nothing: Outcome { .done(reply(#""open":false,"added":false"#)) }

    private func digits(_ digits: String, minutes: Int = 5) -> PasscodeWatch.Shown { .digits(digits, name: "RateCue Remote", minutes: minutes) }

    /// Ends the asking at this place among those that were sent.
    private func answer(_ index: Int, _ outcome: Outcome, _ here: SourceLocation = #_sourceLocation) {
        guard sent.indices.contains(index) else { Issue.record("There was no asking \(index).", sourceLocation: here); return }
        watch.answered(sent[index], outcome)
    }

    /// Connected and in sight, with the digits on the screen.
    private func begun() {
        watch.seen(by: screen)
        watch.connected()
        watch.begin()
        answer(0, waits())
    }

    // MARK: The messages

    @Test func theRequestSaysWhetherToOpenOrToCloseAndOtherwiseChangesNothing() {
        func written(_ request: Request) -> JSONObject? { JSON(parsing: request.text(id: 46))?.asObject }
        #expect(written(.musicPairing()) == ["id": 46, "type": "musicPairing"])
        #expect(written(.musicPairing(open: true)) == ["id": 46, "type": "musicPairing", "open": .flag(true)])
        #expect(written(.musicPairing(open: false)) == ["id": 46, "type": "musicPairing", "open": .flag(false)])
    }

    @Test func theAnswerIsReadAndOneThatWaitsForDigitsItDoesNotSayIsNone() {
        #expect(waiting("0042", seconds: 12).passcode == Passcode(open: true, digits: "0042", name: "RateCue Remote", seconds: 12))
        #expect(reply(#""open":false,"added":true"#).passcode == Passcode(open: false, added: true))
        #expect(reply(#""open":false"#).passcode == Passcode(open: false))
        #expect(reply(#""open":true,"passcode":" 4821 ","name":" ","seconds":"soon""#).passcode == Passcode(open: true, digits: "4821"))
        #expect(reply(#""open":true,"added":false"#).passcode == nil)
        #expect(reply(#""open":true,"passcode":4821"#).passcode == nil, "Digits are text, since the first may be a zero.")
        #expect(reply(#""added":true"#).passcode == nil)
        #expect(Reply(id: 47).passcode == nil)
    }

    // MARK: The digits on the screen

    @Test func theDigitsAreShownAndTheHelperIsAskedUntilMusicHasTakenIt() {
        watch.seen(by: screen)
        watch.connected()
        #expect(watch.shown == .nothing)
        clock.pass(60_000)
        #expect(sent.count == 0)

        watch.begin()
        #expect(watch.shown == .asked)
        // A second tap asks for nothing more.
        watch.begin()
        #expect(asked == [true])
        answer(0, waits())
        #expect(watch.shown == digits("4821"))
        #expect(watch.underWay)
        clock.pass(PasscodeWatch.asksAgain - 1)
        #expect(sent.count == 1)
        clock.pass(1)
        #expect(asked == [true, nil])

        // The minutes are rounded up, and the screen is told when they change and not at each answer.
        let before = told.changes
        answer(1, waits(seconds: 298))
        #expect(told.changes == before)
        clock.pass(PasscodeWatch.asksAgain)
        answer(2, waits(seconds: 240))
        #expect(watch.shown == digits("4821", minutes: 4))
        #expect(told.changes == before + 1)
        clock.pass(PasscodeWatch.asksAgain)
        answer(3, waits(seconds: 0))
        #expect(watch.shown == digits("4821", minutes: 1))

        clock.pass(PasscodeWatch.asksAgain)
        #expect(told.taken == 0)
        answer(4, added)
        #expect(told.taken == 1)
        #expect(watch.shown == .nothing)
        #expect(!watch.underWay)
        clock.pass(60_000)
        #expect(sent.count == 5)
    }

    @Test func whileTheScreenIsDarkNothingIsAskedAndTheDigitsAreThereWhenItIsTakenUpAgain() {
        begun()
        watch.unseen(by: screen)
        clock.pass(90_000)
        #expect(sent.count == 1)
        #expect(watch.shown == digits("4821"))
        // They were typed meanwhile, and that is known at once.
        watch.seen(by: screen)
        #expect(asked == [true, nil])
        answer(1, added)
        #expect(told.taken == 1)

        // An answer that comes while it is dark is taken too, and begins no asking.
        watch.begin()
        watch.unseen(by: screen)
        answer(2, waits("0007"))
        clock.pass(60_000)
        #expect(sent.count == 3)
        #expect(watch.shown == digits("0007"))
    }

    @Test func toPutTheListAwayEndsNothingAndTheDigitsAreThereWhenItIsOpenedAgain() {
        begun()
        watch.putAway()
        #expect(watch.shown == digits("4821"))
        // The helper is asked on, so that it is known when they were typed.
        clock.pass(PasscodeWatch.asksAgain)
        #expect(asked == [true, nil])
        answer(1, added)
        #expect(told.taken == 1)
        #expect(watch.shown == .nothing)

        // The same while they are still to come.
        watch.begin()
        watch.putAway()
        #expect(watch.shown == .asked)
        answer(2, waits("0007"))
        #expect(watch.shown == digits("0007"))

        // Why there are none has been read by then, and the button is back.
        clock.pass(PasscodeWatch.asksAgain)
        answer(3, nothing)
        #expect(watch.shown == .ranOut)
        watch.putAway()
        #expect(watch.shown == .nothing)
        watch.begin()
        answer(4, .lost(connected: true))
        #expect(watch.shown == .failed("The helper did not answer."))
        watch.putAway()
        #expect(watch.shown == .nothing)

        // The helper was never told to wait no more.
        clock.pass(60_000)
        #expect(asked == [true, nil, true, nil, true])
    }

    @Test func anAnswerToAnOlderAskingIsDropped() {
        begun()
        clock.pass(PasscodeWatch.asksAgain)
        // Out of sight and back before the answer has come: the helper is asked anew.
        watch.unseen(by: screen)
        watch.seen(by: screen)
        #expect(asked == [true, nil, nil])
        answer(1, added)
        #expect(told.taken == 0)
        answer(2, added)
        #expect(told.taken == 1)
    }

    @Test func digitsThatNobodyTypedInTimeRunOutAndOthersCanBeAskedFor() {
        begun()
        clock.pass(PasscodeWatch.asksAgain)
        answer(1, nothing)
        #expect(watch.shown == .ranOut)
        clock.pass(60_000)
        #expect(sent.count == 2)
        watch.begin()
        answer(2, waits("1906"))
        #expect(watch.shown == digits("1906"))
        #expect(told.taken == 0)
    }

    @Test func aLostConnectionLeavesTheDigitsAndTheHelperIsAskedAfterTheNextHello() {
        begun()
        clock.pass(PasscodeWatch.asksAgain)
        watch.lost()
        answer(1, .lost(connected: false))
        #expect(watch.shown == digits("4821"))
        clock.pass(60_000)
        #expect(sent.count == 2)
        watch.connected()
        #expect(sent.count == 3)
        // One answer that does not come changes nothing either.
        answer(2, .lost(connected: true))
        clock.pass(PasscodeWatch.asksAgain)
        #expect(asked == [true, nil, nil, nil])

        // Another helper knows nothing of them.
        watch.forget()
        #expect(watch.shown == .nothing)
        watch.connected()
        clock.pass(60_000)
        #expect(sent.count == 4)
    }

    @Test func whereThereAreNoDigitsItIsSaidWhy() {
        watch.seen(by: screen)
        watch.connected()
        func ended(_ outcome: Outcome) -> PasscodeWatch.Shown {
            watch.begin()
            answer(sent.count - 1, outcome)
            return watch.shown
        }
        func refused(_ code: String, _ message: String) -> Outcome { .refused(RemoteError(code: code, message: message)) }
        #expect(
            ended(refused(Errors.upNextUnavailable, "The helper could not make itself known to Music. "))
                == .failed("The helper could not make itself known to Music.")
        )
        #expect(ended(.lost(connected: true)) == .failed("The helper did not answer."))
        #expect(ended(.done(reply(#""open":true"#))) == .failed(Says.noPasscode))
        #expect(ended(refused(Errors.badRequest, " ")) == .failed(Says.noPasscode))
        // With no connection the line at the top of the screen says so.
        #expect(ended(.lost(connected: false)) == .nothing)
        watch.begin()
        watch.lost()
        #expect(watch.shown == .nothing)
        clock.pass(60_000)
        #expect(asked.allSatisfy { $0 == true })
    }

    // MARK: What stands in the list's place

    @Test func theOpenedListHasTheDigitsAndWhereTheyAreTyped() {
        let refused = "Music at the Mac does not know the helper as a remote yet."
        func instead(_ passcode: PasscodeWatch.Shown?) -> UpNextInstead? { UpNextPage.instead(nil, said: refused, passcode: passcode) }
        #expect(instead(nil) == UpNextInstead(refused))
        #expect(instead(.nothing) == UpNextInstead(Says.musicDoesNotKnow, offer: "Show the passcode"))
        #expect(instead(.asked) == UpNextInstead("Asking the helper…"))
        #expect(instead(digits("4821")) == UpNextInstead(
            "In Music on the Mac, select RateCue Remote below Devices in the sidebar, and type this passcode:",
            digits: "4821",
            after: "Do not press Return or Enter, which can make Music quit. Click OK there instead. The passcode counts for 5 minutes more."
        ))
        #expect(instead(.ranOut) == UpNextInstead(Says.passcodeRanOut, offer: "Show another passcode"))
        #expect(instead(.failed("It would not.")) == UpNextInstead("It would not.", offer: "Show the passcode"))
        // A list that is there is shown, whatever else goes on.
        let two = UpNextListing(lines: [UpNextLine(title: "Two")])
        #expect(UpNextPage.instead(two, said: nil, passcode: .asked) == nil)

        #expect(Says.onceTyped(1).hasSuffix("The passcode counts for a minute more."))
        // Return is spoken of whether the helper says how long they count or not, and first.
        #expect(Says.onceTyped(nil) == "Do not press Return or Enter, which can make Music quit. Click OK there instead.")
        for minutes in [nil, 1, 2, 5] { #expect(Says.onceTyped(minutes).hasPrefix("Do not press Return or Enter")) }
        #expect(Says.typeIt(nil).hasPrefix("In Music on the Mac, select the remote below Devices"))
        #expect(Says.comes(nil, said: refused, notPaired: true) == "not set up yet")
        #expect(Says.comes(nil, said: refused, repeats: .one, notPaired: true) == "this track again")
        #expect(Says.comes(two, said: nil, notPaired: true) == "Two")
    }
}
