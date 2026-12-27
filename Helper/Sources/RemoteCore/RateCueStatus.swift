// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The part of RateCue's status that the remote shows. It is read from the snapshot RateCue's menu
/// app writes, `menu-status.json`, and nothing here works out a format of its own.
public struct RateCueStatus: Codable, Equatable, Sendable {
    public let snapshotAt: Date
    public let processIdentifier: Int32
    public let playbackState: String?
    public let rateHz: Int?
    public let bitDepth: Int?
    public let lossy: Bool
    public let dolbyAtmos: Bool
    /// RateCue's `certaintyLevel`, such as `decoderConfirmed`.
    public let level: String?
    /// RateCue's `certainty`, in its own words.
    public let certainty: String?
    public let deviceRateHz: Int?
    public let deviceBitDepth: Int?
    /// Whether the device is as the track wants it, by RateCue's own word: `matches`, `differs`, or
    /// `onPurpose` where RateCue holds it otherwise with a reason. Nil when RateCue does not say, as
    /// with an estimate or with nothing playing, and in every release up to 0.11.0.
    public let deviceMatch: String?
    /// The sentence that RateCue's menu has for it. Nil without the word.
    public let deviceMatchText: String?
    public let musicVolume: Int?
    /// The level that Music's Sound Check gives the track, in percent as `musicVolume` is: 58 where
    /// every sample is multiplied by 0.58, 129 where a quiet track is turned up. RateCue reads it in
    /// Music's log. Nil when it has none, as in every release up to 0.10.2.
    public let soundCheckLevel: Int?
    /// How the track that plays was mastered. Nil when RateCue has no measure of it, as in every release up
    /// to 0.11.3.
    public let master: Master?
    /// What Music has prepared to play next, when RateCue has it.
    public let next: Upcoming?
    /// True while RateCue is set to change the device's format itself.
    public let switchesDevice: Bool
    /// Other programs RateCue found switching the device's rate.
    public let otherRateSwitchers: [String]
    /// False when RateCue reads Music's records through its log helper and the helper is not running.
    public let logHelperRunning: Bool
    /// When Music paused by itself, because it could not play the track it went to, for as long as it
    /// stands there. RateCue has it from Music's log, in whole seconds. Nil otherwise, and in every release
    /// up to 0.11.2.
    public let pausedForErrorAt: Date?

    /// How loud a track is as it left its mastering, before Music's own level: `soundCheckLevel` is not in
    /// these numbers. Music measures them over the whole track, and RateCue reads them in Music's log.
    public struct Master: Codable, Equatable, Sendable {
        /// Of the whole track, in LUFS, in Music's steps of a quarter.
        public let loudness: Double
        /// Of its loudest three seconds, in LUFS. Nil when Music gave none.
        public let loudestPassage: Double?
        /// Its highest peak, between the samples too, in decibels against full scale: above 0 it is over it.
        /// It need not lie in the loudest three seconds. Nil when Music gave none.
        public let truePeak: Double?

        public init(loudness: Double, loudestPassage: Double? = nil, truePeak: Double? = nil) {
            self.loudness = loudness
            self.loudestPassage = loudestPassage
            self.truePeak = truePeak
        }
    }

    public struct Upcoming: Codable, Equatable, Sendable {
        public let stage: String
        /// Nil for a Dolby Atmos item, for which RateCue's snapshot gives the stage alone.
        public let rateHz: Int?
        public let bitDepth: Int?
        public let dolbyAtmos: Bool
    }

    /// True for the two levels RateCue shows as confirmed, in green.
    public var confirmed: Bool { level == "verified" || level == "decoderConfirmed" }

    /// A snapshot older than this is not shown, as RateCue's own `menu-status` command refuses it.
    public static let longestAge = 5.0

    public func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(snapshotAt)
        return age >= -1 && age <= Self.longestAge
    }

    /// The format in RateCue's form, such as `96 kHz / 24-bit`, with `≈` before an estimate.
    /// Nil when RateCue has no rate.
    public var text: String? {
        guard let rateHz else { return nil }
        let kilohertz = Double(rateHz) / 1_000
        let rate = kilohertz == kilohertz.rounded() ? String(Int(kilohertz)) : String(kilohertz)
        let depth = dolbyAtmos ? "Dolby Atmos" : lossy ? "lossy" : bitDepth.map { "\($0)-bit" } ?? "—"
        return (confirmed ? "" : "≈") + "\(rate) kHz / \(depth)"
    }

    public enum Failure: Error, Equatable {
        case notASnapshot
        /// A snapshot of a schema older than the one this was written against.
        case unsupportedSchema(Int)
    }

    /// Reads a snapshot. Fields this build does not know are ignored, and a field RateCue left out
    /// stays nil.
    public static func parse(_ data: Data) throws -> RateCueStatus {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let schema = root["schemaVersion"] as? Int,
              let stamp = root["snapshotAt"] as? String, let snapshotAt = date(stamp),
              let pid = root["processIdentifier"] as? Int else { throw Failure.notASnapshot }
        guard schema >= 2 else { throw Failure.unsupportedSchema(schema) }
        return RateCueStatus(
            snapshotAt: snapshotAt, processIdentifier: Int32(truncatingIfNeeded: pid),
            playbackState: root["playbackState"] as? String,
            rateHz: root["displayRateHz"] as? Int, bitDepth: root["displayBitDepth"] as? Int,
            lossy: root["displayLossy"] as? Bool ?? false, dolbyAtmos: root["displayDolbyAtmos"] as? Bool ?? false,
            level: root["certaintyLevel"] as? String, certainty: root["certainty"] as? String,
            deviceRateHz: root["deviceRateHz"] as? Int, deviceBitDepth: root["deviceBitDepth"] as? Int,
            deviceMatch: root["deviceMatch"] as? String,
            deviceMatchText: root["deviceMatch"] is String ? root["deviceMatchText"] as? String : nil,
            musicVolume: root["musicVolume"] as? Int, soundCheckLevel: root["soundCheckLevel"] as? Int, master: master(root), next: upcoming(root),
            switchesDevice: root["switchesDevice"] as? Bool ?? false,
            otherRateSwitchers: root["otherRateSwitchers"] as? [String] ?? [],
            logHelperRunning: root["logHelper"] as? String != "notRunning",
            pausedForErrorAt: (root["pausedForErrorAt"] as? String).flatMap(date)
        )
    }

    /// RateCue's three numbers of the master. The peak and the loudest passage are measured against the
    /// loudness of the whole, so without that there is none.
    private static func master(_ root: [String: Any]) -> Master? {
        guard let loudness = root["masterLoudness"] as? Double else { return nil }
        return Master(loudness: loudness, loudestPassage: root["masterLoudestPassage"] as? Double, truePeak: root["masterTruePeak"] as? Double)
    }

    /// RateCue's `upcoming`, or its `upcomingDolbyAtmos` when the next item is a Dolby Atmos stream.
    private static func upcoming(_ root: [String: Any]) -> Upcoming? {
        if let item = root["upcoming"] as? [String: Any], let stage = item["stage"] as? String,
           let rateHz = item["rateHz"] as? Int {
            return Upcoming(stage: stage, rateHz: rateHz, bitDepth: item["bitDepth"] as? Int, dolbyAtmos: false)
        }
        if let stage = root["upcomingDolbyAtmos"] as? String {
            return Upcoming(stage: stage, rateHz: nil, bitDepth: nil, dolbyAtmos: true)
        }
        return nil
    }

    private static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }
}
