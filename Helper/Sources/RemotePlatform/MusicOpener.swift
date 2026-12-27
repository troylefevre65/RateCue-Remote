// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation

/// Has macOS open Music, for a remote that asks for just that. The owner asked for it on
/// Dec 26, 2026: until then the running helper never started Music, and a Mac with nobody at it whose
/// Music had quit played nothing until somebody went there. It is the one place in the running helper
/// that does: `MusicApp` sends nothing to a Music that is not running, so that no command can open it
/// by the way.
///
/// Music comes up behind what is in front, as `open -g` has it, and is told nothing. What it shows
/// and what it has lined up is what Music makes of being opened.
public enum MusicOpener {
    /// `isOpen` is whether Music is running, as the caller knows it: an application that runs is
    /// asked by macOS to show its window, and that is not what a remote asks for. `done` is called
    /// once, from any thread: with nil when Music is open, and otherwise with the reason, which names
    /// no file.
    public static func open(
        _ bundleIdentifier: String = MusicApp.bundleIdentifier, isOpen: Bool, done: @escaping (_ whyNot: String?) -> Void
    ) {
        guard !isOpen else { return done(nil) }
        guard let application = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return done("macOS knows no such application")
        }
        let how = NSWorkspace.OpenConfiguration()
        how.activates = false
        how.addsToRecentItems = false
        // What goes wrong comes back as an error. A dialog would stand on a screen nobody looks at.
        how.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: application, configuration: how) { _, error in
            done(error.map { words(for: $0 as NSError) })
        }
    }

    /// An error by its domain and its number, with the one under it. Its own words can name a file.
    static func words(for error: NSError) -> String {
        let under = (error.userInfo[NSUnderlyingErrorKey] as? NSError).map { ", under it \($0.domain) \($0.code)" } ?? ""
        return "\(error.domain) \(error.code)\(under)"
    }
}
