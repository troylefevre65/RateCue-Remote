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
    public let musicVolume: Int?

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
            musicVolume: root["musicVolume"] as? Int
        )
    }

    private static func date(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }
}
