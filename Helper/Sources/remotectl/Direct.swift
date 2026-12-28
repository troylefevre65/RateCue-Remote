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
        // What changes something in Music, or reads one thing of it, takes its words and no more: `RemoteCtl.only` has why.
        let named = "direct \(command)"
        switch command {
        case "now":
            try RemoteCtl.only(0...0, arguments, for: named)
            try now()
        case "search": try search(&arguments, country: country)
        case "album": try album(arguments, country: country)
        case "play": try play(&arguments, country: country)
        case "pause":
            try RemoteCtl.only(0...0, arguments, for: named)
            try MusicApp().pause()
        case "stop":
            try RemoteCtl.only(0...0, arguments, for: named)
            try MusicApp().stop()
        case "next":
            try RemoteCtl.only(0...0, arguments, for: named)
            try MusicApp().nextTrack()
        case "back":
            try RemoteCtl.only(0...0, arguments, for: named)
            try MusicApp().backTrack()
        case "repeat":
            try RemoteCtl.only(1...1, arguments, for: named)
            guard let mode = arguments.first.flatMap(SongRepeat.init(rawValue:)) else { throw RemoteCtl.Problem("direct repeat needs off, one or all.") }
            try MusicApp().setRepeat(mode)
        case "counts":
            try RemoteCtl.only(0...0, arguments, for: named)
            let counts = try MusicApp().libraryCounts()
            print("tracks \(counts.tracks), streams \(counts.streams), playlists \(counts.playlists)")
        case "library": try library(&arguments)
        case "playlists": try playlists(&arguments)
        case "playlist": try playlist(&arguments)
        case "choose-playlist": try choosePlaylist(&arguments, country: country)
        case "look": try look(arguments)
        case "picture":
            try RemoteCtl.only(0...0, arguments, for: named)
            try picture()
        case "changes":
            try RemoteCtl.only(0...1, arguments, for: named)
            if let given = arguments.first, Double(given) == nil { throw RemoteCtl.Problem("direct changes takes a number of seconds, and \"\(given)\" is not one.") }
            changes(for: arguments.first.flatMap(Double.init) ?? 600)
        case "alert":
            try RemoteCtl.only(0...0, arguments, for: named)
            // Music is asked nothing: the system's list of windows is read.
            print(MusicApp().showsAnAlert ? "Music is showing an alert. The helper sends it nothing that plays." : "Music shows no alert.")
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
        print("Music's shuffle: \(playing.shuffle.map { $0 ? "on" : "off" } ?? "not read")")
        print("Music's repeat: \(playing.repeats?.rawValue ?? "not read")")
        print("An alert in Music: \(MusicApp().showsAnAlert ? "one is showing" : "none")")
        print("RateCue: " + formatLine(RateCueStatusReader().read()))
    }

    /// Looks at Music as it goes from one track to the next, ten times a second near the change,
    /// and prints what it says each time it says something else. Music is asked what the helper asks
    /// it each second, and sent nothing.
    static func changes(for seconds: Double) {
        let music = MusicApp()
        let began = ProcessInfo.processInfo.systemUptime
        var changes = TrackChanges(), looks = 0, failed = 0
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.dateFormat = "h:mm:ss.SS a"
        while true {
            let asked = ProcessInfo.processInfo.systemUptime - began
            guard asked < seconds else { break }
            let now = try? music.nowPlaying()
            looks += 1
            if let now {
                if let line = changes.line(for: now, at: asked) { print("\(clock.string(from: Date()))  \(line)") }
            } else {
                failed += 1
            }
            Thread.sleep(forTimeInterval: changes.wait(after: now, at: asked))
        }
        print("\(looks) looks at Music, \(failed) of them not answered")
    }

    /// Asks Music for the picture of its track as the helper does: a look first, and the picture only
    /// when the track is far enough in and not about to end. It names the track by its number alone.
    static func picture() throws {
        let music = MusicApp()
        let playing = try music.nowPlaying()
        guard let track = playing.track else {
            print("\(playing.state.rawValue): no current track, and Music was not asked for a picture")
            return
        }
        let length = track.duration.map { String(format: " of %.1f", $0) } ?? ""
        let whereItIs = "track-\(track.databaseID), \(playing.state.rawValue), " + String(format: "%.1f s in", playing.position ?? 0) + length
        switch PictureTiming.verdict(position: playing.position, duration: track.duration) {
        case let .wait(seconds):
            print(whereItIs + String(format: ": too soon by %.1f s, and Music was not asked for the picture", seconds))
        case .ending:
            print("\(whereItIs): about to end, and Music was not asked for the picture")
        case .ask:
            let began = ProcessInfo.processInfo.systemUptime
            let answer = try music.artwork(ofTrack: track.databaseID)
            let took = String(format: "%.2f s", ProcessInfo.processInfo.systemUptime - began)
            let gave = switch answer {
            case let .picture(data): "gave a picture of \(data.count) bytes"
            case .none: "has no picture for it"
            case .otherTrack: "had gone on to another track, and was not asked for the picture"
            case let .failed(number): "answered with its error \(number)"
            }
            print("\(whereItIs): asked, and Music \(gave) in \(took)")
        }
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
        if let given = try RemoteCtl.option("--settle", in: &arguments) {
            guard let settle = Double(given) else { throw RemoteCtl.Problem("--settle takes a number of seconds, and \"\(given)\" is not one. Nothing was asked.") }
            settings.linkSettle = settle
        }
        try RemoteCtl.only(1...2, arguments, for: "direct play")
        guard let albumID = arguments.first.flatMap(Int.init) else { throw RemoteCtl.Problem("play needs an album id.") }
        // A track that is no number is not passed over: the whole album would play in its place.
        var trackID: Int?
        if arguments.count == 2 {
            guard let given = Int(arguments[1]) else {
                throw RemoteCtl.Problem("direct play takes a track id after the album's, and \"\(arguments[1])\" is not one. Nothing was asked.")
            }
            trackID = given
        }
        let album = try SearchService(country: country).album(albumID)
        let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
        let outcome = try PlaySequence(settings: settings).run(request, music: MusicApp(), pacing: RealPacing(), straight: straight(), report: { stage in
            print("  \(describe(stage))")
        })
        print(summary(of: outcome))
    }

    /// What has Music go straight to a track, as the helper has it. It is let in by the helper's own
    /// key, and Music has one session for a key: the helper opens itself another when it needs one.
    private static func straight() -> any LinedUpPlaying {
        var follower = MusicProcessFollower()
        return MusicsRemoteService(ways: .init(process: { MusicApp.process(&follower) }))
    }

    /// Plays a playlist, or plays it from one of its tracks, as the helper does for a handset, and
    /// says how the track was started and whether the playlist is lined up after it. With --next
    /// it then sends Music one skip and says what Music did, which is how a trial sees whether the
    /// playlist goes on. It prints no title: a track is named by its place in what Music did.
    static func choosePlaylist(_ arguments: inout [String], country: String) throws {
        let thenNext = RemoteCtl.flag("--next", in: &arguments)
        try RemoteCtl.only(1...3, arguments, for: "direct choose-playlist")
        let reference: ItemReference
        switch arguments.count {
        case 1: reference = .playlist(persistentID: arguments[0])
        case 3:
            guard let place = Int(arguments[2]), place >= 1 else { throw RemoteCtl.Problem("The place is a number, counted from 1.") }
            reference = .playlistTrack(playlistID: arguments[0], trackID: arguments[1], index: place)
        default: throw RemoteCtl.Problem("direct choose-playlist needs: <playlist id>, or <playlist id> <track id> <place>.")
        }
        let music = MusicApp()
        let pacing = RealPacing()
        var service = MusicService(music: music, pacing: pacing)
        service.straight = straight()
        // As the helper plays what was not asked for shuffled: with Music's shuffle off.
        let result = try service.play(reference, album: nil, country: country, shuffle: false, report: { stage in
            print("  \(describe(stage))")
        })
        let outcome = result.outcome
        let sound = outcome.secondsToSound.map { String(format: "sound after %.2f s", $0) } ?? "no sound seen"
        print((outcome.played ? "Played" : "Not played (\(outcome.failure?.rawValue ?? "unknown"))")
            + "; \(sound); play sent \(outcome.playCommands) time\(outcome.playCommands == 1 ? "" : "s")"
            + saidOfStraight(outcome)
            + (outcome.begunAgainForShuffle ? "; begun again for another shuffle" : "")
            + String(format: "; %.2f s in all", outcome.secondsTotal))
        switch outcome.playsOn {
        case true?: print(outcome.straight == .reached
            ? "Started as the whole playlist, and sent straight to the track chosen."
            : "Started as the whole playlist, which begins with the track chosen.")
        case false?: print(outcome.otherTrackBegun
            ? "Music was on another track than the one chosen. That was stopped, and the track chosen was played by itself."
            : "The track was played by itself, with Music's command for a track of a playlist.")
        case nil: break
        }
        if let error = result.error { print("The helper would say: \(error.message)") }
        guard thenNext, outcome.played, let before = try music.nowPlaying().track else { return }
        pacing.sleep(2)
        try music.nextTrack()
        var after: NowPlaying?
        for _ in 0..<30 {
            pacing.sleep(0.1)
            let now = try music.nowPlaying()
            after = now
            if now.track?.databaseID != before.databaseID { break }
        }
        switch (after?.track, after?.state) {
        case let (track?, state?) where track.databaseID != before.databaseID:
            print("After one skip: Music went on to another track, and is \(state.rawValue). The playlist is lined up after the track.")
        case let (_?, state?):
            print("After one skip: Music stayed on the track, and is \(state.rawValue). Nothing is lined up after it.")
        default:
            print("After one skip: Music has no current track, and is \(after?.state.rawValue ?? "not read"). Nothing was lined up after it.")
        }
    }

    /// Reads the library from Music and lists it, as the helper does for a handset. Nothing is
    /// played. With --count the lines are counted and not printed.
    static func library(_ arguments: inout [String]) throws {
        let countOnly = RemoteCtl.flag("--count", in: &arguments)
        let page = try RemoteCtl.pageOptions(&arguments)
        let names = try RemoteCtl.partOptions(&arguments)
        guard let scope = names.isEmpty ? LibraryScope() : LibraryScope(json: names) else { throw RemoteCtl.Problem("A name is too long.") }
        guard let list = arguments.first.flatMap(LibraryList.init(rawValue:)) else {
            throw RemoteCtl.Problem("library needs a list: artists, albums, songs, genres or composers.")
        }
        let began = ProcessInfo.processInfo.systemUptime
        let tracks = try MusicApp().libraryTracks()
        let took = ProcessInfo.processInfo.systemUptime - began
        let index = LibraryIndex(tracks: tracks)
        let found = index.page(list, within: scope, offset: page["offset"] as? Int ?? 0, limit: page["limit"] as? Int ?? 100)
        if !countOnly { for item in found.items { print(RemoteCtl.line(for: item.json)) } }
        print("\(found.items.count) of \(found.total) \(list.rawValue). \(tracks.count) tracks read from Music in \(String(format: "%.2f", took)) s. Revision \(index.revision).")
        print(passedOverLine(tracks.map(\.passedOver)))
    }

    /// Reads the list of the listener's playlists from Music, as the helper does for a handset.
    /// Nothing is played. With --count they are counted and not printed.
    static func playlists(_ arguments: inout [String]) throws {
        let countOnly = RemoteCtl.flag("--count", in: &arguments)
        let began = ProcessInfo.processInfo.systemUptime
        let playlists = try MusicApp().userPlaylists()
        let took = ProcessInfo.processInfo.systemUptime - began
        if !countOnly { for playlist in playlists { print(RemoteCtl.line(for: ResultItem(playlist: playlist).json)) } }
        print("\(playlists.count) playlists, \(playlists.filter(\.takesTracks).count) of them filled by hand, read from Music in \(String(format: "%.2f", took)) s.")
    }

    /// Reads one of the listener's playlists from Music and lists its tracks. Nothing is played.
    static func playlist(_ arguments: inout [String]) throws {
        let countOnly = RemoteCtl.flag("--count", in: &arguments)
        guard let id = arguments.first else { throw RemoteCtl.Problem("playlist needs a playlist's id.") }
        let began = ProcessInfo.processInfo.systemUptime
        let contents = try MusicApp().playlistTracks(persistentID: id)
        let took = ProcessInfo.processInfo.systemUptime - began
        if !countOnly {
            print(contents.title)
            for (place, track) in contents.tracks.enumerated() {
                print("  " + RemoteCtl.line(for: ResultItem(playlistTrack: track, of: id, at: place + 1).json))
            }
        }
        print("\(contents.tracks.count) tracks read from Music in \(String(format: "%.2f", took)) s.")
        print(passedOverLine(contents.tracks.map(\.passedOver)))
        let places = contents.tracks.enumerated().compactMap { place, track in track.passedOver.map { "\(place + 1) \($0.rawValue)" } }
        if !places.isEmpty { print("Their places: " + places.joined(separator: ", ") + ".") }
    }

    /// How many tracks of a list Music passes over, by why. It names no track.
    static func passedOverLine(_ marks: [PassedOver?]) -> String {
        let unticked = marks.filter { $0 == .unticked }.count
        let noFile = marks.filter { $0 == .noFile }.count
        return "Music passes over \(unticked + noFile) of them: \(unticked) not ticked, \(noFile) it has no file for."
    }

    /// Asks Music what the helper asks it before it stops Music for a choice from the library: how
    /// many tracks there are to play. Nothing is played, and nothing is stopped.
    static func look(_ arguments: [String]) throws {
        let reference: ItemReference
        switch (arguments.first, arguments.count) {
        case ("track", 2): reference = .library(persistentID: arguments[1])
        case ("playlist", 2): reference = .playlist(persistentID: arguments[1])
        case ("playlist", 3): reference = .playlistTrack(playlistID: arguments[1], trackID: arguments[2], index: 1)
        default: throw RemoteCtl.Problem("look needs: track <track id>, or playlist <playlist id> [<track id>].")
        }
        let began = ProcessInfo.processInfo.systemUptime
        do {
            let count = try MusicApp().tracksToPlay(for: reference)
            print("\(count) to play. Music answered in \(String(format: "%.2f", ProcessInfo.processInfo.systemUptime - began)) s.")
        } catch MusicError.failed(number: MusicService.noSuchObject, _) {
            print("Music does not have it. It answered in \(String(format: "%.2f", ProcessInfo.processInfo.systemUptime - began)) s.")
        } catch MusicError.trackHasNoFile {
            print("Music has no file for it, and is not told to play it. It answered in \(String(format: "%.2f", ProcessInfo.processInfo.systemUptime - began)) s.")
        }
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
            + saidOfStraight(outcome)
            + (outcome.linkRetried ? "; link handed over twice" : "")
            + (outcome.heardOnTheWay > 0 ? String(format: "; %.2f s of a skipped track heard", outcome.heardOnTheWay) : "")
            + String(format: "; %.2f s in all", outcome.secondsTotal)
    }

    /// What came of telling Music to go straight to the chosen track, and how often it was told.
    /// Empty when it was not told to.
    private static func saidOfStraight(_ outcome: PlayOutcome) -> String {
        let told = "told \(outcome.straightSent == 1 ? "once" : "\(outcome.straightSent) times") to go straight to it, and "
        return switch outcome.straight {
        case .reached?: "; \(told)went"
        case .stayed?: "; \(told)stayed"
        case .elsewhere?: "; \(told)went to another track"
        case nil: ""
        }
    }

    static func formatLine(_ status: RateCueStatus?) -> String {
        guard let status else { return "not running, or its status is stale" }
        return (status.text ?? "no format") + " (\(status.level ?? "no level"))"
    }
}
