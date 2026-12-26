// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteLink

@Suite struct MainClockTests {
    @Test func theClockRunsOn() async throws {
        let clock = MainClock()
        let before = clock.tick()
        try await Task.sleep(nanoseconds: 20_000_000)
        #expect(clock.tick() - before >= 20)
    }
}
