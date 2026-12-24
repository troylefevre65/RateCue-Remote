// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the helper's own commands print when asked with `--json`: one JSON object on a line, for a
/// program on the same Mac that shows the helper and manages it, as RateCue does. Without `--json`
/// the commands say the same to a person, in sentences that may change.
///
/// Every line carries `interface`. It is raised when a field leaves or changes its meaning, and not
/// when one is added, so a reader takes the fields it knows and passes over the rest.
public enum AtTheMac {
    public static let interface = 1

    /// `status --json`. `running` is nil for a helper that is not running: the count of handsets is
    /// then the one it kept when it last ran.
    public static func status(version: String, running: (processIdentifier: Int32, port: UInt16)?, handsets: Int) -> String {
        var fields: [String: Any] = ["version": version, "running": running != nil, "handsets": handsets]
        if let running {
            fields["processIdentifier"] = Int(running.processIdentifier)
            fields["port"] = Int(running.port)
        }
        return line(fields)
    }

    /// `handsets --json`, from the helper's reply to `handsets`.
    public static func handsets(_ list: [[String: Any]]) -> String {
        line(["handsets": list.map { kept($0, ["id", "name", "pairedAt", "connected"]) }])
    }

    /// The first line of `pair --json`, from the helper's reply to `pairingOpen`: what a handset
    /// reads or is typed, and for how long. There is no `link` when the Mac has no address on a home
    /// network. The certificate and the port are in the link and are not given again.
    public static func pairing(_ opened: [String: Any]) -> String {
        line(["pairing": kept(opened, ["code", "check", "seconds", "link"])])
    }

    /// The last line of `pair --json` when a handset paired.
    public static func paired(_ handset: [String: Any]) -> String {
        line(["paired": kept(handset, ["id", "name"])])
    }

    /// The last line of `pair --json` when the pairing ran out with no handset paired.
    public static var closed: String { line(["closed": true]) }

    /// `forget <id> --json`.
    public static func removed(_ id: String) -> String { line(["removed": id]) }

    /// `home --json`: whether Home is turned on at the Mac, where macOS's leave for Apple Music
    /// stands, and whether macOS is asking the person at the Mac now.
    public static func home(on: Bool, leave: String, asking: Bool) -> String {
        line(["home": ["on": on, "leave": leave, "asking": asking] as [String: Any]])
    }

    /// `setup --json`: how each thing the helper needs from macOS stands when the command ends.
    /// `music` is `allowed`, `refused`, `notRunning` or `notAnswering`. `home` is absent when Home
    /// was left alone. `ready` is true when nothing is left for the person at the Mac.
    public static func setup(music: String, window: Bool, home: (on: Bool, leave: String)?, ready: Bool) -> String {
        var fields: [String: Any] = ["music": music, "window": window, "ready": ready]
        if let home { fields["home"] = ["on": home.on, "leave": home.leave] as [String: Any] }
        return line(["setup": fields])
    }

    /// A command that failed, in the words a person would have been given.
    public static func problem(_ text: String) -> String { line(["error": text]) }

    static func line(_ fields: [String: Any]) -> String {
        Messages.text(fields.merging(["interface": interface]) { _, ours in ours })
    }

    private static func kept(_ fields: [String: Any], _ names: [String]) -> [String: Any] {
        fields.filter { names.contains($0.key) }
    }
}
