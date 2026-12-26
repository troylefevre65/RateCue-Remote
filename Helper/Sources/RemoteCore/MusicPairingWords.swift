// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What somebody at the Mac is told with the passcode by which Music comes to know the helper.
/// Whoever shows the passcode shows this with it: the command at the Mac, the note on the Mac's
/// screen, and a handset.
///
/// Music 1.7.3 quits unexpectedly when the OK of the page it shows after the passcode is pressed
/// with Return or Enter. That OK takes the remote off Music's list, and pressed with a key Music
/// takes it off twice: its queue of what is to go waits while a key is down, and the remote is
/// freed once without the queue and once by it. Pressed with the mouse, the button acts as the
/// mouse button goes up, and the queue does not wait. It was met at the development Mac on
/// Dec 25, 2026, and read in Music's program file there and at the Hi-Fi Mac, where the OK had
/// been clicked and Music ran on.
///
/// Music has stored the remote by then, and keeps it: opened again at the development Mac, it knew
/// the helper with no passcode.
public enum MusicPairingWords {
    /// What Music says on the page that has the OK.
    public static let musicSays = "Your Remote is now able to control Music."

    /// What to do, in the order it is done.
    public static func how(name: String, passcode: String) -> String {
        "In Music, select \(name) below Devices in the sidebar and type the passcode \(passcode). Type nothing after the four digits. "
            + "Music then says \"\(musicSays)\" Click OK there with the mouse. "
            + "Do not press Return or Enter: Music 1.7.3 quits when that OK is pressed with a key."
    }

    /// The same in a few words, for a title.
    public static func inShort(passcode: String) -> String {
        "Type \(passcode) in Music, then click OK with the mouse"
    }

    /// What is said where Music was open when the passcode was shown and is not open after it.
    public static let musicQuit = "Music has quit. Music 1.7.3 does that when its OK is pressed with Return or Enter. "
        + "What it had stored it keeps, so it knows the helper when it is opened again, if the passcode was typed."
}
