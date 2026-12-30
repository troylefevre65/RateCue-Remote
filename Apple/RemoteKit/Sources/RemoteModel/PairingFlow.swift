// SPDX-License-Identifier: GPL-3.0-only
import Combine
import Foundation
import RemoteLink
import RemoteRules

/// Pairing as the person at the remote goes through it: a QR code read or a link opened, or the digits typed
/// that the Mac shows. The screen shows its stage and hands on what is tapped.
public final class PairingFlow: ObservableObject {
    public enum Stage: Equatable {
        /// The ways to pair are on show.
        case choosing
        /// The camera looks for the QR code.
        case scanning
        /// The helper is being asked.
        case working
        /// A pairing link was opened from outside the app. Nothing is sent until the person has said so.
        case asking(PairingLink)
        /// Paired by six typed digits, all that an older helper shows. Only a person comparing the two numbers can say
        /// that what answered is their Mac.
        case comparing(String)
        /// Paired, and kept.
        case done
    }

    /// A second tap on what led to the next one does nothing there: it may not say for the person that the two numbers are the same.
    @Published public private(set) var stage = Stage.choosing { didSet { if stage != oldValue { controller.tapDid() } } }
    /// What went wrong, in words for the screen.
    @Published public private(set) var said: String?
    /// What the Mac's list of remotes will call this one.
    @Published public var name: String
    /// The helper the person tapped, by its name. Nil until one is.
    @Published public var chosen: String?

    private let controller: Controller
    /// What the device calls itself, for a person who gives no name.
    private let device: String
    /// Whether it has a camera to read the QR code with.
    private let scans: Bool
    private var attempts: [PairingAttempt] = []
    private var made: Pairing?

    public init(_ controller: Controller, name: String, scans: Bool) {
        self.controller = controller
        self.scans = scans
        device = String(name.prefix(Request.longestName))
        self.name = controller.pairing?.handsetName.nonBlank ?? device
    }

    /// The helpers of the home network that Bonjour shows.
    public var helpers: [Sighting] { controller.helpers.filter { HomeNetwork.allows($0.host) } }

    /// What stands in their place while there is none.
    public var noHelpers: String {
        if controller.networkRefused { return HelperLine.localNetworkNotAllowed }
        return controller.noneFound ? "Still looking for helpers. The Mac has to have the RateCue Remote helper. \(Self.sameNetwork)" : "Looking for helpers on this network\u{2026}"
    }

    /// The one of them that is asked first, and with six digits alone: the one that was tapped, or the only one there is.
    public var picked: Sighting? { Whereabouts.picked(helpers, chosen: chosen) }

    // MARK: With the QR code

    public func scan() {
        said = nil
        stage = .scanning
    }

    public func stopScanning() { if stage == .scanning { stage = .choosing } }

    public func cannotScan() {
        stage = .choosing
        said = Self.noCamera
    }

    /// The camera has read a code. False for one that is no pairing of the home network's, and the camera goes on
    /// looking.
    @discardableResult
    public func scanned(_ text: String) -> Bool {
        guard stage == .scanning, let link = usable(text) else { return false }
        pair(with: link)
        return true
    }

    /// The app was opened by a pairing link that another app read. One that cannot be used says so, and changes nothing else.
    public func opened(_ text: String) {
        guard let link = usable(text) else { return }
        abandon()
        stage = .asking(link)
    }

    public func pairWithLink() { if case let .asking(link) = stage { pair(with: link) } }

    /// What the question says of a pairing that is there. Only one helper is kept, so whoever has a pairing that works is told that this one
    /// would take its place. Nil where nothing is lost.
    public func replaced(by link: PairingLink) -> String? {
        guard let paired = controller.pairing, link.replaces(paired.certificate) else { return nil }
        return "This remote is paired with \(paired.helper.nonBlank ?? "another helper") now. This helper would take its place."
    }

    /// The pairing link in `text`, when it is one and names an address on the home network. Says why when it is not.
    private func usable(_ text: String) -> PairingLink? {
        guard let link = PairingLink(parsing: text) else {
            said = Self.notALink
            return nil
        }
        guard HomeNetwork.allows(link.host) else {
            said = Self.outside
            return nil
        }
        said = nil
        return link
    }

    private func pair(with link: PairingLink) {
        pair(.secret(link.secret), with: [Place(at: Endpoint(host: link.host, port: link.port, certificate: .only(link.certificate)))])
    }

    // MARK: With the typed digits

    /// Pairs by the digits, with one of the helpers that Bonjour shows. Twelve digits say which, so nobody has to choose it: all of
    /// them are looked at, and the code goes to the one that fits and to no other. Six would go to each.
    public func pair(code: String) {
        guard let typed = digits(code) else { return }
        var those = picked.map { [$0] } ?? []
        if typed.namesTheHelper { those += helpers.filter { !those.contains($0) } }
        guard !those.isEmpty else {
            said = helpers.isEmpty ? (scans ? Self.noneToPickScan : Self.noneToPick) : Self.pickAHelper
            return
        }
        pair(.code(typed.code), with: those.prefix(Self.mostLookedAt).map { Place(at: Endpoint(host: $0.host, port: $0.port, typed: typed), found: $0) })
    }

    /// How many are looked at. Each is a chance in a million for one that is not meant.
    static let mostLookedAt = 8

    /// Pairs by the digits, with a helper whose address was given by hand.
    public func pair(code: String, host: String, port: String) {
        guard let typed = digits(code) else { return }
        let host = host.trimmingCharacters(in: .whitespaces)
        guard HomeNetwork.allows(host), let port = Int(port.trimmingCharacters(in: .whitespaces)), (1...65_535).contains(port) else {
            said = Self.addressNeeded
            return
        }
        pair(.code(typed.code), with: [Place(at: Endpoint(host: host, port: port, typed: typed))])
    }

    private func digits(_ code: String) -> TypedCode? {
        let typed = TypedCode(typed: code)
        if typed == nil { said = Self.codeNeeded }
        return typed
    }

    /// The person has compared the check numbers.
    public func compared(same: Bool) {
        guard case .comparing = stage, let made else { return }
        self.made = nil
        if same {
            keep(made)
        } else {
            said = Self.numbersDiffer
            stage = .choosing
        }
    }

    // MARK: The pairing itself

    /// Where a helper may be, and what Bonjour said of it if it was found there.
    private struct Place {
        let at: Endpoint
        var found: Sighting?
    }

    /// Asks the helper at each of these places. They are more than one only where each connection knows by itself which helper is
    /// meant, and ends with any other before anything is sent. So all are looked at at once, and one that sleeps costs no time.
    private func pair(_ proof: Proof, with places: [Place]) {
        abandon()
        said = nil
        stage = .working
        let called = name.nonBlank ?? device.nonBlank ?? "Remote"
        var left = places.count
        // One has shown a certificate that is not meant, and these did not answer.
        var another = false
        var away: [String] = []
        attempts = places.enumerated().map { nth, place in
            let line = controller.pairingLine(to: place.at)
            return controller.pair(over: line, proof, name: called, connected: { [weak self] in self?.goOn(withOnly: nth) }) { [weak self] result in
                guard let self else { return }
                let shown = (line as? any CertificateShowing)?.shown
                switch result {
                case let .paired(token, helper, handset):
                    paired(place, shown: shown) {
                        Pairing(helper: helper, certificate: $0, host: place.at.host, port: place.at.port, token: token, handsetName: called, handsetID: handset)
                    }
                // The helper answers a wrong code, a used one and a late one alike, so that a guess learns nothing.
                case let .refused(code, message): fail(code == Errors.unauthorized ? "\(message) \(Self.hint(place.at.certificate))" : message)
                case let .lost(why): fail(why ?? HelperLine.cannotBeReached)
                // It has shown the certificate that is meant. So it is the one, however it ended, and no digit is mistyped.
                case let .failed(why) where shown != nil: fail(why ?? HelperLine.cannotBeReached)
                case let .failed(why):
                    let why = why ?? HelperLine.cannotBeReached
                    if why == HelperLine.notThePairedHelper { another = true } else if let found = place.found { away.append(found.name) }
                    left -= 1
                    guard left == 0 else { return }
                    guard another else { return fail(Self.reason(why, place.at.certificate)) }
                    // The one that is meant may be one that did not answer.
                    let others = away.isEmpty ? "" : " \(Self.listed(away)) cannot be reached."
                    fail(Self.reason(HelperLine.notThePairedHelper, place.at.certificate) + others)
                }
            }
        }
    }

    /// The first connection to be made is the only one that anything is sent over. A helper can be on the list twice for a while, as after
    /// its Mac was given another name. It takes the code once, and would refuse it the second time.
    private func goOn(withOnly nth: Int) { for (other, attempt) in attempts.enumerated() where other != nth { attempt.cancel() } }

    /// Why no helper was paired with, for who has none yet.
    private static func reason(_ why: String, _ certificate: Endpoint.Certificate) -> String {
        switch why {
        case HelperLine.cannotBeReached: "\(why) \(sameNetwork)"
        case HelperLine.notThePairedHelper: if case .named = certificate { notTheOneOfTheDigits } else { notTheOneOfTheLink }
        default: why
        }
    }

    /// "A", "A and B", "A, B and C".
    private static func listed(_ names: [String]) -> String {
        let names = names.sorted()
        return [names.dropLast().joined(separator: ", "), names.last ?? ""].filter { !$0.isEmpty }.joined(separator: " and ")
    }

    /// Digits that name the helper were not mistyped, since they fitted it.
    private static func hint(_ certificate: Endpoint.Certificate) -> String { if case .named = certificate { usedHint } else { refusedHint } }

    private func paired(_ place: Place, shown: Fingerprint?, _ make: (Fingerprint) -> Pairing) {
        abandon()
        // The QR code named the certificate and the connection took no other: this is the helper.
        if case let .only(certificate) = place.at.certificate { return keep(make(certificate)) }
        guard let shown else { return fail(Self.noCertificate) }
        // So did the twelve digits.
        if case .named = place.at.certificate { return keep(make(shown)) }
        // By six digits the connection took whatever certificate it was shown.
        if let id = place.found?.id, id.lowercased() != shown.id { return fail(Self.notTheFound) }
        made = make(shown)
        stage = .comparing(shown.checkNumber)
    }

    private func keep(_ pairing: Pairing) {
        guard controller.keep(pairing) else { return fail(Self.notKept) }
        stage = .done
    }

    private func fail(_ words: String) {
        abandon()
        said = words
        stage = .choosing
    }

    /// The person went back: a pairing left half made is not finished.
    public func cancel() {
        abandon()
        if stage != .done { stage = .choosing }
    }

    /// The app went from sight: a pairing on its way is not finished behind the person's back. One whose number is still to be
    /// compared waits, for the Mac may be a walk away, and so does the camera's place.
    public func hidden() { if !attempts.isEmpty { cancel() } }

    private func abandon() {
        attempts.forEach { $0.cancel() }
        attempts = []
        made = nil
    }

    // MARK: Words

    /// The way through RateCue's menu. Terminal knows the helper by no short name, and INSTALL.md has the whole command for a Mac
    /// without RateCue.
    public static let step =
        "On the Mac, choose RateCue Remote in RateCue's menu, then \u{201C}Pair a Remote\u{2026}\u{201D}. It shows a QR code, and digits to type instead. Both are good for two minutes and for one remote."
    public static let confirmLink = "Pair only if you have just started this pairing at your own Mac."
    /// RateCue up to 0.10.1 has the used-up code in large digits beside the check number in small ones, and both have six.
    public static let compare =
        "The Mac shows a six-digit check number, which is not the code you typed. If it is the number below, what answered is your Mac."
    static let noCamera = "The camera cannot be used. Type the digits instead."
    /// Of an iPad's window that has only a part of the screen.
    public static let cameraWantsTheScreen = "The camera is there for an app that has the whole screen. Give this one all of it, or type the digits instead."
    public static let cameraIsAway = "Something else has the camera for now. Type the digits instead, or wait."
    static let notALink = "That QR code is not a RateCue Remote pairing."
    static let outside = "That pairing names an address that is not on the home network, so it is not used."
    static let codeNeeded = "Type all twelve digits. A Mac with an older helper shows six."
    static let pickAHelper = "Choose a helper, or give its address."
    /// Why the first iPhone of all found no helper: a guest network keeps what is on it away from the Mac.
    static let sameNetwork = "This device has to be on the same network as the Mac, and not on a guest network."
    /// The digits say which Mac is meant, and not where it is.
    static let noneToPick = "The app has not found a helper yet. \(sameNetwork) If it is, give the helper's address by hand."
    static let noneToPickScan = "The app has not found a helper yet. \(sameNetwork) If it is, scan the QR code, which says where the helper is."
    static let addressNeeded = "Give an address on the home network, in numbers, and its port."
    static let refusedHint = "The code may be mistyped, used already, or more than two minutes old. Start a new pairing at the Mac."
    static let usedHint = "These digits were used already, or are more than two minutes old. Start a new pairing at the Mac."
    static let notTheOneOfTheDigits = "A digit is mistyped, or what answered is not the Mac that shows these digits. Nothing was sent to it."
    static let notTheOneOfTheLink = "What answered is not the Mac that shows this QR code. Nothing was sent to it."
    static let notTheFound = "What answered is not the helper that was found on the network. Nothing was kept."
    static let noCertificate = "The helper showed no certificate, so there is nothing to compare. Nothing was kept."
    static let numbersDiffer =
        "The numbers differ, so what answered was not your Mac. Nothing was kept. If the Mac now lists a new remote, remove it there. The code is used up: to try again, start a new pairing at the Mac."
    static let notKept = "The pairing was made, but this device could not keep it. Remove this remote at the Mac and pair again."
}

extension String {
    var nonBlank: String? {
        let words = trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : words
    }
}
