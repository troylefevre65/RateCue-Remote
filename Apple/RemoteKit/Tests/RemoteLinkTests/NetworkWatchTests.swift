// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteLink

@MainActor struct NetworkWatchTests {
    @Test func onlyADeviceWithNeitherWifiNorACableIsAway() {
        let network = NetworkWatch()
        #expect(!network.away, "The system has said nothing yet.")
        let cases: [(wifi: Bool?, cable: Bool?, away: Bool)] = [
            (false, nil, false), (nil, false, false), (true, false, false), (false, true, false), (true, true, false), (false, false, true)
        ]
        for one in cases {
            network.onWifi = one.wifi
            network.onCable = one.cable
            #expect(network.away == one.away, "\(one)")
        }
    }

    /// The Mac the tests run on has a network or has none. The system says which, and nothing of it is kept once nobody asks.
    @Test func theSystemSaysOfBoth() async {
        let network = NetworkWatch()
        network.start {}
        #expect(await comes { network.onWifi != nil && network.onCable != nil })
        network.stop()
        #expect(network.onWifi == nil && network.onCable == nil)
        #expect(!network.away)
    }
}
