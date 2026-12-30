// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// Pairing as the person at the remote goes through it. The helper's part is played over the connection made for it.
@MainActor @Suite struct PairingFlowTests {
    private let remote: HandRemote
    private let flow: PairingFlow
    private var controller: Controller { remote.controller }
    private var device: HandDevice { remote.device }

    private let found = Sighting(name: "A Mac", host: "192.168.1.20", port: 47_826, id: HandDevice.certificate.id)
    private let secret = "0123456789abcdef0123456789abcdef"

    init() {
        remote = HandRemote(HandDevice(paired: false))
        flow = PairingFlow(remote.controller, name: "A Device", scans: true)
    }

    private func link(_ host: String = "192.168.1.20") -> String {
        "ratecue-remote://pair?host=\(host)&port=47826&cert=\(HandDevice.certificate.hex)&secret=\(secret)"
    }

    /// The connections made for pairing. The session's own is the first of all, and is not among them.
    private var lines: [HandLine] { Array(device.lines.dropFirst()) }
    private var line: HandLine { lines[lines.count - 1] }
    /// Where the last of them goes.
    private var goes: Endpoint? { device.endpoints[device.endpoints.count - 1]() }

    /// The helper takes the remote, over the last of the connections.
    private func accept(_ line: HandLine? = nil) {
        let line = line ?? self.line
        line.hear(.opened)
        line.hear(["id": 1, "ok": true, "token": "a new token", "helper": "A Mac", "handset": "5a1b2c3d"])
    }

    /// The person taps this helper, the only one on show, and types the code. With none there is nothing to tap.
    private func type(_ code: String, to helper: Sighting?) {
        if let helper { device.finding.show(helper) } else { device.finding.show() }
        flow.chosen = helper?.name
        flow.pair(code: code)
    }

    private func refuse(_ code: String, _ message: String) {
        line.hear(.opened)
        line.hear(["id": 1, "ok": false, "error": .text(code), "message": .text(message)])
    }

    private func pairing(_ name: String = "A Device") -> Pairing {
        Pairing(
            helper: "A Mac", certificate: HandDevice.certificate, host: "192.168.1.20", port: 47_826, token: "a new token", handsetName: name,
            handsetID: "5a1b2c3d"
        )
    }

    // MARK: The QR code

    @Test func aScannedCodePairsAndTheAppConnects() {
        controller.shown()
        #expect(flow.stage == .choosing)
        flow.scan()
        #expect(flow.stage == .scanning)
        #expect(flow.scanned(link()))
        #expect(flow.stage == .working)
        #expect(goes == Endpoint(host: "192.168.1.20", port: 47_826, certificate: .only(HandDevice.certificate)), "No other certificate is taken.")
        line.hear(.opened)
        #expect(line.last["type"] == "pair")
        #expect(line.last["secret"] == .text(secret))
        #expect(line.last["name"] == "A Device")
        #expect(controller.pairing == nil)
        accept()
        #expect(flow.stage == .done)
        #expect(flow.said == nil)
        #expect(controller.pairing == pairing())
        #expect(device.store.pairing == pairing())
        #expect(line.closed > 0)
        remote.line.hear(.opened)
        #expect(remote.line.last["token"] == "a new token", "The session says hello on a connection of its own.")
    }

    @Test func aCodeThatIsNoPairingIsSaidToBeNoneAndTheCameraLooksOn() {
        flow.scan()
        #expect(!flow.scanned("https://example.com/pair"))
        #expect(flow.said == "That QR code is not a RateCue Remote pairing.")
        #expect(flow.stage == .scanning)
        #expect(lines.isEmpty)
        #expect(flow.scanned(link()))
        #expect(flow.said == nil)
        #expect(!flow.scanned(link()), "One code is enough.")
        #expect(lines.count == 1)
    }

    @Test func anAddressOutsideTheHomeNetworkIsNotUsed() {
        flow.scan()
        #expect(!flow.scanned(link("203.0.113.9")))
        #expect(flow.said == "That pairing names an address that is not on the home network, so it is not used.")
        flow.opened(link("203.0.113.9"))
        flow.pairWithLink()
        #expect(lines.isEmpty)
    }

    @Test func whatTheCameraReadsOnceItIsPutAwayIsNotUsed() {
        flow.scan()
        flow.stopScanning()
        #expect(flow.stage == .choosing)
        #expect(!flow.scanned(link()))
        #expect(lines.isEmpty)
        flow.scan()
        flow.cannotScan()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The camera cannot be used. Type the digits instead.")
        flow.scan()
        #expect(flow.said == nil)
    }

    // MARK: A link from outside the app

    @Test func aLinkThatAnotherAppOpenedAsksFirst() throws {
        flow.opened(link())
        #expect(flow.stage == .asking(try #require(PairingLink(parsing: link()))))
        #expect(lines.isEmpty, "Nothing is sent until the person has said so.")
        flow.pairWithLink()
        #expect(flow.stage == .working)
        accept()
        #expect(flow.stage == .done)
        #expect(controller.pairing == pairing())
    }

    @Test func aLinkThePersonDoesNotWantIsDropped() {
        flow.opened(link())
        flow.cancel()
        #expect(flow.stage == .choosing)
        flow.pairWithLink()
        #expect(lines.isEmpty)
    }

    /// Only one helper is kept. Whoever has a pairing that works is told that the link's helper takes its place.
    @Test func aLinkOfAnotherHelperSaysWhatItTakesThePlaceOf() throws {
        let link = try #require(PairingLink(parsing: link()))
        func asked(_ pairing: Pairing?) -> String? {
            let device = HandDevice(paired: false)
            device.store.pairing = pairing
            return PairingFlow(HandRemote(device).controller, name: "A Device", scans: true).replaced(by: link)
        }
        var other = HandDevice.pairing
        other.certificate = try #require(Fingerprint(parsing: String(repeating: "0", count: 64)))
        other.helper = "Another Mac"
        #expect(asked(other) == "This remote is paired with Another Mac now. This helper would take its place.")
        other.helper = " "
        #expect(asked(other) == "This remote is paired with another helper now. This helper would take its place.")
        #expect(asked(HandDevice.pairing) == nil, "The same helper, paired anew.")
        #expect(asked(nil) == nil, "Nothing is paired.")
    }

    @Test func aLinkThatIsNoPairingSaysSoAndLeavesTheRestAsItIs() {
        flow.opened("ratecue-remote://pair?host=192.168.1.20")
        #expect(flow.said == "That QR code is not a RateCue Remote pairing.")
        #expect(flow.stage == .choosing)
        type("123456", to: found)
        accept()
        flow.opened("ratecue-remote://pair?host=192.168.1.20")
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber), "The number is still to be compared.")
        flow.compared(same: true)
        #expect(controller.pairing == pairing())
    }

    // MARK: The typed digits

    /// What the helper of these tests shows for a pairing with the code 123456.
    private let shown = TypedCode(code: "123456", certificate: HandDevice.certificate)

    @Test func twelveDigitsPairWithNothingToCompare() {
        type(TypedCode.spaced(shown.digits), to: found)
        #expect(flow.stage == .working)
        #expect(goes == Endpoint(host: "192.168.1.20", port: 47_826, certificate: .named(shown)), "No other certificate is taken.")
        accept()
        #expect(line.last["code"] == "123456", "The helper is sent the first six.")
        #expect(flow.stage == .done)
        #expect(controller.pairing == pairing())
    }

    @Test func whatTheTwelveDigitsDoNotNameIsSaidToBeAnother() {
        type(shown.digits, to: found)
        line.hear(.closed(HelperLine.notThePairedHelper))
        #expect(flow.stage == .choosing)
        #expect(flow.said == PairingFlow.notTheOneOfTheDigits)
        // The same with a QR code, where nothing can be mistyped.
        flow.scan()
        flow.scanned(link())
        line.hear(.closed(HelperLine.notThePairedHelper))
        #expect(flow.said == "What answered is not the Mac that shows this QR code. Nothing was sent to it.")
        #expect(controller.pairing == nil)
    }

    /// Bonjour says who a helper is as well, and anybody can say so. The digits settle it.
    @Test func twelveDigitsNeedNoWordOfBonjours() {
        var other = found
        other.id = "0123456789abcdef"
        type(shown.digits, to: other)
        accept()
        #expect(flow.stage == .done)
        flow.pair(code: shown.digits, host: "192.168.1.30", port: "47900")
        #expect(goes == Endpoint(host: "192.168.1.30", port: 47_900, certificate: .named(shown)))
        flow.cancel()
    }

    @Test func twelveDigitsThatAreUsedUpAreNotCalledMistyped() {
        type(shown.digits, to: found)
        refuse(Errors.unauthorized, "No pairing is open for this.")
        #expect(flow.said == """
            No pairing is open for this. These digits were used already, or are more than two minutes old. \
            Start a new pairing at the Mac.
            """)
    }

    /// The other Macs of the tests.
    private func others(_ count: Int) -> [Sighting] { (0..<count).map { Sighting(name: "Mac \($0)", host: "192.168.1.\(100 + $0)", port: 47_826, id: nil) } }

    /// Shows these helpers, taps none, and types the twelve digits. The connections that are made for it, in the helpers' order.
    private func lines(to helpers: [Sighting]) -> [HandLine] {
        let before = lines.count
        device.finding.show(helpers)
        flow.pair(code: shown.digits)
        return Array(lines.dropFirst(before))
    }

    @Test func ofSeveralHelpersTheTwelveDigitsFindTheirOwn() {
        let made = lines(to: others(3) + [found])
        #expect(flow.said == nil, "Nobody has to choose one.")
        #expect(device.endpoints.suffix(4).map { $0()?.host } == ["192.168.1.100", "192.168.1.101", "192.168.1.102", "192.168.1.20"])
        #expect(device.endpoints.suffix(4).allSatisfy { $0()?.certificate == .named(shown) })
        made[0].hear(.closed(HelperLine.notThePairedHelper))
        made[1].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.stage == .working)
        #expect(flow.said == nil)
        accept(made[3])
        #expect(flow.stage == .done, "One that sleeps is not waited for.")
        #expect(controller.pairing == pairing(), "It is kept where it was found.")
        #expect(made[2].closed > 0)
        #expect(made.map(\.sent.count) == [0, 0, 0, 1], "The code goes to nobody else.")
        made[2].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.stage == .done)
        #expect(flow.said == nil)
    }

    @Test func whereNoneOfThemIsMeantThatIsSaid() {
        let mistyped = "A digit is mistyped, or what answered is not the Mac that shows these digits. Nothing was sent to it."
        for line in lines(to: others(2)) { line.hear(.closed(HelperLine.notThePairedHelper)) }
        #expect(flow.stage == .choosing)
        #expect(flow.said == mistyped)
        // The one that is meant may be one that did not answer, so that is said as well.
        var made = lines(to: others(2))
        made[1].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.stage == .working)
        made[0].hear(.closed(HelperLine.notThePairedHelper))
        #expect(flow.said == "\(mistyped) Mac 1 cannot be reached.")
        made = lines(to: others(3))
        made[2].hear(.closed(HelperLine.refusedTheConnection))
        made[1].hear(.closed(HelperLine.notThePairedHelper))
        made[0].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.said == "\(mistyped) Mac 0 and Mac 2 cannot be reached.")
        made = lines(to: others(4))
        for line in made.dropLast() { line.hear(.closed(HelperLine.cannotBeReached)) }
        made[3].hear(.closed(HelperLine.notThePairedHelper))
        #expect(flow.said == "\(mistyped) Mac 0, Mac 1 and Mac 2 cannot be reached.")
        for line in lines(to: others(2)) { line.hear(.closed(HelperLine.cannotBeReached)) }
        #expect(flow.said == "The helper cannot be reached. This device has to be on the same network as the Mac, and not on a guest network.")
    }

    @Test func eightAreLookedAtAndTheOneThatWasTappedIsAmongThem() {
        #expect(lines(to: others(20)).count == 8)
        flow.cancel()
        flow.chosen = "Mac 19"
        #expect(lines(to: others(20)).count == 8)
        #expect(device.endpoints.suffix(8).contains { $0()?.host == "192.168.1.119" })
        flow.cancel()
    }

    /// Bonjour shows a helper under its old name and its new one for a while, once its Mac was given another. Both connections have the
    /// certificate that the digits name, and the helper takes the code once.
    @Test func aHelperThatIsOnTheListTwiceIsSentTheCodeOnce() {
        var renamed = found
        renamed.name = "A Mac (2)"
        let made = lines(to: [found, renamed])
        made[1].hear(.opened)
        #expect(made[0].closed > 0)
        made[0].hear(.opened)
        #expect(made.map(\.sent.count) == [0, 1])
        made[0].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.stage == .working)
        #expect(flow.said == nil)
        accept(made[1])
        #expect(flow.stage == .done)
        #expect(controller.pairing == pairing())
    }

    @Test func goingBackEndsAllOfThem() {
        let made = lines(to: [found] + others(1))
        flow.cancel()
        #expect(flow.stage == .choosing)
        #expect(made.allSatisfy { $0.closed > 0 })
        accept(made[0])
        #expect(flow.stage == .choosing)
        #expect(controller.pairing == nil)
    }

    /// The one that fits was sent the code, so no other can be meant.
    @Test func whatGoesWrongWithTheirOwnIsSaidAtOnce() {
        var made = lines(to: [found] + others(1))
        made[0].hear(.opened)
        made[0].hear(["id": 1, "ok": false, "error": .text(Errors.tooManyHandsets), "message": "The Mac has as many remotes as it takes."])
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The Mac has as many remotes as it takes.")
        #expect(made[1].closed > 0)
        made = lines(to: [found] + others(1))
        made[0].hear(.opened)
        made[0].hear(.closed(HelperLine.cannotBeReached))
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The helper cannot be reached.", "It was, so this device is on its network.")
    }

    /// The one that is meant has shown its certificate by then, so nothing is said of a mistyped digit or of the others.
    @Test func theNamedHelperThatRefusesTheConnectionIsNoMistypedDigit() {
        let made = lines(to: others(1) + [found] + others(1))
        made[0].hear(.closed(HelperLine.notThePairedHelper))
        made[1].hasSeenTheHelper = true
        made[1].hear(.closed(HelperLine.refusedTheConnection))
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The helper refused the connection.")
        #expect(made[2].closed > 0)
        #expect(made.allSatisfy { $0.sent.isEmpty })
    }

    /// The others are let go of as it is made, and tell nothing any more.
    @Test func aConnectionThatBreaksAsItIsMadeIsTheEnd() {
        let made = lines(to: [found] + others(2))
        made[0].takes = false
        made[0].hear(.opened)
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The helper cannot be reached.")
        #expect(made.allSatisfy { $0.closed > 0 })
        #expect(controller.pairing == nil)
    }

    /// All that a helper up to 0.3.16 shows.
    @Test func sixDigitsPairOnceTheTwoNumbersAreTheSame() {
        type(" 123 456 ", to: found)
        #expect(flow.stage == .working)
        #expect(goes == Endpoint(host: "192.168.1.20", port: 47_826, certificate: .any))
        accept()
        #expect(line.last["code"] == "123456")
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        #expect(HandDevice.certificate.checkNumber.count == 6)
        #expect(controller.pairing == nil, "Nothing is kept before the numbers were compared.")
        flow.compared(same: true)
        #expect(flow.stage == .done)
        #expect(controller.pairing == pairing())
    }

    /// The answers are under the button that asked for the pairing, and nobody has read the two numbers yet.
    @Test func aSecondTapDoesNotSayThatTheTwoNumbersAreTheSame() {
        let clock = device.clock, taps = controller.secondTap
        taps.tapped(x: 100, y: 400, at: clock.tick())
        type("123456", to: found)
        taps.lifted(x: 100, y: 400, at: clock.tick())
        clock.pass(600)
        accept()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        clock.pass(499)
        #expect(taps.isSecond(x: 100, y: 400, at: clock.tick()))
        clock.pass(1)
        #expect(!taps.isSecond(x: 100, y: 400, at: clock.tick()))
    }

    @Test func numbersThatDifferKeepNothing() {
        type("123456", to: found)
        accept()
        flow.compared(same: false)
        #expect(flow.stage == .choosing)
        #expect(flow.said == PairingFlow.numbersDiffer)
        flow.compared(same: true)
        #expect(controller.pairing == nil)
        #expect(device.store.pairing == nil)
    }

    @Test func whatAnsweredHasToBeTheHelperThatWasFound() {
        var other = found
        other.id = "0123456789abcdef"
        type("123456", to: other)
        accept()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "What answered is not the helper that was found on the network. Nothing was kept.")
        flow.compared(same: true)
        #expect(controller.pairing == nil)
        // The helper writes its name for itself in small letters. Capital ones are the same number.
        other.id = HandDevice.certificate.id.uppercased()
        type("123456", to: other)
        accept()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        // One whose name for itself could not be read is known by the numbers alone.
        other.id = nil
        type("123456", to: other)
        accept()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
    }

    @Test func withNoCertificateThereIsNothingToCompare() {
        device.shows = nil
        type("123456", to: found)
        accept()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The helper showed no certificate, so there is nothing to compare. Nothing was kept.")
        #expect(controller.pairing == nil)
    }

    @Test func anAddressGivenByHandIsUsedWhenItIsOneOfTheHomeNetwork() {
        flow.pair(code: "123456", host: " 192.168.1.30 ", port: " 47900 ")
        #expect(goes == Endpoint(host: "192.168.1.30", port: 47_900, certificate: .any))
        accept()
        flow.compared(same: true)
        #expect(controller.pairing?.host == "192.168.1.30")
        #expect(controller.pairing?.port == 47_900)
        flow.cancel()
        for (host, port) in [("203.0.113.9", "47826"), ("a-mac.local", "47826"), ("", "47826"), ("192.168.1.30", "0"), ("192.168.1.30", "none")] {
            flow.pair(code: "123456", host: host, port: port)
            #expect(flow.said == "Give an address on the home network, in numbers, and its port.")
        }
        #expect(lines.count == 1)
    }

    @Test func whatIsMissingIsSaidBeforeAnythingIsSent() {
        for code in ["", "12345", "1234567", "12345a", "12345678901"] {
            type(code, to: found)
            #expect(flow.said == "Type all twelve digits. A Mac with an older helper shows six.")
        }
        type("123456", to: nil)
        #expect(flow.said == "The app has not found a helper yet. This device has to be on the same network as the Mac, and not on a guest network. If it is, scan the QR code, which says where the helper is.")
        #expect(flow.stage == .choosing)
        #expect(lines.isEmpty)
        let television = PairingFlow(controller, name: "A Device", scans: false)
        television.pair(code: "123456")
        #expect(television.said == "The app has not found a helper yet. This device has to be on the same network as the Mac, and not on a guest network. If it is, give the helper's address by hand.")
        #expect(lines.isEmpty)
    }

    @Test func theHelpersOfferedAreThoseOfTheHomeNetwork() {
        device.finding.show(found, Sighting(name: "Far Away", host: "203.0.113.9", port: 47_826, id: nil))
        #expect(flow.helpers == [found])
        #expect(flow.picked == found, "The only one there is needs no tap.")
    }

    @Test func whyThereAreNoHelpersIsSaidInTheirPlace() {
        #expect(flow.noHelpers == "Looking for helpers on this network\u{2026}")
        device.finding.late = true
        #expect(flow.noHelpers == "Still looking for helpers. The Mac has to have the RateCue Remote helper. This device has to be on the same network as the Mac, and not on a guest network.")
        device.finding.refused = true
        #expect(flow.noHelpers.hasPrefix("This device does not let the app use the local network."))
    }

    @Test func ofSeveralHelpersSixDigitsGoToTheOneThatWasTapped() {
        let another = Sighting(name: "Another Mac", host: "192.168.1.30", port: 47_826, id: nil)
        device.finding.show(found)
        #expect(flow.picked == found)
        // Another comes while the person walks to the Mac, and the code on show may be that one's.
        device.finding.show(found, another)
        flow.pair(code: "123456")
        #expect(flow.said == "Choose a helper, or give its address.")
        #expect(lines.isEmpty)
        flow.chosen = another.name
        flow.pair(code: "123456")
        #expect(goes == Endpoint(host: "192.168.1.30", port: 47_826, certificate: .any))
        flow.cancel()
        // It goes from the network, and the code is not that of the one that is left.
        device.finding.show(found)
        #expect(flow.picked == nil)
    }

    // MARK: What goes wrong

    @Test func aRefusedPairingSaysWhy() {
        type("123456", to: found)
        refuse(Errors.unauthorized, "No pairing is open for this.")
        #expect(flow.stage == .choosing)
        #expect(flow.said == """
            No pairing is open for this. The code may be mistyped, used already, or more than two minutes old. \
            Start a new pairing at the Mac.
            """)
        type("123456", to: found)
        #expect(flow.said == nil)
        refuse(Errors.tooManyHandsets, "The Mac has as many remotes as it takes.")
        #expect(flow.said == "The Mac has as many remotes as it takes.")
        #expect(controller.pairing == nil)
    }

    @Test func aHelperThatCannotBeReachedIsSaidToBe() {
        type("123456", to: found)
        line.hear(.closed(nil))
        #expect(flow.said == "The helper cannot be reached. This device has to be on the same network as the Mac, and not on a guest network.")
        type("123456", to: found)
        line.hear(.closed("What answered does not speak this app's protocol."))
        #expect(flow.said == "What answered does not speak this app's protocol.")
        type("123456", to: found)
        line.hear(.opened)
        remote.pass(13_000)
        #expect(flow.said == "The helper did not answer.")
        #expect(flow.stage == .choosing)
    }

    @Test func aDeviceThatDoesNotKeepThePairingSaysWhatToDo() {
        device.store.takes = false
        flow.scan()
        flow.scanned(link())
        accept()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The pairing was made, but this device could not keep it. Remove this remote at the Mac and pair again.")
        #expect(controller.pairing == nil)
    }

    @Test func goingBackLeavesThePairingUnfinished() {
        type("123456", to: found)
        let left = line
        flow.cancel()
        #expect(flow.stage == .choosing)
        #expect(left.closed > 0)
        accept(left)
        #expect(flow.stage == .choosing)
        type("123456", to: found)
        accept()
        flow.cancel()
        flow.compared(same: true)
        #expect(controller.pairing == nil)
    }

    @Test func aPairingOnItsWayIsNotFinishedWhileTheAppIsOutOfSight() {
        type("123456", to: found)
        let left = line
        flow.hidden()
        #expect(flow.stage == .choosing)
        #expect(left.closed > 0)
        accept(left)
        #expect(flow.stage == .choosing)
    }

    /// The Mac may be a walk away, and the device is dark on the way there.
    @Test func theNumberToCompareIsStillThereWhenTheAppIsBackInSight() {
        type("123456", to: found)
        accept()
        flow.hidden()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        flow.compared(same: true)
        #expect(controller.pairing == pairing())
    }

    @Test func theCameraAndALinkStillToBeAskedAboutStayWhileTheAppIsOutOfSight() throws {
        flow.scan()
        flow.hidden()
        #expect(flow.stage == .scanning)
        flow.opened(link())
        flow.hidden()
        #expect(flow.stage == .asking(try #require(PairingLink(parsing: link()))))
    }

    @Test func aSecondTryTakesThePlaceOfTheFirst() {
        type("123456", to: found)
        let first = line
        type("654321", to: found)
        #expect(first.closed > 0)
        accept(first)
        #expect(flow.stage == .working)
        accept()
        #expect(line.last["code"] == "654321")
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
    }

    // MARK: The name

    @Test func theMacsListHasTheNameThePersonGave() {
        flow.name = "  The Kitchen  "
        flow.scan()
        flow.scanned(link())
        accept()
        #expect(line.last["name"] == "The Kitchen")
        #expect(controller.pairing?.handsetName == "The Kitchen")
        #expect(PairingFlow(controller, name: "A Device", scans: true).name == "The Kitchen", "Pairing again begins with the name it had.")
    }

    @Test func withNoNameGivenTheMacsListHasTheDevicesOwn() {
        flow.name = "  "
        flow.scan()
        flow.scanned(link())
        accept()
        #expect(line.last["name"] == "A Device")
        #expect(controller.pairing?.handsetName == "A Device")
    }

    @Test func aDeviceWithALongNameBeginsWithAsMuchOfItAsTheMacKeeps() {
        #expect(PairingFlow(controller, name: String(repeating: "long ", count: 40), scans: true).name.count == 60)
    }
}
