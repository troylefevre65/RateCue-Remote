// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

struct ScanningTests {
    /// About what an iPhone's main camera sees across.
    private let across = 70.0

    /// The picture's shorter side at a distance, both in millimeters, with no zoom.
    private func shorterSide(at distance: Int) -> Double { 2 * Double(distance) * tan(across / 2 * .pi / 180) * 9 / 16 }

    @Test func aLensThatIsSharpOnlyFromFurtherOnDrawsTheCodeLarger() {
        // With 2 at 24 cm, two of Apple's readers read codes of 38 and of 68 mm from there to 50 cm.
        for (sharpFrom, zoom) in [(240, 1.99), (200, 1.66), (150, 1.24)] {
            #expect(abs(Scanning.zoom(sharpFrom: sharpFrom, across: across, most: 100) - zoom) < 0.01, "\(sharpFrom)")
        }
    }

    @Test func atThatDistanceTheSmallestCodeIsLargeEnoughAndTheLargestStillFits() {
        for sharpFrom in stride(from: 130, through: 400, by: 10) {
            let zoom = Scanning.zoom(sharpFrom: sharpFrom, across: across, most: 100)
            let shown = shorterSide(at: sharpFrom) / zoom
            #expect(abs(Scanning.smallestCode / shown - 0.4) < 0.001, "\(sharpFrom)")
            // As RateCue draws it on a display of 0.353 mm to the point.
            #expect(shown > 93.5, "\(sharpFrom)")
        }
    }

    @Test func aLensThatIsSharpFromNearbyIsLeftAsItIs() {
        for sharpFrom in [40, 70, 100, 120] { #expect(Scanning.zoom(sharpFrom: sharpFrom, across: across, most: 100) == 1, "\(sharpFrom)") }
    }

    @Test func whatTheCameraDoesNotKnowOrCannotDoChangesNothing() {
        #expect(Scanning.zoom(sharpFrom: -1, across: across, most: 100) == 1)
        #expect(Scanning.zoom(sharpFrom: 240, across: 0, most: 100) == 1)
        #expect(Scanning.zoom(sharpFrom: 240, across: across, most: 1) == 1)
        #expect(Scanning.zoom(sharpFrom: 240, across: across, most: 1.5) == 1.5)
    }
}
