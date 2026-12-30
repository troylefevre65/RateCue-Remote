// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// How the playing track was mastered, and how many of its bits still arrive where Music turns it down.
///
/// The owner asked for both on Dec 27, 2026, after a track at 32%: the apps are to call out the loudness war, what it costs, and that not
/// all the bits get through. A track that is mastered well is worth more to them than bits, so such a one is called out too.
///
/// - **The master.** Its loudness and its true peak are what Music's log has of the track, and RateCue reads them there. A RateCue up to
///   0.11.3 does not. Then the level tells of the loudest ones: Music brings the tracks of a station to -16 LUFS, so one it turns down by
///   10 dB was mastered at -6. One it turns up says nothing, since there its peak can have set the level.
/// - **The bits.** Every sample is multiplied, and what comes of it has to fit the bits of the device. Each 6 dB down cost one bit,
///   counted from the device's. A device with more bits than the track has room for that, and then the track loses none. This is
///   arithmetic: nobody has measured what reaches a device, so the words behind the tap say that it is worked out.
///
/// The level comes in whole percent. Music's own steps are a quarter of a decibel, so the nearest one is taken.
public enum Loudness {
    /// A master as loud as this, in LUFS, or louder is of the loudness war.
    static let warFrom = -9.0
    /// What Music brings a station's tracks to.
    static let target = -16.0
    /// A level by which the master would be louder than this says nothing of it.
    static let loudest = -2.0
    /// How far the peaks of a dynamic master stand above its loudness at least, and above its loudest passage, in tenths of a decibel. The
    /// first alone would praise a track that is squeezed flat wherever it is loud, and has some quiet passages.
    static let dynamicFrom = 140, dynamicPassageFrom = 80
    private static let decibelsOfABit = 20 * log10(2.0)

    static func tenths(_ number: Double) -> Int { Int((number * 10).rounded()) }
    /// A number of tenths as it is written, with the minus as long as a figure is wide.
    static func written(_ tenths: Int) -> String { "\(tenths < 0 ? "\u{2212}" : "")\(tenths.magnitude / 10).\(tenths.magnitude % 10)" }

    /// By how many decibels Music turns the playing track down. Nil where it does not.
    static func down(_ state: RemoteState) -> Double? {
        guard let level = state.turnedTo, level > 0, level < 100 else { return nil }
        return (80 * log10(100 / Double(level))).rounded() / 4
    }

    /// The loudness the playing track was mastered at, where it is one of the loudest: 6 for -6 LUFS. Its peaks stand about as many
    /// decibels above that, since those of so loud a master reach full scale and little more. How far its quiet passages lie below is
    /// another matter, and nobody says it. Nil for every other track, and where nobody knows.
    static func war(_ state: RemoteState) -> Int? {
        if let master = state.mastered { return master.loudness >= warFrom ? whole(master.loudness) : nil }
        guard let down = down(state), (warFrom...loudest).contains(target + down) else { return nil }
        return whole(target + down)
    }

    /// How far the peaks of the playing track stand above its loudness, and above its loudest passage, in tenths of a decibel. Nil where
    /// that is not known.
    static func peaks(_ state: RemoteState) -> (overAll: Int, overPassage: Int?)? {
        guard let master = state.mastered, let peak = master.truePeak, peak > master.loudness else { return nil }
        return (tenths(peak - master.loudness), master.loudestPassage.map { tenths(peak - $0) })
    }

    /// The loudness of a dynamic master: 16 for -16 LUFS. Nil for every other track, and where nobody knows.
    static func dynamic(_ state: RemoteState) -> Int? {
        guard let master = state.mastered, war(state) == nil, let peaks = peaks(state), peaks.overAll >= dynamicFrom,
              peaks.overPassage ?? dynamicPassageFrom >= dynamicPassageFrom else { return nil }
        return whole(master.loudness)
    }

    private static func whole(_ loudness: Double) -> Int { Int((-loudness).rounded()) }

    /// How many of the playing track's bits reach the device, as in `14.3 of 16`. Nil where all of them do, and where it is not known: with
    /// no word from RateCue on the device or one that differs, and while Music's volume, which takes more off, is below 100%. A lossy track
    /// and one in Dolby Atmos have no bits of their own.
    static func bits(_ state: RemoteState) -> (kept: String, of: Int)? {
        let format = state.format
        guard let down = down(state), state.music.volume == 100, format.available, !format.lossy, !format.dolbyAtmos, let own = format.bitDepth,
              let device = state.device, device.match == .matches || device.match == .onPurpose, let bits = device.bitDepth else { return nil }
        let kept = tenths(Double(bits) - down / decibelsOfABit)
        return kept > 0 && kept < own * 10 ? (written(kept), own) : nil
    }

    /// The line under the format, seen without a tap: how the track was mastered, where that is to be called out, and the bits after it. Nil
    /// where there is neither.
    public static func callOut(_ state: RemoteState) -> String? {
        let bits = bits(state).map { "\($0.kept) of \($0.of) bits" }
        let master = war(state).map { "Loudness war: \u{2212}\($0) LUFS" } ?? dynamic(state).map { "Dynamic master: \u{2212}\($0) LUFS" }
        guard let master else { return bits.map { "\($0) get through" } }
        return master + (bits.map { " \u{B7} \($0)" } ?? "")
    }

    /// True where the line tells of a dynamic master, which is good news and not to look like a warning.
    public static func praises(_ state: RemoteState) -> Bool { dynamic(state) != nil }
}
