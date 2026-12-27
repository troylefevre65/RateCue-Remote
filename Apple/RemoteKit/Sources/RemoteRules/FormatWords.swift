// SPDX-License-Identifier: GPL-3.0-only

/// A format in words, in RateCue's form. The format of the playing track comes from the helper as
/// text already. This writes the two the helper gives as numbers, the next track's and the device's,
/// the way RateCue's own menu writes them. It works out no format.
public enum FormatWords {
    public static let dolbyAtmos = "Dolby Atmos"

    /// `44100` reads `44.1 kHz`, and `96000` reads `96 kHz`.
    public static func rate(_ hertz: Int) -> String {
        var thousandths = String(1_000 + hertz % 1_000).dropFirst()
        while thousandths.last == "0" { thousandths.removeLast() }
        return "\(hertz / 1_000)\(thousandths.isEmpty ? "" : ".\(thousandths)") kHz"
    }

    /// A rate with its depth when known: `96 kHz / 24-bit`, or `96 kHz` alone.
    public static func format(_ rateHz: Int, _ bitDepth: Int?) -> String {
        bitDepth.map { "\(rate(rateHz)) / \($0)-bit" } ?? rate(rateHz)
    }

    /// The words for what comes next, as RateCue's menu has them. What Music has buffered is given
    /// plainly. What Music has only queued is its first choice for the item and not necessarily what
    /// it will play, so it carries `≈`.
    public static func upNext(_ next: RemoteState.Upcoming) -> String? {
        guard let format = next.dolbyAtmos ? dolbyAtmos : next.rateHz.map({ format($0, next.bitDepth) }) else { return nil }
        return switch next.stage {
        case "prebuffered": "\(format) (buffered)"
        case "queued": "≈\(format) (queued)"
        default: format
        }
    }

    public static func device(_ device: RemoteState.Device) -> String { format(device.rateHz, device.bitDepth) }

    /// The same words with each format in them held together, by spaces and a hyphen that no line is broken at. It is for the screen
    /// alone: what is read out has the words as they came, since a voice may not know that hyphen.
    public static func unbroken(_ words: String) -> String { together(words, breaksAfterTheStroke: false) }

    /// The same for a narrow place, where a format may go on in a second line after its stroke, and nowhere else.
    public static func parted(_ words: String) -> String { together(words, breaksAfterTheStroke: true) }

    private static func together(_ words: String, breaksAfterTheStroke: Bool) -> String {
        var parts = words.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        /// The parts that have such a space after them.
        var held = Set<Int>()
        for at in parts.indices.dropLast() where parts[at + 1].hasPrefix("kHz") && parts[at].last.map({ $0.isASCII && $0.isNumber || $0 == "." }) == true {
            held.insert(at)
            // The depth that follows, or the word or the two in its place.
            guard parts[at + 1] == "kHz", at + 3 < parts.count, parts[at + 2] == "/", !parts[at + 3].isEmpty else { continue }
            held.insert(at + 1)
            if !breaksAfterTheStroke { held.insert(at + 2) }
            if parts[(at + 3)...].prefix(2).joined(separator: " ").hasPrefix(dolbyAtmos) {
                held.insert(at + 3)
            } else {
                parts[at + 3] = String(parts[at + 3].map { $0 == "-" ? "\u{2011}" : $0 })
            }
        }
        return parts.indices.map { at in parts[at] + (at == parts.count - 1 ? "" : held.contains(at) ? "\u{A0}" : " ") }.joined()
    }

    /// What stands after the format while Music turns the playing track down or up by itself: `↓58%`, or `↑129%`. Nil while it does
    /// not. `Says.level` has it in words.
    public static func level(_ state: RemoteState) -> String? { state.turnedTo.map { "\($0 < 100 ? "↓" : "↑")\($0)%" } }

    /// What VoiceOver says for the format: the format and how sure it is, as RateCue's menu bar item is
    /// read.
    public static func spoken(_ format: RemoteState.Format) -> String? {
        guard let text = format.text else { return nil }
        return format.certainty.map { "\(text). \($0)." } ?? "\(text)."
    }

    /// A position or a duration as minutes and seconds: `5:28`, or `1:02:07` past the hour.
    public static func time(_ seconds: Double) -> String {
        let whole = seconds.isFinite && seconds > 0 ? Int(min(seconds, 1e9)) : 0
        func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
        let (hours, minutes, rest) = (whole / 3_600, whole % 3_600 / 60, whole % 60)
        return hours > 0 ? "\(hours):\(two(minutes)):\(two(rest))" : "\(minutes):\(two(rest))"
    }

    /// The same as it is said: `5 minutes 28 seconds`, or `1 hour 2 minutes 7 seconds`. Digits with a colon between them are read
    /// out as a time of the day.
    public static func timeSaid(_ seconds: Double) -> String {
        let whole = seconds.isFinite && seconds > 0 ? Int(min(seconds, 1e9)) : 0
        let parts = [(whole / 3_600, "hour"), (whole % 3_600 / 60, "minute"), (whole % 60, "second")].filter { $0.0 > 0 }
        return (parts.isEmpty ? [(0, "second")] : parts).map { $0.0 == 1 ? "1 \($0.1)" : "\($0.0) \($0.1)s" }.joined(separator: " ")
    }

    /// The time left in a track, with a minus before it, or the track's length where it is not known how far the track is.
    /// The time gone and the time left are of whole seconds, so that the two on show add up to the length. Empty for a
    /// track with no length.
    public static func left(_ position: Double?, of duration: Double?) -> String {
        guard let duration, duration > 0 else { return "" }
        return position.map { "\u{2212}" + time(duration.rounded(.down) - max(0, $0).rounded(.down)) } ?? time(duration)
    }
}
