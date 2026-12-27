// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation

/// Whether Music is showing an alert of its own: a window it owns at the level the system keeps for
/// modal panels.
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
///
/// Whether a window's owner is Music is asked of the kernel. The system's list of running
/// applications leaves Music out for one look now and then while it runs, and until Dec 27, 2026 an
/// alert that stood was no alert for that look.
public enum MusicAlert {
    /// The level of a modal panel, 8 on macOS 27.3.
    public static let modalPanelLevel = Int(CGWindowLevelForKey(.modalPanelWindow))

    /// Whether Music shows one. False when Music is not open.
    public static var isShownByMusic: Bool {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return shows(list, level: modalPanelLevel, isMusic: MusicApp.isMusic)
    }

    /// The answer read from the system's list, kept apart from the asking so that it can be tested.
    /// `isMusic` is asked about the owners of windows at that level alone. Mostly there is none.
    static func shows(_ windows: [[String: Any]], level: Int, isMusic: (Int32) -> Bool) -> Bool {
        windows.contains { window in
            guard (window[kCGWindowLayer as String] as? NSNumber)?.intValue == level,
                  let owner = window[kCGWindowOwnerPID as String] as? NSNumber else { return false }
            return isMusic(owner.int32Value)
        }
    }
}
