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
    /// then the one it kept when it last ran. `handsets` is nil where that list cannot be read. There is
    /// then no count, and `handsetsProblem` says so.
    /// `commit` is the commit the installed helper was built from, when its build says: every build
    /// of one version says the same version, and this tells them apart.
    public static func status(
        version: String, build: Int? = nil, commit: String? = nil, running: (processIdentifier: Int32, port: UInt16)?, handsets: Int?
    ) -> String {
        var fields: [String: Any] = ["version": version, "running": running != nil]
        if let handsets { fields["handsets"] = handsets } else { fields["handsetsProblem"] = handsetsUnread }
        if let build { fields["build"] = build }
        if let commit { fields["commit"] = commit }
        if let running {
            fields["processIdentifier"] = Int(running.processIdentifier)
            fields["port"] = Int(running.port)
        }
        return line(fields)
    }

    /// What `status` says of a list of remotes that is there and cannot be read.
    public static let handsetsUnread = "The list of remotes in the helper's folder cannot be read."

    /// `handsets --json`, from the helper's reply to `handsets`.
    public static func handsets(_ list: [[String: Any]]) -> String {
        line(["handsets": list.map { kept($0, ["id", "name", "pairedAt", "connected"]) }])
    }

    /// The first line of `pair --json`, from the helper's reply to `pairingOpen`: what a handset
    /// reads or is typed, and for how long. There is no `link` when the Mac has no address on a home
    /// network. The certificate and the port are in the link and are not given again. `digits` is what
    /// a person types, of which `code` is the first half.
    public static func pairing(_ opened: [String: Any]) -> String {
        line(["pairing": kept(opened, ["digits", "code", "check", "seconds", "link"])])
    }

    /// The last line of `pair --json` when a handset paired.
    public static func paired(_ handset: [String: Any]) -> String {
        line(["paired": kept(handset, ["id", "name"])])
    }

    /// The last line of `pair --json` when the pairing ended with no remote paired. `problem` has the reason
    /// where a remote had the code and could not be paired for all that.
    public static func closed(problem: String? = nil) -> String {
        line(problem.map { ["closed": true, "problem": $0] } ?? ["closed": true])
    }

    /// `forget <id> --json`.
    public static func removed(_ id: String) -> String { line(["removed": id]) }

    /// `home --json`: whether Home is turned on at the Mac, where macOS's leave for Apple Music
    /// stands, and whether macOS is asking the person at the Mac now.
    /// With `--check`, `apple` is there too: `known` is whether Apple knows the helper, asked of
    /// Apple afresh, and `says` has the words for it when it does not.
    public static func home(on: Bool, leave: String, asking: Bool, apple: (known: Bool, says: String?)? = nil) -> String {
        var fields: [String: Any] = ["on": on, "leave": leave, "asking": asking]
        if let apple {
            var answer: [String: Any] = ["known": apple.known]
            if let says = apple.says { answer["says"] = says }
            fields["apple"] = answer
        }
        return line(["home": fields])
    }

    /// What the setup says at its end to somebody at a terminal, in three steps that are told apart: that the helper is
    /// installed, whether a remote can be paired, and what a remote works without. Until Dec 28, 2026 it said "Something is
    /// left" for all of them alike, so that an install looked failed where Apple gave no Home, which is every Mac that day.
    /// QA's review found it. `upNext` and `home` are nil where they were left alone, and are then not spoken of.
    /// `handsetsProblem` is why the helper cannot say which remotes are paired. It opens no pairing then, so nobody is
    /// invited to one.
    public static func setupEnding(
        music: String, window: Bool, upNext: Bool? = nil, upNextSays: String? = nil,
        home: (on: Bool, leave: String, apple: Bool?, says: String?)?, handsetsProblem: String? = nil
    ) -> [String] {
        let lines = ["Installed: the helper is running."]
        var why: [String] = []
        switch music {
        case "allowed": break
        case "refused": why.append("macOS has not let the helper control Music.")
        case "notRunning": why.append("Music is not open, so macOS has not been asked about it.")
        default: why.append("Music has not answered.")
        }
        if let handsetsProblem { why.append(handsetsProblem) }
        guard why.isEmpty else {
            return lines + ["Not ready to pair yet: \(why.joined(separator: " ")) Run this again when that is done: ratecue-remote-helper setup"]
        }
        let pair = "Ready to pair: macOS lets the helper control Music. Pair a remote from RateCue's menu, or with: ratecue-remote-helper pair"
        var left: [String] = []
        if !window { left.append("Play Next: the helper does not have the access to Music's window.") }
        if upNext == false { left.append("Up Next: \(upNextSays ?? "Music does not tell the helper what it plays next.")") }
        if let home {
            if !(home.on && home.leave == "allowed") {
                left.append("Apple Music's Home: macOS has not let the helper use Apple Music.")
            } else if home.apple != true {
                left.append("Apple Music's Home: \(home.says ?? "Apple gave no Home.")")
            }
        }
        guard !left.isEmpty else {
            let looked = ["Play Next"] + (upNext == nil ? [] : ["Up Next"]) + (home == nil ? [] : ["Apple Music's Home"])
            let named = looked.count == 1 ? looked[0] : looked.dropLast().joined(separator: ", ") + " and " + looked[looked.count - 1]
            return lines + [pair, "\(named) \(looked.count == 1 ? "is" : "are") in order as well."]
        }
        return lines + [pair, "A remote works without \(left.count == 1 ? "this, which is" : "these, which are") not set up:"]
            + left.map { "  " + $0 } + ["Run this again when one is done: ratecue-remote-helper setup"]
    }

    /// `setup --json`: how each thing the helper needs from macOS stands when the command ends.
    /// `music` is `allowed`, `refused`, `notRunning` or `notAnswering`. `home` is absent when Home
    /// was left alone, or is turned off. `ready` is true when nothing is left for the person at the Mac.
    /// `apple` under `home` is whether Apple gave Home when the setup asked for it once, which it
    /// does when Home is on and macOS lets the helper use Apple Music. `says` has the helper's
    /// words when Apple gave none. `handsets` is how many are paired and how many are connected
    /// now: the setup does not look at whether a remote on the network reaches the helper, and a
    /// connected one is what shows it. It is nil where the helper cannot say, and `handsetsProblem` is there
    /// for it, as in `status`: no pairing can be opened then, and `canPair` and `ready` are false. `ready` is false
    /// too while Apple knows the helper and gives no Home, which has its reason in the account or at the Mac. That Apple does not know
    /// the helper is nothing left for anybody there. `canPair` is true where macOS lets the helper control Music, whatever
    /// else is left: a remote works then.
    /// `upNext` is true when Music tells the helper what it plays next, and is absent when that was
    /// left alone.
    public static func setup(
        music: String, window: Bool, upNext: Bool? = nil, home: (on: Bool, leave: String, apple: Bool?, says: String?)?,
        handsets: (paired: Int, connected: Int)?, handsetsProblem: String? = nil, ready: Bool
    ) -> String {
        // `canPair` says that a remote works, whatever else is left: Play Next, Up Next and Home are what it works without.
        var fields: [String: Any] = [
            "music": music, "window": window, "ready": ready && handsets != nil, "canPair": music == "allowed" && handsets != nil
        ]
        if let handsets {
            fields["handsets"] = ["paired": handsets.paired, "connected": handsets.connected]
        } else {
            fields["handsetsProblem"] = handsetsProblem ?? handsetsUnread
        }
        if let upNext { fields["upNext"] = upNext }
        if let home {
            var said: [String: Any] = ["on": home.on, "leave": home.leave]
            if let apple = home.apple { said["apple"] = apple }
            if let says = home.says { said["says"] = says }
            fields["home"] = said
        }
        return line(["setup": fields])
    }

    /// `updates --json`: whether the check for updates is turned on at the Mac, and what it found:
    /// the helper's reply to `updates`, with `helper`, `app` and `lookedAt`. `says` has the helper's
    /// words when the releases could not be looked at, and nothing was found then.
    public static func updates(on: Bool, found: [String: Any]?, says: String? = nil) -> String {
        var fields: [String: Any] = found.map { kept($0, ["helper", "app", "lookedAt"]) } ?? [:]
        fields["on"] = on
        if let says { fields["says"] = says }
        return line(["updates": fields])
    }

    /// `up-next --json`: whether Music tells the helper what it plays next, and how many tracks it
    /// named when it does. `says` has the helper's words when it does not. No track is named here.
    public static func upNext(tracks: Int?, says: String? = nil) -> String {
        var fields: [String: Any] = ["available": tracks != nil]
        if let tracks { fields["tracks"] = tracks }
        if let says { fields["says"] = says }
        return line(["upNext": fields])
    }

    /// The line `up-next --pair --json` and `setup --json` print when a pairing with Music opens,
    /// from the helper's reply to `musicPairing`: the passcode somebody types in Music, the name
    /// Music lists the helper under, for how long, and `how`, the words for whoever types it: what
    /// to do in Music, and what not. A program that shows the passcode shows them with it.
    public static func musicPairing(_ opened: [String: Any]) -> String {
        line(["musicPairing": kept(opened, ["passcode", "name", "seconds", "how"])])
    }

    /// `stations --json`: the stations kept at the Mac for the remotes, in the order the remotes
    /// show them. `number` is what `stations --remove` takes, and `id` Apple Music's name for the
    /// station. The name of a listener's own station stands for that listener.
    public static func stations(_ kept: KeptStations) -> String {
        line(["stations": kept.stations.enumerated().map { place, station in
            ["number": place + 1, "title": station.title, "id": station.id] as [String: Any]
        }])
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
