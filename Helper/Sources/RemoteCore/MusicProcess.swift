// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Says whether Music is running, across a look that finds no Music for a moment while it runs.
///
/// The system's list of running applications has been seen to leave Music out for one look while
/// Music played. On the Hi-Fi Mac on Dec 21, 2026 that ended a play sequence after its first skip
/// with "Music is not running", and left Music on the second track of the album. RateCue's log has
/// the same empty look seven times in that hour. So a look that finds no Music is checked against
/// the process found before, by a question that does not go through that list.
public struct MusicProcessFollower: Sendable {
    /// The process last found to be Music.
    public private(set) var processID: Int32?
    /// How many looks in a row were answered from the process found before.
    public private(set) var emptyLooks = 0

    public init() {}

    /// `lookup` is Music's process as the list of running applications gives it, nil when the list
    /// has none. `isMusic` says whether a process is still Music, without asking that list.
    public mutating func isRunning(lookup: Int32?, isMusic: (Int32) -> Bool) -> Bool {
        if let lookup {
            processID = lookup
            emptyLooks = 0
            return true
        }
        if let processID, isMusic(processID) {
            emptyLooks += 1
            return true
        }
        processID = nil
        emptyLooks = 0
        return false
    }

    /// How many times a command is sent again after AppleScript said that Music was not running
    /// while Music's process was alive.
    public static let mostRepeats = 2

    /// True when a command that AppleScript refused with "not running" should be sent again.
    ///
    /// Every command begins with AppleScript's own look at whether Music is running, so that a
    /// command for a Music that has just quit cannot open it. That is a second look of the kind the
    /// list of running applications got wrong. When it says no, nothing has been sent to Music, so
    /// the command can be sent again without doing anything twice: and it is, when the process found
    /// before is still Music by the kernel's word, and not more than `mostRepeats` times.
    public func shouldSendAgain(afterRefusals refusals: Int, isMusic: (Int32) -> Bool) -> Bool {
        guard refusals <= Self.mostRepeats, let processID else { return false }
        return isMusic(processID)
    }
}
