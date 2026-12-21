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
}
