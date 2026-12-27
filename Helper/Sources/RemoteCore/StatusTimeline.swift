// SPDX-License-Identifier: GPL-3.0-only
import Foundation

extension RateCueStatus {
    /// The device's format in RateCue's form, such as `96 kHz / 24-bit`. Nil when RateCue has no
    /// device chosen.
    public var deviceText: String? {
        guard let deviceRateHz else { return nil }
        let kilohertz = Double(deviceRateHz) / 1_000
        let rate = kilohertz == kilohertz.rounded() ? String(Int(kilohertz)) : String(kilohertz)
        return "\(rate) kHz / " + (deviceBitDepth.map { "\($0)-bit" } ?? "—")
    }

    /// Whether the device is as the track wants it. RateCue's own word goes first, and a device that
    /// it holds otherwise on purpose is no mismatch.
    ///
    /// A RateCue up to 0.11.0 gives no word, and then the two formats are compared: the same rate,
    /// and the same bit depth where RateCue gives one for both. Nil when RateCue has no rate for the
    /// track or no device chosen, and for a Dolby Atmos item, which has no format of the device's kind.
    public var deviceMatchesTrack: Bool? {
        switch deviceMatch {
        case "matches", "onPurpose": return true
        case "differs": return false
        default: break
        }
        guard let rateHz, let deviceRateHz, !dolbyAtmos else { return nil }
        guard rateHz == deviceRateHz else { return false }
        guard !lossy, let bitDepth, let deviceBitDepth else { return true }
        return bitDepth == deviceBitDepth
    }
}

/// What RateCue's status showed while a trial played one item, kept as the changes in it.
///
/// RateCue rewrites its status when something changes, and every two seconds or so besides. So a
/// change is seen here up to that long after it happened, and one undone within that time may not
/// be seen at all. RateCue's own session log is the record of each write to the device.
public struct StatusTimeline: Codable, Equatable, Sendable {
    public struct Reading: Codable, Equatable, Sendable {
        /// Seconds since the item's first command.
        public var at: Double
        /// False when the status could not be trusted: RateCue not running, or its file stale.
        public var available: Bool
        /// RateCue's `playbackState`.
        public var playback: String?
        /// The track's format in RateCue's form, with `≈` before an estimate. Nil when it has none.
        public var format: String?
        /// RateCue's `certaintyLevel`.
        public var level: String?
        /// The device's format in the same form. Nil when RateCue has no device chosen.
        public var device: String?
        /// RateCue's own line about its switcher, as it stood.
        public var switcher: String?

        func shows(theSameAs other: Reading) -> Bool {
            available == other.available && playback == other.playback && format == other.format
                && level == other.level && device == other.device && switcher == other.switcher
        }
    }

    public private(set) var readings: [Reading] = []

    public init() {}

    /// Keeps what the status shows now, when it differs from the last reading kept. `status` is nil
    /// when RateCue's status is not to be trusted, and `switcher` is its `midiSetupStatus`.
    public mutating func note(_ status: RateCueStatus?, switcher: String? = nil, at seconds: Double) {
        let reading = Reading(
            at: (seconds * 100).rounded() / 100, available: status != nil, playback: status?.playbackState,
            format: status?.text, level: status?.level, device: status?.deviceText,
            switcher: status == nil ? nil : switcher
        )
        if let last = readings.last, last.shows(theSameAs: reading) { return }
        readings.append(reading)
    }

    /// The device's formats in the order they were seen, each once for as long as it stood.
    public var deviceFormats: [String] { runs(of: \.device) }

    /// The track's formats in the order RateCue showed them. A track that began in one stream and
    /// went on in another has two.
    public var trackFormats: [String] { runs(of: \.format) }

    /// How many times the device's format was seen to change.
    public var deviceChanges: Int { max(0, deviceFormats.count - 1) }

    /// When the device's format was last seen to change, in seconds since the item's first command.
    /// Nil when it was not seen to change.
    public var lastDeviceChangeAt: Double? {
        var last: String?
        var at: Double?
        for reading in readings {
            guard let device = reading.device else { continue }
            if let last, last != device { at = reading.at }
            last = device
        }
        return at
    }

    /// The values of one field in order, leaving out the readings that have none and counting a
    /// value once for as long as it stood.
    private func runs(of field: KeyPath<Reading, String?>) -> [String] {
        var out: [String] = []
        for reading in readings {
            guard let value = reading[keyPath: field], out.last != value else { continue }
            out.append(value)
        }
        return out
    }
}
