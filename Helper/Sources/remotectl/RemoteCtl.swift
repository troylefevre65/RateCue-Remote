// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `remotectl`: the command-line client of the helper. It does what a handset can, over the same
/// protocol. Under `direct` and `trial` it still talks to Music itself, as it did in milestone M1.
@main
enum RemoteCtl {
    static let usage = """
        remotectl: a command-line remote for Apple Music, through the helper

        Usage: remotectl <command>

        Through the helper, which must be running on this Mac (ratecue-remote-helper run):
          state                              What is playing, the format RateCue shows, and the notices.
          watch [<seconds>]                  Print each event the helper sends, for 60 seconds or as given.
          play | pause | playpause | next | back | previous
                                             Send Music the one command.
          seek <seconds>                     Move within the track.
          search <text> [--albums] [--library] [--limit <n>]
                                             Search Apple Music's catalog, or the library.
          album <album id>                   List a catalog album's tracks.
          playlists                          List the listener's own playlists.
          choose <album id> [<track id>]     Play a catalog album, or one track of it.
          choose-library <id>                Play a library track by the id a library search gave.
          choose-playlist <id>               Play one of the listener's playlists.
          artwork <file.jpg> [--size <n>]    Save the current track's picture.
          volume <percent>                   Set Music's volume. Only 100 is accepted.
          raw <json>                         Send any request as written, and print the answer.

        Without the helper:
          direct <now|search|album|play|pause|stop|next|back|counts> ...
                                             Talk to Music itself, as in milestone M1.
          trial prepare <queries.json> <plan.json>
          trial run <plan.json> <record.json> [--listen <seconds>] [--settle <seconds>]
                                             The M1 trials: play every item of a plan for a moment
                                             and record what Music did.

        `choose`, the transport commands, `direct play` and `trial run` make Music play.
        `--country <cc>` sets the store for `direct` and `trial`, `us` by default.
        """

    static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        do {
            let country = try option("--country", in: &arguments) ?? "us"
            guard let command = arguments.first else {
                print(usage)
                return
            }
            arguments.removeFirst()
            switch command {
            case "--help", "-h", "help": print(usage)
            case "direct": try Direct.command(&arguments, country: country)
            case "trial": try Trial.command(&arguments, country: country)
            default: try throughHelper(command, &arguments)
            }
        } catch {
            FileHandle.standardError.write(Data("remotectl: \(error)\n".utf8))
            exit(1)
        }
    }

    // MARK: Through the helper

    static func throughHelper(_ command: String, _ arguments: inout [String]) throws {
        let request: [String: Any]
        var afterReply: (([String: Any], RemoteClient) throws -> Void)?
        switch command {
        case "state": request = ["type": "state"]
        case "watch": request = ["type": "state"]
        case "play", "pause", "playpause", "next", "back", "previous":
            request = ["type": "transport", "action": command]
        case "seek":
            guard let position = arguments.first.flatMap(Double.init) else { throw Problem("seek needs a number of seconds.") }
            request = ["type": "transport", "action": "seek", "position": position]
        case "search":
            let albums = flag("--albums", in: &arguments)
            let library = flag("--library", in: &arguments)
            let limit = try option("--limit", in: &arguments).flatMap(Int.init) ?? 10
            request = [
                "type": "search", "text": arguments.joined(separator: " "), "scope": library ? "library" : "catalog",
                "kind": albums ? "albums" : "songs", "limit": limit
            ]
        case "album":
            guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("album needs an album id.") }
            request = ["type": "album", "album": ["source": "catalog", "albumId": albumID]]
        case "playlists": request = ["type": "playlists"]
        case "choose":
            guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("choose needs an album id.") }
            var item: [String: Any] = ["source": "catalog", "albumId": albumID]
            if let trackID = arguments.dropFirst().first.flatMap(Int.init) { item["trackId"] = trackID }
            request = ["type": "play", "item": item]
            afterReply = followPlay
        case "choose-library":
            guard let id = arguments.first else { throw Problem("choose-library needs an id.") }
            request = ["type": "play", "item": ["source": "library", "libraryId": id]]
            afterReply = followPlay
        case "choose-playlist":
            guard let id = arguments.first else { throw Problem("choose-playlist needs an id.") }
            request = ["type": "play", "item": ["source": "playlist", "playlistId": id]]
            afterReply = followPlay
        case "artwork":
            let size = try option("--size", in: &arguments).flatMap(Int.init) ?? 600
            guard let path = arguments.first else { throw Problem("artwork needs a file to write.") }
            request = ["type": "artwork", "ref": "", "size": size]
            afterReply = { _, _ in }
            try saveArtwork(to: path, size: size)
            return
        case "volume":
            guard let percent = arguments.first.flatMap(Int.init) else { throw Problem("volume needs a percent.") }
            request = ["type": "musicVolume", "percent": percent]
        case "raw":
            guard let text = arguments.first, let fields = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any] else {
                throw Problem("raw needs a JSON object.")
            }
            request = fields
        default: throw Problem("Unknown command \"\(command)\". Run remotectl --help.")
        }

        let client = try connect()
        defer { client.close() }
        let reply = try client.request(request, onEvent: { printEvent($0) })
        if command == "watch" {
            printJSON(reply["state"] ?? reply)
            let seconds = arguments.first.flatMap(Double.init) ?? 60
            let until = Date().addingTimeInterval(seconds)
            while Date() < until, let event = client.nextEvent(timeout: until.timeIntervalSinceNow) { printEvent(event) }
            return
        }
        printReply(command, reply)
        try afterReply?(reply, client)
    }

    static func connect() throws -> RemoteClient {
        guard let file = try? HelperFile.read() else {
            throw Problem("No helper is running on this Mac. Start one with: ratecue-remote-helper run")
        }
        let client = RemoteClient(port: file.port)
        do {
            try client.hello(token: file.token)
        } catch {
            client.close()
            throw Problem("The helper at port \(file.port) did not accept this client: \(error)")
        }
        return client
    }

    /// After a `play` request is accepted: print each stage until the sequence ends.
    static func followPlay(_ reply: [String: Any], _ client: RemoteClient) throws {
        let until = Date().addingTimeInterval(90)
        while let event = client.nextEvent(timeout: until.timeIntervalSinceNow) {
            printEvent(event)
            if event["type"] as? String == "play", let stage = event["stage"] as? String, stage == "playing" || stage == "failed" {
                if stage == "failed" { exit(2) }
                return
            }
        }
        throw Problem("The helper sent no end to the play sequence within 90 seconds.")
    }

    static func saveArtwork(to path: String, size: Int) throws {
        let client = try connect()
        defer { client.close() }
        let state = try client.request(["type": "state"])["state"] as? [String: Any]
        guard let ref = (state?["track"] as? [String: Any])?["artwork"] as? String else {
            throw Problem("Music has no current track.")
        }
        let reply = try client.request(["type": "artwork", "ref": ref, "size": size])
        guard let encoded = reply["data"] as? String, let data = Data(base64Encoded: encoded) else {
            throw Problem("The helper sent no picture.")
        }
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        print("\(data.count) bytes of \(reply["mime"] as? String ?? "?") written to \(path)")
    }

    // MARK: Printing

    static func printReply(_ command: String, _ reply: [String: Any]) {
        if let results = (reply["results"] ?? reply["playlists"]) as? [[String: Any]] {
            for result in results { print(line(for: result)) }
            print("\(results.count) found.")
        } else if let album = reply["album"] as? [String: Any] {
            print("\(album["title"] ?? "") | \(album["artist"] ?? "")")
            for track in album["tracks"] as? [[String: Any]] ?? [] { print("  " + line(for: track)) }
        } else if let state = reply["state"] {
            printJSON(state)
        } else {
            var rest = reply
            rest["id"] = nil
            printJSON(rest)
        }
    }

    static func line(for result: [String: Any]) -> String {
        let item = result["item"] as? [String: Any] ?? [:]
        let id: String
        switch item["source"] as? String {
        case "catalog": id = "album \(item["albumId"] ?? "?")" + (item["trackId"].map { " track \($0)" } ?? "")
        case "library": id = "library \(item["libraryId"] ?? "?")"
        case "playlist": id = "playlist \(item["playlistId"] ?? "?")"
        default: id = "?"
        }
        var parts = ["\(result["title"] ?? "")"]
        if let artist = result["artist"] as? String, !artist.isEmpty { parts.append(artist) }
        if let album = result["album"] as? String { parts.append(album) }
        if let number = result["trackNumber"] { parts.append("no. \(number)") }
        if let count = result["trackCount"] { parts.append("\(count) tracks") }
        if result["streamable"] as? Bool == false { parts.append("cannot be streamed") }
        return "\(id)  " + parts.joined(separator: " | ")
    }

    static func printEvent(_ event: [String: Any]) {
        switch event["type"] as? String {
        case "play":
            var text = "play: \(event["stage"] ?? "?")"
            if let track = event["track"], let of = event["of"] { text += " to track \(track) of \(of)" }
            if let message = event["message"] { text += ": \(message) (\(event["reason"] ?? "?"))" }
            print(text)
        case "state":
            let track = event["track"] as? [String: Any]
            let music = event["music"] as? [String: Any]
            let format = event["format"] as? [String: Any]
            let title = track.map { "\($0["title"] ?? "") | \($0["album"] ?? "")" } ?? "no current track"
            let position = (track?["position"] as? Double).map { String(format: " at %.1f s", $0) } ?? ""
            let notices = (event["notices"] as? [String] ?? []).joined(separator: ", ")
            print("state: \(music?["player"] ?? "?") | \(title)\(position) | format \(format?["text"] ?? "none") (\(format?["level"] ?? "none"))" + (notices.isEmpty ? "" : " | \(notices)"))
        default:
            print(Messages.text(event))
        }
    }

    static func printJSON(_ value: Any) {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else {
            print(value)
            return
        }
        print(String(decoding: data, as: UTF8.self))
    }

    // MARK: Arguments

    struct Problem: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    /// Removes `name <value>` from the arguments and returns the value.
    static func option(_ name: String, in arguments: inout [String]) throws -> String? {
        guard let index = arguments.firstIndex(of: name) else { return nil }
        guard index + 1 < arguments.count else { throw Problem("\(name) needs a value.") }
        let value = arguments[index + 1]
        arguments.removeSubrange(index...(index + 1))
        return value
    }

    /// Removes `name` from the arguments and says whether it was there.
    static func flag(_ name: String, in arguments: inout [String]) -> Bool {
        guard let index = arguments.firstIndex(of: name) else { return false }
        arguments.remove(at: index)
        return true
    }
}
