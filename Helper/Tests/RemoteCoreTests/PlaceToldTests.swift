// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteCore

@Suite struct PlaceToldTests {
    /// Which of these looks, one after the other, have the remotes told. Each says how far the place is off from where they had it.
    private func told(_ looks: Double...) -> [Bool] {
        var place = PlaceTold()
        return looks.map { place.isOff(by: $0) }
    }

    @Test func aPlaceThatTwoLooksHaveOffByAsMuchIsTold() {
        #expect(told(1.2, 1.2) == [false, true])
        #expect(told(-0.9, -0.8) == [false, true])
        #expect(told(0.11, 0.11) == [false, true])
        #expect(told(-0.19, -0.19) == [false, true], "Music said 0 right after a skip.")
        #expect(told(0.1, 0.1, 0.1) == [false, false, false], "So little is nobody's concern.")
    }

    @Test func aLookThatMusicKeptWaitingIsNotBelieved() {
        #expect(told(0, -0.6, 0, 0.1, -0.7, 0) == Array(repeating: false, count: 6))
        #expect(told(-0.5, -1.1) == [false, false], "Two that say different things.")
        #expect(told(0.05, 0.2) == [false, false], "The first of them had it where the remotes do.")
    }

    @Test func aPlaceFarOffIsToldAtOnce() {
        #expect(told(1.5) == [false] && told(1.51) == [true] && told(-40) == [true])
        // A Music that stands still and says that it plays is behind by more at each look.
        #expect(told(-0.5, -1.1, -1.7) == [false, false, true])
    }

    @Test func aPlaceThatWasToldIsTheOneToGoBy() {
        var place = PlaceTold()
        _ = place.isOff(by: 1.2)
        place.wasTold()
        // The next look is the first one since, and the one after it the second.
        let looks = [place.isOff(by: 1.2), place.isOff(by: 1.2)]
        #expect(looks == [false, true])
    }
}
