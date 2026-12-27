// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct SweepTests {
    /// The numbers are a simulator's, for moves of 240 and of 80 points at 100, 450 and 1,500 points a second.
    @Test func aFingerThatIsStillMovingGoesToAnotherTrack() {
        for (across, on) in [(240.0, 13.0), (80, 15), (240, 71), (80, 35), (240, 272), (80, 285)] {
            #expect(Sweep(across: -across, down: 12, on: -on) == .toNext, "\(across) and \(on)")
            #expect(Sweep(across: across, down: -12, on: on) == .toPrevious, "\(across) and \(on)")
        }
    }

    @Test func aFingerAtRestAsksForNothingHoweverFarItWent() {
        for (across, on) in [(-240.0, -1.0), (-80, -8), (-300, 0)] { #expect(Sweep(across: across, down: 0, on: on) == nil, "\(across) and \(on)") }
        #expect(Sweep(across: -240, down: 0, on: 60) == nil, "It was on its way back.")
    }

    @Test func aTouchInPassingAndAMoveUpOrDownAskForNothing() {
        #expect(Sweep(across: -55, down: 0, on: -200) == nil)
        #expect(Sweep(across: -56, down: 28, on: -200) == .toNext)
        #expect(Sweep(across: -100, down: 51, on: -200) == nil)
        #expect(Sweep(across: 10, down: 240, on: 40) == nil)
    }
}
