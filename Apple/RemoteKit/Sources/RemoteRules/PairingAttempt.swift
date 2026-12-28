// SPDX-License-Identifier: GPL-3.0-only

/// Pairing, from the remote's side: it sends what the person at the Mac was shown, and is given a
/// token. `pair` is the first and only request on its connection. The session that follows opens a
/// connection of its own and says hello there.
///
/// With the secret from the QR code, the line accepts only the certificate the code named, and with
/// twelve typed digits only the one that they name. With six typed digits it takes whatever certificate
/// it is shown, and the pairing is not to be kept until a person has compared that certificate's check
/// number with the one on the Mac.
public final class PairingAttempt {
    public enum Result: Equatable, Sendable {
        /// `helper` is the helper's name, and `handset` what the Mac's list calls this remote by.
        case paired(token: String, helper: String, handset: String)
        /// The helper answered, and would not pair. `code` is one of `Errors`, and `message` is in words
        /// for the screen.
        case refused(code: String, message: String)
        /// The helper could not be reached, or another one answered. Nothing was sent to it.
        case failed(String?)
        /// The helper was sent what the person was shown, and gave no answer.
        case lost(String?)
    }

    private let line: any Line
    private let clock: any RunningClock
    private let proof: Proof
    /// What the Mac's list of remotes calls this one.
    private let name: String
    private let connected: () -> Void
    private let done: (Result) -> Void
    /// True once what the person was shown has been sent.
    private var asked = false
    private var finished = false
    private var timeout: (any Pending)?

    /// `connected` is called once the connection is made, before anything is sent over it.
    public init(
        line: any Line, clock: any RunningClock, proof: Proof, name: String, connected: @escaping () -> Void = {}, done: @escaping (Result) -> Void
    ) {
        self.line = line
        self.clock = clock
        self.proof = proof
        self.name = name
        self.connected = connected
        self.done = done
    }

    public func start() {
        timeout = clock.after(Session.usualAnswerWithin) { [weak self] in self?.failed("The helper did not answer.") }
        line.open { [weak self] event in
            guard let self, !finished else { return }
            switch event {
            case .opened:
                connected()
                asked = line.send(Request.pair(proof, name: name).text(id: 1))
                if !asked { failed(nil) }
            case let .text(message): read(message)
            case let .closed(why): failed(why)
            }
        }
    }

    public func cancel() {
        guard !finished else { return }
        finished = true
        timeout?.cancel()
        line.close()
    }

    private func read(_ message: String) {
        guard case let .reply(reply) = Incoming(reading: message), reply.id == 1 else { return }
        if let error = reply.error {
            end(.refused(code: error.code, message: error.message))
        } else if let token = reply.token, !token.isEmpty {
            end(.paired(token: token, helper: reply.helper ?? "", handset: reply.handset ?? ""))
        } else {
            end(.refused(code: Errors.badRequest, message: "The helper gave no token."))
        }
    }

    private func failed(_ why: String?) { end(asked ? .lost(why) : .failed(why)) }

    private func end(_ result: Result) {
        guard !finished else { return }
        finished = true
        timeout?.cancel()
        line.close()
        done(result)
    }
}
