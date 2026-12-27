// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import Testing
@testable import RemotePlatform

/// How an alert of Music's is read from the system's list of windows.
@Suite struct MusicAlertTests {
    private func window(owner: Int32, layer: Int) -> [String: Any] {
        [kCGWindowOwnerPID as String: NSNumber(value: owner), kCGWindowLayer as String: NSNumber(value: layer)]
    }

    @Test func aWindowOfMusicsAtTheLevelOfAModalPanelIsAnAlert() {
        // As the development Mac's list had it on Dec 24, 2026, with a dialog up in Music: its
        // browser window at level 0 and a second window at level 8.
        let list = [window(owner: 400, layer: 0), window(owner: 400, layer: 8), window(owner: 77, layer: 25)]
        #expect(MusicAlert.shows(list, level: 8) { $0 == 400 })
    }

    @Test func musicsOrdinaryWindowsAndAnotherProgramsPanelAreNot() {
        let list = [window(owner: 400, layer: 0), window(owner: 400, layer: 3), window(owner: 77, layer: 8)]
        #expect(!MusicAlert.shows(list, level: 8) { $0 == 400 })
        #expect(!MusicAlert.shows([], level: 8) { _ in true })
    }

    @Test func whoOwnsAWindowIsAskedOfPanelsAlone() {
        let list = [window(owner: 400, layer: 0), window(owner: 77, layer: 8), window(owner: 400, layer: 8), window(owner: 78, layer: 8)]
        var asked: [Int32] = []
        #expect(MusicAlert.shows(list, level: 8) { asked.append($0); return $0 == 400 })
        #expect(asked == [77, 400])
        #expect(!MusicAlert.shows([[kCGWindowLayer as String: NSNumber(value: 8)]], level: 8) { _ in true }, "a window with no owner is nobody's")
    }

    @Test func theLevelLookedForIsTheOneSeen() {
        #expect(MusicAlert.modalPanelLevel == 8)
    }
}
