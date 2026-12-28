// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// How much larger the camera draws a pairing's QR code.
public enum Scanning {
    /// The smallest code there is, in millimeters: RateCue's, up to 0.10.0, on a MacBook's display.
    static let smallestCode = 38.0

    /// How much of the picture's shorter side that code takes at the distance from which the lens is sharp. It is enough to
    /// be read, and leaves room for a code more than twice as wide, as a large display draws it.
    static let share = 0.4

    /// The zoom with which it does.
    ///
    /// The main camera of a large new iPhone is sharp only from some 20 to 24 cm on, and whoever holds it goes nearer than
    /// that until the code fills the picture. Apple's sample AVCamBarcode works its zoom out the same way. `sharpFrom` is
    /// that distance in millimeters, with -1 where the device does not know it. `across` is the angle in degrees that the
    /// longer side sees, with 0 where it is not known. Nothing is drawn larger then, nor for a lens that is sharp from nearby.
    public static func zoom(sharpFrom: Int, across: Double, most: Double) -> Double {
        let longerSide = 2 * Double(sharpFrom) * tan(across / 2 * .pi / 180)
        // The picture is 16 to 9.
        return max(1, min(most, longerSide * 9 / 16 * share / smallestCode))
    }
}
