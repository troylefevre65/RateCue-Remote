// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The wait for the keyboard of the Mac to be quiet, before Music is brought to the front for Play
/// Next. Whatever is typed while Music is in front goes to Music: on Dec 23, 2026, on the Hi-Fi Mac,
/// three key presses meant for another program reached Music in the 1.2 seconds it was in front, and
/// one was the Space bar, which paused the music.
///
/// The wait makes that less likely and cannot rule it out: a key may still be pressed in the second
/// that Music is in front, and the helper has no means to hold it back.
public enum QuietKeyboard {
    /// What the handset is told when somebody keeps typing. No command in it, and it fits a phone.
    public static let refusal = "Somebody is typing at the Mac, so Music was not brought to the front there. Try again in a moment."

    /// True once no key has been pressed for `quietFor` seconds. False when `within` seconds pass
    /// first. `sinceKey` gives the seconds since the last key press at the Mac, in any program.
    public static func wait(
        quietFor: Double, within: Double, poll: Double, sinceKey: () -> Double, now: () -> Double, sleep: (Double) -> Void
    ) -> Bool {
        let deadline = now() + within
        while true {
            if sinceKey() >= quietFor { return true }
            guard now() < deadline else { return false }
            sleep(poll)
        }
    }
}
