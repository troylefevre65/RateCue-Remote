// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The wait for a quiet keyboard before Music is brought to the front, with a clock of its own.
@Suite struct QuietKeyboardTests {
    /// A keyboard whose last key press was at `lastKey` on a clock that only `sleep` moves.
    final class Desk {
        var clock = 100.0
        var keys: [Double]
        var slept = 0
        init(keys: [Double]) { self.keys = keys }
        func sinceKey() -> Double { clock - (keys.last(where: { $0 <= clock }) ?? -1000) }
        func wait(quietFor: Double = 1, within: Double = 2) -> Bool {
            QuietKeyboard.wait(
                quietFor: quietFor, within: within, poll: 0.1, sinceKey: sinceKey, now: { self.clock },
                sleep: { self.clock += $0; self.slept += 1 }
            )
        }
    }

    @Test func aKeyboardNobodyIsAtIsNotWaitedFor() {
        let desk = Desk(keys: [40])
        #expect(desk.wait())
        #expect(desk.slept == 0)
        #expect(desk.clock == 100)
    }

    @Test func typingThatStopsIsWaitedOut() {
        // The last key was 0.3 seconds ago, and no more come.
        let desk = Desk(keys: [99.2, 99.7])
        #expect(desk.wait())
        #expect(desk.clock >= 100.7 - 0.001)
        #expect(desk.clock < 100.9)
    }

    @Test func somebodyWhoKeepsTypingIsNotInterrupted() {
        // A key every 0.4 seconds, for longer than the wait.
        let desk = Desk(keys: stride(from: 99.0, through: 104.0, by: 0.4).map { $0 })
        #expect(!desk.wait())
        // Given up at the end of the wait, and not before.
        #expect(desk.clock >= 102 - 0.001)
        #expect(desk.clock < 102.2)
    }

    @Test func theRefusalFitsAPhoneAndHasNoCommand() {
        #expect(QuietKeyboard.refusal.count <= 135)
        #expect(!QuietKeyboard.refusal.contains("--"))
        #expect(QuietKeyboard.refusal.contains("typing at the Mac"))
    }
}
