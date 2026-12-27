// SPDX-License-Identifier: GPL-3.0-only

/// What a person at a terminal is told while a pairing is open. A remote is a phone or a tablet,
/// which reads the code with its camera, or a device that has none, as a television's box is, and
/// takes the digits typed in its app.
public enum PairingWords {
    /// Above the QR code. `seconds` is how long the pairing stays open.
    public static func before(seconds: Int, hasPicture: Bool) -> [String] {
        [
            "A pairing is open for \(seconds) seconds, for one remote.",
            hasPicture
                ? "In the app on a phone or a tablet, read this with the camera:"
                : "This Mac has no address on a home network, so there is no QR code to show."
        ]
    }

    /// Below it. `check` is what an older app shows, which takes the first six digits alone and
    /// could not know the helper by them.
    public static func after(typed: TypedCode, check: String) -> [String] {
        [
            "Or type these digits in the app, as on a device with no camera:  \(typed.spaced)",
            "An app that takes only the first six then shows a check number. It must read:  \(check)"
        ]
    }
}
