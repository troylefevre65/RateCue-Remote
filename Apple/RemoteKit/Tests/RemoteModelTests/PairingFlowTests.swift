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
        flow = PairingFlow(remote.controller, name: "A Device")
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
        #expect(goes == Endpoint(host: "192.168.1.20", port: 47_826, certificate: HandDevice.certificate), "No other certificate is taken.")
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
        #expect(flow.said == "The camera cannot be used. Type the code instead.")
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

    @Test func aLinkThatIsNoPairingSaysSoAndLeavesTheRestAsItIs() {
        flow.opened("ratecue-remote://pair?host=192.168.1.20")
        #expect(flow.said == "That QR code is not a RateCue Remote pairing.")
        #expect(flow.stage == .choosing)
        flow.pair(code: "123456", with: found)
        accept()
        flow.opened("ratecue-remote://pair?host=192.168.1.20")
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber), "The number is still to be compared.")
        flow.compared(same: true)
        #expect(controller.pairing == pairing())
    }

    // MARK: The typed code

    @Test func aTypedCodePairsOnceTheTwoNumbersAreTheSame() {
        flow.pair(code: " 123 456 ", with: found)
        #expect(flow.stage == .working)
        #expect(goes == Endpoint(host: "192.168.1.20", port: 47_826, certificate: nil))
        accept()
        #expect(line.last["code"] == "123456")
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        #expect(HandDevice.certificate.checkNumber.count == 6)
        #expect(controller.pairing == nil, "Nothing is kept before the numbers were compared.")
        flow.compared(same: true)
        #expect(flow.stage == .done)
        #expect(controller.pairing == pairing())
    }

    @Test func numbersThatDifferKeepNothing() {
        flow.pair(code: "123456", with: found)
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
        flow.pair(code: "123456", with: other)
        accept()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "What answered is not the helper that was found on the network. Nothing was kept.")
        flow.compared(same: true)
        #expect(controller.pairing == nil)
        // The helper writes its name for itself in small letters. Capital ones are the same number.
        other.id = HandDevice.certificate.id.uppercased()
        flow.pair(code: "123456", with: other)
        accept()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
        // One whose name for itself could not be read is known by the numbers alone.
        other.id = nil
        flow.pair(code: "123456", with: other)
        accept()
        #expect(flow.stage == .comparing(HandDevice.certificate.checkNumber))
    }

    @Test func withNoCertificateThereIsNothingToCompare() {
        device.shows = nil
        flow.pair(code: "123456", with: found)
        accept()
        #expect(flow.stage == .choosing)
        #expect(flow.said == "The helper showed no certificate, so there is nothing to compare. Nothing was kept.")
        #expect(controller.pairing == nil)
    }

    @Test func anAddressGivenByHandIsUsedWhenItIsOneOfTheHomeNetwork() {
        flow.pair(code: "123456", host: " 192.168.1.30 ", port: " 47900 ")
        #expect(goes == Endpoint(host: "192.168.1.30", port: 47_900, certificate: nil))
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
        for code in ["", "12345", "1234567", "12345a"] {
            flow.pair(code: code, with: found)
            #expect(flow.said == "The code has six digits.")
        }
        flow.pair(code: "123456", with: nil)
        #expect(flow.said == "Choose a helper, or give its address.")
        #expect(flow.stage == .choosing)
        #expect(lines.isEmpty)
    }

    @Test func theHelpersOfferedAreThoseOfTheHomeNetwork() {
        device.finding.show(found, Sighting(name: "Far Away", host: "203.0.113.9", port: 47_826, id: nil))
        #expect(flow.helpers == [found])
    }

    // MARK: What goes wrong

    @Test func aRefusedPairingSaysWhy() {
        flow.pair(code: "123456", with: found)
        refuse(Errors.unauthorized, "No pairing is open for this.")
        #expect(flow.stage == .choosing)
        #expect(flow.said == """
            No pairing is open for this. The code may be mistyped, used already, or more than two minutes old. \
            Start a new pairing at the Mac.
            """)
        flow.pair(code: "123456", with: found)
        #expect(flow.said == nil)
        refuse(Errors.tooManyHandsets, "The Mac has as many remotes as it takes.")
        #expect(flow.said == "The Mac has as many remotes as it takes.")
        #expect(controller.pairing == nil)
    }

    @Test func aHelperThatCannotBeReachedIsSaidToBe() {
        flow.pair(code: "123456", with: found)
        line.hear(.closed(nil))
        #expect(flow.said == "The helper cannot be reached.")
        flow.pair(code: "123456", with: found)
        line.hear(.closed("What answered does not speak this app's protocol."))
        #expect(flow.said == "What answered does not speak this app's protocol.")
        flow.pair(code: "123456", with: found)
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
        flow.pair(code: "123456", with: found)
        let left = line
        flow.cancel()
        #expect(flow.stage == .choosing)
        #expect(left.closed > 0)
        accept(left)
        #expect(flow.stage == .choosing)
        flow.pair(code: "123456", with: found)
        accept()
        flow.cancel()
        flow.compared(same: true)
        #expect(controller.pairing == nil)
    }

    @Test func aPairingOnItsWayIsNotFinishedWhileTheAppIsOutOfSight() {
        flow.pair(code: "123456", with: found)
        let left = line
        flow.hidden()
        #expect(flow.stage == .choosing)
        #expect(left.closed > 0)
        accept(left)
        #expect(flow.stage == .choosing)
    }

    /// The Mac may be a walk away, and the device is dark on the way there.
    @Test func theNumberToCompareIsStillThereWhenTheAppIsBackInSight() {
        flow.pair(code: "123456", with: found)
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
        flow.pair(code: "123456", with: found)
        let first = line
        flow.pair(code: "654321", with: found)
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
        #expect(PairingFlow(controller, name: "A Device").name == "The Kitchen", "Pairing again begins with the name it had.")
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
        #expect(PairingFlow(controller, name: String(repeating: "long ", count: 40)).name.count == 60)
    }
}
