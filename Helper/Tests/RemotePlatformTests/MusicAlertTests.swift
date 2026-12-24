// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import RemotePlatform
import Testing

/// How an alert of Music's is read from the system's list of windows.
@Suite struct MusicAlertTests {
    private func window(owner: Int32, layer: Int) -> [String: Any] {
        [kCGWindowOwnerPID as String: NSNumber(value: owner), kCGWindowLayer as String: NSNumber(value: layer)]
    }

    @Test func aWindowOfMusicsAtTheLevelOfAModalPanelIsAnAlert() {
        // As the development Mac's list had it on Dec 24, 2026, with a dialog up in Music: its
        // browser window at level 0 and a second window at level 8.
        let list = [window(owner: 400, layer: 0), window(owner: 400, layer: 8), window(owner: 77, layer: 25)]
        #expect(MusicAlert.shows(list, processIdentifier: 400, level: 8))
    }

    @Test func musicsOrdinaryWindowsAndAnotherProgramsPanelAreNot() {
        let list = [window(owner: 400, layer: 0), window(owner: 400, layer: 3), window(owner: 77, layer: 8)]
        #expect(!MusicAlert.shows(list, processIdentifier: 400, level: 8))
        #expect(!MusicAlert.shows([], processIdentifier: 400, level: 8))
    }

    @Test func theLevelLookedForIsTheOneSeen() {
        #expect(MusicAlert.modalPanelLevel == 8)
    }
}
