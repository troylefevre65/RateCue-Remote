// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `remotectl`: the command-line client. In milestone M1 it talks to Music directly, with no
/// helper process and no network listener, to find out what Music will do.
@main
enum RemoteCtl {
    static let usage = """
        remotectl: control Apple Music and try out the play sequence (milestone M1)

        Usage: remotectl <command>

          now                               What Music is playing, and the format RateCue shows.
          search <text> [--limit <n>]       Search Apple Music's catalog for songs.
          album <album id>                  List an album's tracks in playing order.
          play <album id> [<track id>] [--settle <seconds>]
                                            Make Music play the album, or one track of it.
          pause | stop | next | back        Send Music the one command.
          counts                            Count the library's tracks, streams and playlists.
          trial prepare <queries.json> <plan.json>
                                            Look up each query and write what a trial will play.
          trial run <plan.json> <record.json> [--listen <seconds>] [--settle <seconds>]
                                            Play every item of the plan for a moment, record what
                                            Music did, and leave Music stopped.

        Every command but `search`, `album` and `trial prepare` needs Music running and macOS's
        consent to control it. `play` and `trial run` make sound. `--country <cc>` sets the store,
        `us` by default.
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
            case "now": try now()
            case "search": try search(&arguments, country: country)
            case "album": try album(arguments, country: country)
            case "play": try play(&arguments, country: country)
            case "pause": try MusicApp().pause()
            case "stop": try MusicApp().stop()
            case "next": try MusicApp().nextTrack()
            case "back": try MusicApp().backTrack()
            case "counts": try counts()
            case "trial": try Trial.command(&arguments, country: country)
            default: throw Problem("Unknown command \"\(command)\". Run remotectl --help.")
            }
        } catch {
            FileHandle.standardError.write(Data("remotectl: \(error)\n".utf8))
            exit(1)
        }
    }

    // MARK: Commands

    static func now() throws {
        let playing = try MusicApp().nowPlaying()
        if let track = playing.track {
            let position = playing.position.map { String(format: "%.1f s", $0) } ?? "no position"
            print("\(playing.state.rawValue): \(track.title) | \(track.artist) | \(track.album) | \(position)")
        } else {
            print("\(playing.state.rawValue): no current track")
        }
        print("RateCue: " + formatLine(RateCueStatusReader().read()))
    }

    static func search(_ arguments: inout [String], country: String) throws {
        let limit = try option("--limit", in: &arguments).flatMap(Int.init) ?? 10
        let text = arguments.joined(separator: " ")
        guard !text.isEmpty else { throw Problem("search needs some text.") }
        for track in try SearchService(country: country).songs(matching: text, limit: limit) {
            let mark = track.streamable ? " " : "✗"
            print("\(mark) album \(track.albumID) track \(track.trackID)  \(track.title) | \(track.artist) | \(track.album) | no. \(track.trackNumber)")
        }
    }

    static func album(_ arguments: [String], country: String) throws {
        guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("album needs an album id.") }
        let album = try SearchService(country: country).album(albumID)
        print("\(album.title) | \(album.artist) | \(album.tracks.count) tracks")
        for track in album.tracks {
            print("  disc \(track.discNumber) no. \(track.trackNumber)  track \(track.trackID)  \(track.title)\(track.streamable ? "" : "  (cannot be streamed)")")
        }
    }

    static func play(_ arguments: inout [String], country: String) throws {
        var settings = PlaySettings()
        if let settle = try option("--settle", in: &arguments).flatMap(Double.init) { settings.linkSettle = settle }
        guard let albumID = arguments.first.flatMap(Int.init) else { throw Problem("play needs an album id.") }
        let trackID = arguments.dropFirst().first.flatMap(Int.init)
        let album = try SearchService(country: country).album(albumID)
        let request = try Self.request(album: album, trackID: trackID, country: country)
        let outcome = try PlaySequence(settings: settings).run(request, music: MusicApp(), pacing: RealPacing()) { stage in
            print("  \(describe(stage))")
        }
        print(summary(of: outcome))
    }

    static func counts() throws {
        let counts = try MusicApp().libraryCounts()
        print("tracks \(counts.tracks), streams \(counts.streams), playlists \(counts.playlists)")
    }

    // MARK: Shared pieces

    /// The request for an album from its top, or for one of its tracks.
    static func request(album: CatalogAlbum, trackID: Int?, country: String) throws -> PlayRequest {
        guard let link = MusicLink.album(album.albumID, track: trackID, country: country) else {
            throw Problem("No link could be made for album \(album.albumID).")
        }
        guard let trackID else { return PlayRequest(link: link, album: album.title, title: album.tracks.first?.title) }
        guard let position = album.position(ofTrack: trackID) else {
            throw Problem("Track \(trackID) is not on album \(album.albumID).")
        }
        return PlayRequest(link: link, album: album.title, title: album.tracks[position].title, skips: position)
    }

    static func describe(_ stage: PlayStage) -> String {
        switch stage {
        case .opening: "opening the album"
        case .starting: "starting"
        case let .skipping(track, of): "skipping to track \(track) of \(of)"
        case .playing: "playing"
        case let .failed(failure): "failed: \(failure.rawValue)"
        }
    }

    static func summary(of outcome: PlayOutcome) -> String {
        let left = outcome.leftOn.map { "\($0.title) | \($0.album)" } ?? "nothing"
        let sound = outcome.secondsToSound.map { String(format: "sound after %.2f s", $0) } ?? "no sound seen"
        return (outcome.played ? "Played" : "Not played (\(outcome.failure?.rawValue ?? "unknown"))")
            + ": \(left); \(sound); \(outcome.skipsSent) skips"
            + (outcome.skipsRepeated > 0 ? ", \(outcome.skipsRepeated) sent twice" : "")
            + (outcome.linkRetried ? "; link handed over twice" : "")
            + (outcome.heardOnTheWay > 0 ? String(format: "; %.2f s of a skipped track heard", outcome.heardOnTheWay) : "")
            + String(format: "; %.2f s in all", outcome.secondsTotal)
    }

    static func formatLine(_ status: RateCueStatus?) -> String {
        guard let status else { return "not running, or its status is stale" }
        return (status.text ?? "no format") + " (\(status.level ?? "no level"))"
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
