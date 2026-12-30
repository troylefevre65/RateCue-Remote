// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// Writes `Protocol/replay/ratecue-states.jsonl`: what a remote is told while RateCue runs against its made-up devices, with
/// what is so beside it. It runs only when it is given a file to read and one to write, as the folder's page says.
struct ReplayLinesTests {
    private static let asked = ProcessInfo.processInfo.environment

    @Test(.enabled(if: asked["REPLAY_IN"] != nil && asked["REPLAY_OUT"] != nil))
    func theLinesForTheRemotes() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-28T12:00:00Z"))
        let track = TrackInfo(title: "A track", artist: "Somebody", album: "An album", duration: 60, databaseID: 1)
        let music = NowPlaying(state: .playing, position: 3, track: track, volume: 100)
        var lines: [String] = [], seen = Set<String>()
        for line in try String(contentsOfFile: #require(Self.asked["REPLAY_IN"]), encoding: .utf8).split(separator: "\n") {
            let given = try #require(try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
            // What RateCue showed has the names of `menu-status`. The two fields it leaves out are of the program, not the format.
            var status = try #require(given["shown"] as? [String: Any])
            status["snapshotAt"] = "2026-12-28T12:00:00Z"
            status["processIdentifier"] = 1
            let rateCue = try RateCueStatus.parse(try JSONSerialization.data(withJSONObject: status))
            let state = StateBuilder.make(music: .success(music), rateCue: rateCue, now: now)
            let sent = Data(Messages.event("state", state.json).utf8)
            let event = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
            let isSo = try #require(given["isSo"] as? [String: Any])
            // A sweep has thousands of lines that say the same. One stays for each different thing that is shown.
            let key: [String: Any] = ["format": event["format"] ?? [:], "device": event["device"] ?? [:], "isSo": isSo]
            guard seen.insert(try Self.line(key)).inserted else { continue }
            lines.append(try Self.line(["name": given["name"] ?? "", "event": event, "isSo": isSo]))
        }
        try (lines.joined(separator: "\n") + "\n").write(toFile: #require(Self.asked["REPLAY_OUT"]), atomically: true, encoding: .utf8)
    }

    private static func line(_ object: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]), as: UTF8.self)
    }
}
