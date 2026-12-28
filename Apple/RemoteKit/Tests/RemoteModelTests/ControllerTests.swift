// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import Testing
@testable import RemoteModel
@testable import RemoteRules

/// A device a test has in its hands: a clock and a connection it moves, helpers it shows, and a place where the pairing is kept.
final class HandDevice {
    final class Finding: HelperFinding {
        var seen: [Sighting] = []
        var refused = false
        var late = false
        var changed: (() -> Void)?
        private(set) var looking = false
        private(set) var looksAnew = 0
        func start() { looking = true }
        func again() { looksAnew += 1 }
        func stop() { looking = false }
        func show(_ helpers: Sighting...) { show(helpers) }
        func show(_ helpers: [Sighting]) {
            seen = helpers
            changed?()
        }
    }

    final class Store: PairingStore {
        var pairing: Pairing?
        var takes = true
        func read() -> Pairing? { pairing }
        func keep(_ pairing: Pairing) -> Bool {
            if takes { self.pairing = pairing }
            return takes
        }
        func forget() { pairing = nil }
    }

    /// A connection that a test speaks for, and that says which certificate it was shown, as the device's own does.
    private final class Showing: Line, CertificateShowing {
        let line = HandLine()
        private let shows: () -> Fingerprint?
        var shown: Fingerprint? { line.hasSeenTheHelper ? shows() : nil }

        init(_ shows: @escaping () -> Fingerprint?) { self.shows = shows }

        func open(_ heard: @escaping (LineEvent) -> Void) { line.open(heard) }
        func send(_ text: String) -> Bool { line.send(text) }
        func close() { line.close() }
    }

    /// A memory for covers that lets go of them when a test says so, and at no other time. The system empties its own when it is
    /// busy with something else, and what a test sees would then hang on that.
    final class Memory: CoverMemory {
        private var held: [String: CGImage] = [:]

        func cover(_ key: String) -> CGImage? { held[key] }
        func hold(_ cover: CGImage, _ key: String) { held[key] = cover }
        func empty() { held = [:] }
    }

    let clock = HandClock()
    let finding = Finding()
    let store = Store()
    /// The connections that were made, in their order. The first is the session's.
    private(set) var lines: [HandLine] = []
    /// Where each asks to go.
    private(set) var endpoints: [() -> Endpoint?] = []
    /// The certificate that every connection is shown.
    var shows: Fingerprint? = HandDevice.certificate
    var today = 1_800_000_000_000
    /// The memory for covers since the app was last started.
    private(set) var memory = Memory()
    let caches = FileManager.default.temporaryDirectory.appendingPathComponent("remotekit-tests-\(UUID().uuidString)")

    static let certificate = Fingerprint(parsing: String(repeating: "ab", count: 32))!
    static let pairing = Pairing(
        helper: "A Mac", certificate: certificate, host: "192.168.1.20", port: 47_826, token: "the token", handsetName: "A remote", handsetID: "0a1b2c3d"
    )

    init(paired: Bool = true) { if paired { store.pairing = Self.pairing } }

    deinit { try? FileManager.default.removeItem(at: caches) }

    /// What the app is started with. A start finds the memory empty.
    var surroundings: Surroundings {
        memory = Memory()
        return Surroundings(
            clock: clock,
            line: { [unowned self] endpoint in
                let line = Showing { [unowned self] in shows }
                lines.append(line.line)
                endpoints.append(endpoint)
                return line
            },
            finder: finding, store: store, caches: caches, covers: memory, app: "0.1.0 (1)", screen: 600,
            today: { [unowned self] in today }
        )
    }
}

@MainActor @Suite struct ControllerTests {
    private let remote = HandRemote()
    private var controller: Controller { remote.controller }
    private var line: HandLine { remote.line }
    private var device: HandDevice { remote.device }

    /// Where the session goes when it next opens its connection.
    private func goes() -> Endpoint? { device.endpoints[0]() }

    @Test func itConnectsWhileItIsOnShowAndLetsGoWhenItIsNot() throws {
        #expect(controller.link == .idle)
        #expect(!device.finding.looking)
        remote.connect()
        #expect(controller.link.isConnected)
        #expect(device.finding.looking)
        #expect(controller.state?.track?.title == "First Song")
        controller.hidden()
        #expect(controller.link == .idle)
        #expect(controller.state == nil, "An old state is never shown as the present one.")
        #expect(!device.finding.looking)
        #expect(line.closed > 0)
        remote.pass(60_000)
        #expect(line.opened == 1, "Out of sight it does not look for the helper.")
        remote.connect()
        #expect(line.opened == 2)
        #expect(controller.state != nil)
    }

    @Test func itSaysHelloWithTheTokenAndTheAppsVersion() {
        controller.shown()
        #expect(controller.link == .looking(failures: 0, why: nil))
        line.hear(.opened)
        #expect(line.last["type"] == "hello")
        #expect(line.last["token"] == "the token")
        #expect(line.last["app"] == "0.1.0 (1)")
    }

    @Test func comingOnShowTwiceConnectsOnce() {
        remote.connect()
        controller.shown()
        #expect(line.opened == 1)
        #expect(controller.link.isConnected)
    }

    /// The person may have left it for a moment to put the device on the right network.
    @Test func aLookThatShowsNothingBeginsAnewWhenTheAppIsInHandAgain() {
        let remote = HandRemote(HandDevice(paired: false))
        remote.controller.shown()
        #expect(remote.device.finding.looksAnew == 0)
        remote.controller.shown()
        #expect(remote.device.finding.looksAnew == 1)
        remote.device.finding.show(Sighting(name: "A Mac", host: "192.168.1.20", port: 47_826, id: nil))
        remote.controller.shown()
        #expect(remote.device.finding.looksAnew == 1)
    }

    @Test func aLookThatTheSystemRefusedBeginsAnewWhenTheAppIsInHandAgain() {
        remote.connect()
        device.finding.show(Sighting(name: "A Mac", host: "192.168.1.20", port: 47_826, id: nil))
        controller.shown()
        #expect(device.finding.looksAnew == 0)
        // The system asks whether the app may use the home network, and refuses what is begun before the answer.
        device.finding.refused = true
        controller.shown()
        #expect(device.finding.looksAnew == 1)
        #expect(line.opened == 1)
        device.finding.refused = false
        controller.shown()
        #expect(device.finding.looksAnew == 1)
    }

    @Test func withNoPairingItShowsTheHelpersAndConnectsToNone() {
        let remote = HandRemote(HandDevice(paired: false))
        remote.controller.shown()
        #expect(remote.device.finding.looking)
        remote.device.finding.show(Sighting(name: "A Mac", host: "192.168.1.20", port: 47_826, id: nil))
        #expect(remote.told > 0)
        #expect(remote.controller.helpers.map(\.name) == ["A Mac"])
        #expect(remote.controller.link == .idle)
        #expect(remote.line.opened == 0)
    }

    /// The system may start the app before the device was first unlocked.
    @Test func aPairingThatCouldNotBeReadAtTheStartIsReadWhenTheAppComesOnShow() {
        let remote = HandRemote(HandDevice(paired: false))
        #expect(remote.controller.pairing == nil)
        remote.device.store.pairing = HandDevice.pairing
        remote.connect()
        #expect(remote.controller.pairing == HandDevice.pairing)
        #expect(remote.controller.link.isConnected)
    }

    @Test func aLostConnectionTakesTheStateOffTheScreenAndIsMadeAgain() {
        remote.connect()
        let before = remote.told
        line.hear(.closed("The helper cannot be reached."))
        #expect(remote.told > before)
        #expect(controller.link == .looking(failures: 1, why: "The helper cannot be reached."))
        #expect(controller.state == nil)
        #expect(controller.position == nil)
        remote.pass(499)
        #expect(line.opened == 1)
        remote.pass(1)
        #expect(line.opened == 2)
        remote.greet(.second)
        #expect(controller.link.isConnected)
        #expect(controller.state?.track?.title == "Second Song")
    }

    /// One look at Music that comes to nothing, and the next that has the track.
    @Test func aLookAtMusicThatFailedOnceIsNotShown() {
        remote.connect()
        remote.answer("artwork", Drawn.sent(0xCC2222))
        remote.tell(.unanswered)
        #expect(controller.state?.track?.title == "First Song")
        #expect(controller.canAct)
        remote.pass(StateWatch.waits - 1)
        remote.tell(Playing())
        remote.pass(60_000)
        #expect(controller.state?.track?.title == "First Song")
        #expect(controller.state?.notices == [])
        #expect(remote.asked("artwork").isEmpty, "The picture is the same track's.")
    }

    @Test func aMusicThatGoesOnNotAnsweringIsSaid() {
        remote.connect()
        remote.tell(.unanswered)
        remote.pass(StateWatch.waits)
        #expect(controller.state?.track == nil)
        #expect(controller.noTrack == "Music is not answering the helper.")
        remote.tell(.second)
        #expect(controller.state?.track?.title == "Second Song")
    }

    // MARK: A device that does not have the track's format

    private static let words = "Device is at 44.1 kHz / 16-bit; track is 96 kHz / 24-bit"
    private static let behind = Playing(device: ["rateHz": 44_100, "bitDepth": 16, "switching": true, "match": "differs", "matchText": .text(words)])

    @Test func aDeviceThatDoesNotHaveTheTracksFormatIsSaidAfterAWhile() {
        controller.showDevice(.init(differs: .stays))
        remote.connect(Self.behind)
        controller.nowPlaying(inSight: true, by: "Now Playing")
        remote.pass(DeviceWatch.waits - 1)
        #expect(controller.deviceShown == nil)
        let before = remote.told
        remote.pass(1)
        #expect(controller.deviceShown == .init(mark: .differs, notice: Self.words))
        #expect(remote.told == before + 1, "No state comes because the time is up, so the screens are told.")
        // Without a connection nothing is known of the device, and with the next one the time begins anew.
        remote.reconnect(Self.behind)
        #expect(controller.deviceShown == nil)
        remote.pass(DeviceWatch.waits - 1)
        #expect(controller.deviceShown == nil)
        remote.pass(1)
        #expect(controller.deviceShown?.notice == Self.words)
        // The device has followed.
        remote.tell(Playing(device: ["rateHz": 96_000, "bitDepth": 24, "switching": true, "match": "matches", "matchText": "Device matches the track format"]))
        #expect(controller.deviceShown == nil)
        #expect(controller.state?.device?.match == .matches)
    }

    @Test func theNoticeAboutItGoesByNowPlayingAndByTheListener() {
        remote.connect(Self.behind)
        remote.pass(60_000)
        #expect(controller.deviceShown == .init(mark: .differs), "Nobody has it in sight.")
        // One screen gives way to the next, which has come before the first is gone.
        controller.nowPlaying(inSight: true, by: "one")
        controller.nowPlaying(inSight: true, by: "other")
        controller.nowPlaying(inSight: false, by: "one")
        #expect(controller.deviceShown?.notice == Self.words)
        remote.pass(DeviceWatch.lasts - 1)
        #expect(controller.deviceShown?.notice == Self.words)
        let before = remote.told
        remote.pass(1)
        #expect(controller.deviceShown == .init(mark: .differs))
        #expect(remote.told == before + 1)
        // Chosen anew it is shown anew, and put away by hand it goes.
        controller.showDevice(.init(differs: .stays))
        #expect(controller.deviceShown?.notice == Self.words)
        controller.putDeviceNoticeAway()
        #expect(controller.deviceShown == .init(mark: .differs))
        // With the words open behind the tap none passes by.
        controller.showDevice(.init(differs: .passes))
        #expect(controller.deviceShown?.notice == Self.words)
        controller.formatOpened(true, by: "one")
        #expect(controller.deviceShown == .init(mark: .differs))
    }

    @Test func withTheWordsOpenOnEitherOfTwoScreensNoneOfItPassesBy() {
        remote.connect(Self.behind)
        controller.nowPlaying(inSight: true, by: "Now Playing")
        controller.formatOpened(true, by: "Now Playing")
        controller.formatOpened(true, by: "alone")
        controller.formatOpened(false, by: "Now Playing")
        remote.pass(DeviceWatch.waits)
        #expect(controller.deviceShown == .init(mark: .differs))
        controller.formatOpened(false, by: "alone")
        #expect(controller.deviceShown == .init(mark: .differs), "They have been read.")
        // Chosen anew it is shown anew, with nothing open.
        controller.showDevice(.init(differs: .stays))
        controller.showDevice(.init(differs: .passes))
        #expect(controller.deviceShown?.notice == Self.words)
    }

    @Test func wordsThatWentAreSaidAgainOnceTheAppWasLeftOrAnotherHelperIsThere() {
        controller.nowPlaying(inSight: true, by: "Now Playing")
        func isSaid() -> Bool {
            remote.pass(DeviceWatch.waits)
            defer { controller.putDeviceNoticeAway() }
            return controller.deviceShown?.notice == Self.words
        }
        remote.connect(Self.behind)
        #expect(isSaid())
        // The connection was lost for a moment.
        remote.reconnect(Self.behind)
        #expect(!isSaid())
        controller.hidden()
        remote.connect(Self.behind)
        #expect(isSaid())
        // Paired anew, it may be another Mac's device that they were about.
        #expect(controller.keep(HandDevice.pairing))
        remote.greet(Self.behind)
        #expect(isSaid())
    }

    @Test func aHelperThatAppearsIsTriedAtOnce() {
        remote.connect()
        remote.lose()
        device.finding.show(Sighting(name: "A Mac", host: "192.168.1.30", port: 47_826, id: HandDevice.certificate.id))
        #expect(line.opened == 2, "Nobody waits for the next try once the helper is there.")
    }

    @Test func whereNobodyIsReachedTheHelperIsLookedForAnewAtEveryEighthTry() {
        let remote = HandRemote()
        remote.controller.shown()
        // The connection asks where to go at each try.
        let asks = remote.device.endpoints[0]
        for _ in 1...7 { _ = asks() }
        remote.pass(0)
        #expect(remote.device.finding.looksAnew == 0)
        _ = asks()
        #expect(remote.device.finding.looksAnew == 0, "Not from within the try.")
        remote.pass(0)
        #expect(remote.device.finding.looksAnew == 1)
    }

    @Test func theAddressThatAnsweredIsKeptForTheNextTime() {
        controller.shown()
        device.finding.show(Sighting(name: "A Mac", host: "192.168.1.30", port: 47_900, id: HandDevice.certificate.id))
        #expect(goes() == Endpoint(host: "192.168.1.30", port: 47_900, certificate: .only(HandDevice.certificate)))
        #expect(controller.address == "192.168.1.30:47900")
        #expect(device.store.pairing?.host == "192.168.1.20", "Until it has answered, it is only a place to try.")
        remote.greet()
        #expect(controller.pairing?.host == "192.168.1.30")
        #expect(controller.pairing?.port == 47_900)
        #expect(device.store.pairing == controller.pairing)
    }

    @Test func anotherHelpersAddressIsNotTried() {
        controller.shown()
        device.finding.show(Sighting(name: "Another Mac", host: "192.168.1.30", port: 47_826, id: "0123456789abcdef"))
        #expect(goes()?.host == "192.168.1.20")
        #expect(goes()?.host == "192.168.1.20")
    }

    @Test func aRemoteThatWasRemovedAtTheMacDoesNotTryAgain() {
        remote.connect()
        line.hear(["type": "bye", "reason": "removed"])
        #expect(controller.link == .removed)
        #expect(controller.state == nil)
        remote.pass(60_000)
        #expect(line.opened == 1)
        #expect(controller.pairing != nil, "Settings still says which helper it was.")
    }

    @Test func thePlaceInTheTrackGoesOnWhileMusicPlays() throws {
        controller.shown()
        line.hear(.opened)
        let hello = try #require(try Fixtures.read("replies.json")["hello"])
        line.hear(hello.merging(["id": .whole(line.lastID)]) { $1 })
        #expect(controller.position == 12.5)
        remote.pass(2_000)
        #expect(controller.position == 14.5)
    }
}
