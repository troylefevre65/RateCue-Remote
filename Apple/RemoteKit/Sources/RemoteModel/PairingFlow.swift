// SPDX-License-Identifier: GPL-3.0-only
import Combine
import Foundation
import RemoteLink
import RemoteRules

/// Pairing as the person at the remote goes through it: a QR code read or a link opened, or the code typed
/// and the check number compared. The screen shows its stage and hands on what is tapped.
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
        /// Paired by a typed code. Only a person comparing the two numbers can say that what answered is their
        /// Mac.
        case comparing(String)
        /// Paired, and kept.
        case done
    }

    @Published public private(set) var stage = Stage.choosing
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
    private var attempt: PairingAttempt?
    private var line: (any Line)?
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
        return controller.noneFound ? "Still looking for helpers. \(Self.sameNetwork)" : "Looking for helpers on this network\u{2026}"
    }

    /// The one of them that the code goes to: the one that was tapped, or the only one there is.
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
        pair(to: Endpoint(host: link.host, port: link.port, certificate: link.certificate), .secret(link.secret), found: nil)
    }

    // MARK: With the typed code

    /// Pairs by the six digits, with the helper that is picked of those Bonjour shows.
    public func pair(code: String) {
        guard let code = digits(code) else { return }
        guard let helper = picked else {
            said = helpers.isEmpty ? (scans ? Self.noneToPickScan : Self.noneToPick) : Self.pickAHelper
            return
        }
        pair(to: Endpoint(host: helper.host, port: helper.port, certificate: nil), .code(code), found: helper)
    }

    /// Pairs by the six digits, with a helper whose address was given by hand.
    public func pair(code: String, host: String, port: String) {
        guard let code = digits(code) else { return }
        let host = host.trimmingCharacters(in: .whitespaces)
        guard HomeNetwork.allows(host), let port = Int(port.trimmingCharacters(in: .whitespaces)), (1...65_535).contains(port) else {
            said = Self.addressNeeded
            return
        }
        pair(to: Endpoint(host: host, port: port, certificate: nil), .code(code), found: nil)
    }

    private func digits(_ code: String) -> String? {
        let code = code.filter { !$0.isWhitespace }
        guard Proof.isCode(code) else {
            said = Self.codeNeeded
            return nil
        }
        return code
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

    private func pair(to endpoint: Endpoint, _ proof: Proof, found: Sighting?) {
        abandon()
        said = nil
        stage = .working
        let called = name.nonBlank ?? device.nonBlank ?? "Remote"
        let line = controller.pairingLine(to: endpoint)
        self.line = line
        attempt = controller.pair(over: line, proof, name: called) { [weak self] result in
            guard let self else { return }
            // The certificate the line was shown is gone once it is closed, so it is asked for first.
            let shown = shownBeforeClosing
            attempt = nil
            self.line = nil
            switch result {
            case let .paired(token, helper, handset):
                paired(endpoint, found: found, shown: shown) {
                    Pairing(helper: helper, certificate: $0, host: endpoint.host, port: endpoint.port, token: token, handsetName: called, handsetID: handset)
                }
            // The helper answers a wrong code, a used one and a late one alike, so that a guess learns nothing.
            case let .refused(code, message): fail(code == Errors.unauthorized ? "\(message) \(Self.refusedHint)" : message)
            case let .failed(why):
                let why = why ?? HelperLine.cannotBeReached
                fail(why == HelperLine.cannotBeReached ? "\(why) \(Self.sameNetwork)" : why)
            }
        }
    }

    private var shownBeforeClosing: Fingerprint? { (line as? any CertificateShowing)?.shown }

    private func paired(_ endpoint: Endpoint, found: Sighting?, shown: Fingerprint?, _ make: (Fingerprint) -> Pairing) {
        if let certificate = endpoint.certificate {
            // The QR code named the certificate and the connection took no other: this is the helper.
            return keep(make(certificate))
        }
        // By a typed code the connection took whatever certificate it was shown.
        guard let shown else { return fail(Self.noCertificate) }
        if let id = found?.id, id.lowercased() != shown.id { return fail(Self.notTheFound) }
        made = make(shown)
        stage = .comparing(shown.checkNumber)
    }

    private func keep(_ pairing: Pairing) {
        guard controller.keep(pairing) else { return fail(Self.notKept) }
        stage = .done
    }

    private func fail(_ words: String) {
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
    public func hidden() { if attempt != nil { cancel() } }

    private func abandon() {
        attempt?.cancel()
        attempt = nil
        line = nil
        made = nil
    }

    // MARK: Words

    /// The way through RateCue's menu. Terminal knows the helper by no short name, and INSTALL.md has the whole command for a Mac
    /// without RateCue.
    public static let step =
        "On the Mac, choose RateCue Remote in RateCue's menu, then \u{201C}Pair a Handset\u{2026}\u{201D}. It shows a QR code, a six-digit code and a check number. They are good for two minutes and for one remote."
    public static let confirmLink = "Pair only if you have just started this pairing at your own Mac."
    /// RateCue up to 0.10.1 has the used-up code in large digits beside the check number in small ones, and both have six.
    public static let compare =
        "The Mac shows a six-digit check number, which is not the code you typed. If it is the number below, what answered is your Mac."
    static let noCamera = "The camera cannot be used. Type the code instead."
    /// Of an iPad's window that has only a part of the screen.
    public static let cameraWantsTheScreen = "The camera is there for an app that has the whole screen. Give this one all of it, or type the code instead."
    public static let cameraIsAway = "Something else has the camera for now. Type the code instead, or wait."
    static let notALink = "That QR code is not a RateCue Remote pairing."
    static let outside = "That pairing names an address that is not on the home network, so it is not used."
    static let codeNeeded = "The code has six digits."
    static let pickAHelper = "Choose a helper, or give its address."
    /// Why the first iPhone of all found no helper: a guest network keeps what is on it away from the Mac.
    static let sameNetwork = "This device has to be on the same network as the Mac, and not on a guest network."
    /// The code alone does not say which Mac it is for.
    static let noneToPick = "The app has not found a helper yet. \(sameNetwork) If it is, give the helper's address by hand."
    static let noneToPickScan = "The app has not found a helper yet. \(sameNetwork) If it is, scan the QR code, which says where the helper is."
    static let addressNeeded = "Give an address on the home network, in numbers, and its port."
    static let refusedHint = "The code may be mistyped, used already, or more than two minutes old. Start a new pairing at the Mac."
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
