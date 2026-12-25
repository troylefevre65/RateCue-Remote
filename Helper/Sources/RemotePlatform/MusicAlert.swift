// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import CoreGraphics
import Foundation

/// Whether an application is showing an alert of its own: a window it owns at the level the system
/// keeps for modal panels.
///
/// On Dec 24, 2026 Music on the Hi-Fi Mac stood in an alert for nearly two hours. It played nothing
/// it was sent, and when the alert was closed it acted on all of it at once: 13 plays and 2 stops.
/// So the helper looks for an alert before it sends Music anything that plays, and sends nothing
/// into one.
///
/// The system's list of windows is read, and Music is asked nothing. The list gives each window's
/// owner and level with no permission from the person at the Mac: only a window's name and its
/// picture take one, and neither is read. Tried on the development Mac the same day, with a dialog
/// put up in Music: a second window of Music's at level 8, and gone when the dialog closed. An
/// alert Music puts up by itself was not seen with it.
public enum MusicAlert {
    /// The level of a modal panel, 8 on macOS 27.3.
    public static let modalPanelLevel = Int(CGWindowLevelForKey(.modalPanelWindow))

    /// Whether Music shows one. False when Music is not open.
    public static var isShownByMusic: Bool {
        guard let music = NSRunningApplication.runningApplications(withBundleIdentifier: MusicApp.bundleIdentifier).first else { return false }
        return isShown(by: music.processIdentifier)
    }

    public static func isShown(by processIdentifier: pid_t) -> Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return shows(list, processIdentifier: processIdentifier, level: modalPanelLevel)
    }

    /// The answer read from the system's list, kept apart from the asking so that it can be tested.
    public static func shows(_ windows: [[String: Any]], processIdentifier: pid_t, level: Int) -> Bool {
        windows.contains { window in
            (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == processIdentifier
                && (window[kCGWindowLayer as String] as? NSNumber)?.intValue == level
        }
    }
}
