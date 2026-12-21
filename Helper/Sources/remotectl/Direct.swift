// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// `remotectl direct`: Music itself, with no helper between, as in milestone M1. The trials and a
/// look at what Music does on a new Mac use these.
enum Direct {
    static func command(_ arguments: inout [String], country: String) throws {
        guard let command = arguments.first else { throw RemoteCtl.Problem("direct needs a command. Run remotectl --help.") }
        arguments.removeFirst()
        switch command {
        case "now": try now()
        case "search": try search(&arguments, country: country)
        case "album": try album(arguments, country: country)
        case "play": try play(&arguments, country: country)
        case "pause": try MusicApp().pause()
        case "stop": try MusicApp().stop()
        case "next": try MusicApp().nextTrack()
        case "back": try MusicApp().backTrack()
        case "counts":
            let counts = try MusicApp().libraryCounts()
            print("tracks \(counts.tracks), streams \(counts.streams), playlists \(counts.playlists)")
        default: throw RemoteCtl.Problem("Unknown command \"direct \(command)\". Run remotectl --help.")
        }
    }

    static func now() throws {
        let playing = try MusicApp().nowPlaying()
        if let track = playing.track {
            let position = playing.position.map { String(format: "%.1f s", $0) } ?? "no position"
            print("\(playing.state.rawValue): \(track.title) | \(track.artist) | \(track.album) | \(position)")
        } else {
            print("\(playing.state.rawValue): no current track")
        }
        print("Music's volume: \(playing.volume.map(String.init) ?? "not read")")
        print("RateCue: " + formatLine(RateCueStatusReader().read()))
    }

    static func search(_ arguments: inout [String], country: String) throws {
        let limit = try RemoteCtl.option("--limit", in: &arguments).flatMap(Int.init) ?? 10
        let text = arguments.joined(separator: " ")
        guard !text.isEmpty else { throw RemoteCtl.Problem("search needs some text.") }
        for track in try SearchService(country: country).songs(matching: text, limit: limit) {
            let mark = track.streamable ? " " : "✗"
            print("\(mark) album \(track.albumID) track \(track.trackID)  \(track.title) | \(track.artist) | \(track.album) | no. \(track.trackNumber)")
        }
    }

    static func album(_ arguments: [String], country: String) throws {
        guard let albumID = arguments.first.flatMap(Int.init) else { throw RemoteCtl.Problem("album needs an album id.") }
        let album = try SearchService(country: country).album(albumID)
        print("\(album.title) | \(album.artist) | \(album.tracks.count) tracks")
        for track in album.tracks {
            print("  disc \(track.discNumber) no. \(track.trackNumber)  track \(track.trackID)  \(track.title)\(track.streamable ? "" : "  (cannot be streamed)")")
        }
    }

    static func play(_ arguments: inout [String], country: String) throws {
        var settings = PlaySettings()
        if let settle = try RemoteCtl.option("--settle", in: &arguments).flatMap(Double.init) { settings.linkSettle = settle }
        guard let albumID = arguments.first.flatMap(Int.init) else { throw RemoteCtl.Problem("play needs an album id.") }
        let trackID = arguments.dropFirst().first.flatMap(Int.init)
        let album = try SearchService(country: country).album(albumID)
        let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
        let outcome = try PlaySequence(settings: settings).run(request, music: MusicApp(), pacing: RealPacing(), report: { stage in
            print("  \(describe(stage))")
        })
        print(summary(of: outcome))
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
}
