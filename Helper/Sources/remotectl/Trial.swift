// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// The trials of milestones M1 and M4: play a list of albums and chosen tracks from search results,
/// each for a moment, and write down what Music did. On a Mac where RateCue sets a device, the record
/// also has what RateCue's status showed of the track and of the device all the while.
enum Trial {
    /// One line of the queries file: what to search for, and whether to play the album the first
    /// result is on (`album`) or that track of it (`track`).
    struct Query: Codable {
        let term: String
        let kind: String
        let note: String?
    }

    /// One thing a trial plays, looked up ahead of the run so that the run needs no network.
    struct Item: Codable {
        let number: Int
        let kind: String
        let term: String
        let note: String?
        let albumID: Int
        let trackID: Int?
        let artist: String
        let albumTracks: Int
        let discs: Int
        /// Tracks before the chosen one that the search service says cannot be streamed.
        let unstreamableBefore: Int
        let request: PlayRequest
    }

    struct Plan: Codable {
        let preparedAt: Date
        let country: String
        let items: [Item]
        let notFound: [String]
    }

    struct Result: Codable {
        let item: Item
        /// When the item's first command was sent.
        var startedAt: Date?
        var outcome: PlayOutcome?
        /// An error from Music that ended the sequence.
        var error: String?
        /// What RateCue's status showed at the end of the listening time.
        var rateCueText: String?
        var rateCueLevel: String?
        /// From the moment the sequence ended until RateCue's status had a rate, and until it had a
        /// confirmed one. The status is rewritten at least every two seconds, so these are coarse.
        var secondsToRateCueFormat: Double?
        var secondsToRateCueConfirmed: Double?
        /// What RateCue's status showed, from the item's first command to the end of the listening time.
        var timeline: StatusTimeline?
        /// The device's format before the item's first command and at the end of the listening time.
        var deviceBefore: String?
        var deviceAfter: String?
        /// Whether the device was in the track's format at the end of the listening time, or held in
        /// another by RateCue on purpose. Nil when RateCue had no device chosen or no rate for the track.
        var deviceMatches: Bool?
        /// What Music said at the end of the listening time, before the trial paused it.
        var ending: Ending?
        /// During the listening time Music is asked what is playing once a second, as the helper asks
        /// it. This is how many of its answers were not "playing".
        var answersNotPlaying: Int?
        /// True when one of those answers gave a position earlier than the one before it.
        var positionWentBack: Bool?
    }

    /// What Music was left on when the listening time was up.
    struct Ending: Codable {
        let state: String
        let position: Double?
        /// True when Music's track was still the chosen one, by title and album.
        let chosen: Bool
        /// Music's track, when it was not the chosen one.
        let other: TrackInfo?
    }

    struct Record: Codable {
        let startedAt: Date
        var endedAt: Date?
        let macOS: String
        let music: String
        let settings: PlaySettings
        let listenSeconds: Double
        let libraryBefore: MusicApp.LibraryCounts
        var libraryAfter: MusicApp.LibraryCounts?
        /// Music's own volume. No trial may change it.
        let volumeBefore: Int
        var volumeAfter: Int?
        /// Whether RateCue was running when the run began, and whether it was set to change the
        /// device's format itself.
        var rateCueRunning: Bool?
        var rateCueSwitchesDevice: Bool?
        /// How many times the system's list of running applications had no Music while Music was
        /// running. Each such look used to end the item with "Music is not running".
        var looksThatMissedMusic: Int?
        var results: [Result] = []
    }

    static func command(_ arguments: inout [String], country: String) throws {
        guard let action = arguments.first else { throw RemoteCtl.Problem("trial needs prepare or run.") }
        arguments.removeFirst()
        switch action {
        case "prepare": try prepare(arguments, country: country)
        case "run": try run(&arguments)
        default: throw RemoteCtl.Problem("trial needs prepare or run.")
        }
    }

    // MARK: Prepare

    static func prepare(_ arguments: [String], country: String) throws {
        try RemoteCtl.only(2...2, arguments, for: "trial prepare")
        guard arguments.count == 2 else { throw RemoteCtl.Problem("trial prepare needs <queries.json> <plan.json>.") }
        let queries = try JSONDecoder().decode([Query].self, from: Data(contentsOf: URL(fileURLWithPath: arguments[0])))
        let service = try SearchService(country: country)
        var items: [Item] = []
        var notFound: [String] = []
        // Apple describes the service as good for about 20 requests a minute, so they are spaced.
        let spacing = 3.2
        for query in queries {
            let found = try service.songs(matching: query.term, limit: 5).first(where: \.streamable)
            Thread.sleep(forTimeInterval: spacing)
            guard let found else {
                notFound.append(query.term)
                print("not found: \(query.term)")
                continue
            }
            let album = try service.album(found.albumID)
            Thread.sleep(forTimeInterval: spacing)
            let trackID = query.kind == "track" ? found.trackID : nil
            let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
            let item = Item(
                number: items.count + 1, kind: query.kind, term: query.term, note: query.note,
                albumID: album.albumID, trackID: trackID, artist: album.artist, albumTracks: album.tracks.count,
                discs: Set(album.tracks.map(\.discNumber)).count,
                unstreamableBefore: album.tracks.prefix(request.skips).filter { !$0.streamable }.count,
                request: request
            )
            items.append(item)
            print(String(format: "%02d", item.number) + " \(item.kind): \(request.title ?? "(album)") | \(request.album) | \(item.artist) | \(request.skips) skips of \(item.albumTracks) tracks")
        }
        try write(Plan(preparedAt: Date(), country: country, items: items, notFound: notFound), to: arguments[1])
        print("\(items.count) items written to \(arguments[1]); \(notFound.count) not found.")
    }

    // MARK: Run

    static func run(_ arguments: inout [String]) throws {
        var settings = PlaySettings()
        // This is the command that plays the most, and it reads its words before it plays anything. Until Dec 28, 2026
        // `trial run plan.json --dry-run` played the whole plan and wrote its record into a file of that name, and a number of
        // seconds that was none went back to the usual one without a word. The Hi-Fi Mac's session found it.
        if let settle = try seconds("--settle", in: &arguments) { settings.linkSettle = settle }
        let listen = try seconds("--listen", in: &arguments) ?? 3
        let chosen = try RemoteCtl.option("--items", in: &arguments).map(numbers)
        try RemoteCtl.only(2...2, arguments, for: "trial run")
        guard arguments.count == 2 else { throw RemoteCtl.Problem("trial run needs <plan.json> <record.json>.") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let plan = try decoder.decode(Plan.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[0])))
        let items = try chosen.map { numbers in
            try numbers.map { number in
                guard let item = plan.items.first(where: { $0.number == number }) else {
                    throw RemoteCtl.Problem("The plan has no item \(number).")
                }
                return item
            }
        } ?? plan.items

        let music = MusicApp()
        let pacing = WatchingPacing()
        let rateCue = RateCueStatusReader()
        let sequence = PlaySequence(settings: settings)
        let atStart = rateCue.read()
        var record = Record(
            startedAt: Date(), macOS: ProcessInfo.processInfo.operatingSystemVersionString, music: try music.version(),
            settings: settings, listenSeconds: listen, libraryBefore: try music.libraryCounts(),
            volumeBefore: try music.nowPlaying().volume ?? -1,
            rateCueRunning: atStart != nil, rateCueSwitchesDevice: atStart?.switchesDevice
        )

        for item in items {
            var result = Result(item: item, startedAt: Date())
            var timeline = StatusTimeline()
            let begun = pacing.now()
            // RateCue's status is looked at before the first command, at every wait of the sequence,
            // and four times a second while the track plays.
            let look: () -> RateCueStatus? = {
                let status = rateCue.read()
                timeline.note(status, switcher: status == nil ? nil : switcherLine(rateCue), at: pacing.now() - begun)
                return status
            }
            result.deviceBefore = look()?.deviceText
            pacing.atEachWait = { _ = look() }
            do {
                let outcome = try sequence.run(item.request, music: music, pacing: pacing)
                pacing.atEachWait = nil
                result.outcome = outcome
                // Let it play for a moment, and watch what RateCue makes of it.
                let ended = pacing.now()
                var status: RateCueStatus?
                var asked = -Double.infinity
                var lastPosition: Double?
                var notPlaying = 0
                var wentBack = false
                while pacing.now() - ended < listen {
                    status = look()
                    if outcome.played, let status, status.playbackState == "playing", status.rateHz != nil {
                        if result.secondsToRateCueFormat == nil { result.secondsToRateCueFormat = pacing.now() - ended }
                        if status.confirmed, result.secondsToRateCueConfirmed == nil {
                            result.secondsToRateCueConfirmed = pacing.now() - ended
                        }
                    }
                    // Music is asked once a second, as the helper asks it while a handset is connected.
                    if pacing.now() - asked >= 1 {
                        asked = pacing.now()
                        if let now = try? music.nowPlaying() {
                            if now.state != .playing { notPlaying += 1 }
                            if let position = now.position, let lastPosition, position < lastPosition { wentBack = true }
                            lastPosition = now.position ?? lastPosition
                        }
                    }
                    pacing.wait(0.25)
                }
                status = look()
                result.rateCueText = status?.text
                result.rateCueLevel = status?.level
                result.deviceAfter = status?.deviceText
                result.deviceMatches = status?.deviceMatchesTrack
                result.answersNotPlaying = notPlaying
                result.positionWentBack = wentBack
                // What is left playing, before the trial pauses it.
                if let now = try? music.nowPlaying() {
                    let same = now.track.map { track in
                        Titles.compare(track.album, item.request.album) != .different
                            && item.request.title.map { Titles.compare(track.title, $0) != .different } ?? true
                    } ?? false
                    // An album from its top may have gone on to its second track in a long listening time.
                    let stillChosen = item.request.skips == 0 && item.kind == "album"
                        ? now.track.map { Titles.compare($0.album, item.request.album) != .different } ?? false
                        : same
                    result.ending = Ending(
                        state: now.state.rawValue, position: now.position, chosen: stillChosen,
                        other: stillChosen ? nil : now.track
                    )
                }
            } catch {
                pacing.atEachWait = nil
                result.error = "\(error)"
            }
            result.timeline = timeline
            try? music.pause()
            record.results.append(result)
            print(line(for: result))
            pacing.wait(1)
        }

        // Music is left stopped, whatever happened above.
        try? music.stop()
        record.libraryAfter = try? music.libraryCounts()
        record.volumeAfter = (try? music.nowPlaying())?.volume
        record.looksThatMissedMusic = music.looksThatMissedMusic
        record.endedAt = Date()
        try write(record, to: arguments[1])
        print(summary(of: record))
    }

    /// The numbers of `--items 3,7,11`, in the order given.
    /// Removes `name <seconds>` from the arguments and returns the number. One that is none is not passed over for the usual one.
    static func seconds(_ name: String, in arguments: inout [String]) throws -> Double? {
        guard let value = try RemoteCtl.option(name, in: &arguments) else { return nil }
        guard let number = Double(value), number.isFinite, number >= 0 else {
            throw RemoteCtl.Problem("\(name) takes a number of seconds, and \"\(value)\" is not one. Nothing was asked.")
        }
        return number
    }

    static func numbers(_ text: String) throws -> [Int] {
        let parts = text.split(separator: ",").map { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty, !parts.contains(nil) else { throw RemoteCtl.Problem("--items needs numbers with commas between, such as 3,7,11.") }
        return parts.compactMap { $0 }
    }

    /// RateCue's own line about its switcher, from the status file the reader has just trusted. The
    /// remote does not show it, so it is not part of `RateCueStatus`.
    static func switcherLine(_ reader: RateCueStatusReader) -> String? {
        guard let data = try? Data(contentsOf: reader.url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return root["midiSetupStatus"] as? String
    }

    /// The clock and the wait of the running program, with something done at each wait of the play
    /// sequence. A long wait is taken a quarter of a second at a time, so that it is done as often
    /// during the wait after the link as during the skips.
    final class WatchingPacing: Pacing {
        private let real = RealPacing()
        var atEachWait: (() -> Void)?

        func now() -> Double { real.now() }

        func sleep(_ seconds: Double) {
            var left = seconds
            repeat {
                atEachWait?()
                let step = min(left, 0.25)
                real.sleep(step)
                left -= step
            } while left > 0.000_1
        }

        /// A wait with nothing done in it.
        func wait(_ seconds: Double) { real.sleep(seconds) }
    }

    // MARK: Reporting

    static func line(for result: Result) -> String {
        let item = result.item
        let head = String(format: "%02d", item.number) + " \(item.kind.padding(toLength: 5, withPad: " ", startingAt: 0)) "
        let what = "\(item.request.title ?? "(album)") | \(item.request.album)"
        guard let outcome = result.outcome else { return head + "ERROR  \(what): \(result.error ?? "")" }
        let verdict = outcome.played ? "ok    " : "FAILED"
        var parts = ["\(outcome.skipsSent) skips"]
        if outcome.skipsRepeated > 0 { parts.append("\(outcome.skipsRepeated) sent twice") }
        if outcome.linkRetried {
            parts.append("link twice" + (outcome.otherAlbumPosition.map { $0 > 0 ? String(format: ", %.2f s of another album heard", $0) : "" } ?? ""))
        }
        if outcome.playCommands > 1 { parts.append("play sent \(outcome.playCommands) times") }
        if let failure = outcome.failure { parts.append(failure.rawValue) }
        if outcome.titleMatch == .normalized || outcome.albumMatch == .normalized { parts.append("title differs in form") }
        if outcome.heardOnTheWay > 0 { parts.append(String(format: "%.2f s of a skipped track heard", outcome.heardOnTheWay)) }
        if let sound = outcome.secondsToSound { parts.append(String(format: "sound %.2f s", sound)) }
        parts.append(String(format: "total %.2f s", outcome.secondsTotal))
        parts.append("RateCue " + (result.rateCueText ?? "no format") + " (\(result.rateCueLevel ?? "none"))")
        if let before = result.deviceBefore, let after = result.deviceAfter {
            let changes = result.timeline?.deviceChanges ?? 0
            var device = before == after ? "device stayed at \(after)" : "device \(before) to \(after)"
            if changes > 1 || (changes == 1 && before == after) { device += ", seen to change \(changes) times" }
            if result.deviceMatches == false { device += ", NOT the track's format" }
            parts.append(device)
        }
        if let ending = result.ending, outcome.played {
            if !ending.chosen { parts.append("LEFT ON " + (ending.other.map { "\($0.title) | \($0.album)" } ?? "nothing")) }
            if ending.state != "playing" { parts.append("Music \(ending.state) at the end") }
        }
        if let count = result.answersNotPlaying, count > 0 { parts.append("\(count) answers not playing while listening") }
        if result.positionWentBack == true { parts.append("position went back while listening") }
        if !outcome.played, let left = outcome.leftOn { parts.append("left on \(left.title) | \(left.album)") }
        return head + verdict + " \(what): " + parts.joined(separator: "; ")
    }

    static func summary(of record: Record) -> String {
        let outcomes = record.results.compactMap(\.outcome)
        let played = outcomes.filter(\.played).count
        let unchanged = record.libraryAfter == record.libraryBefore
        let heard = outcomes.filter { $0.heardOnTheWay > 0 }.count
        let volume = record.volumeAfter == record.volumeBefore ? "unchanged at \(record.volumeBefore)" : "CHANGED: \(record.volumeBefore) to \(String(describing: record.volumeAfter))"
        return """
            \(deviceSummary(of: record))\
            \(played) of \(record.results.count) played as chosen. \
            \(record.results.filter { $0.error != nil }.count) ended on an error from Music. \
            Skips sent: \(outcomes.map(\.skipsSent).reduce(0, +)), of which sent twice: \(outcomes.map(\.skipsRepeated).reduce(0, +)). \
            Links handed over twice: \(outcomes.filter(\.linkRetried).count). \
            Runs in which play was sent more than once: \(outcomes.filter { $0.playCommands > 1 }.count). \
            Runs in which a skipped track was heard: \(heard). \
            Looks at the list of running applications that had no Music while it ran: \(record.looksThatMissedMusic ?? 0). \
            Music's volume \(volume). \
            Library \(unchanged ? "unchanged" : "CHANGED: \(record.libraryBefore) to \(String(describing: record.libraryAfter))").
            """
    }

    /// What the run showed of the device, for a Mac where RateCue sets one. Empty otherwise.
    static func deviceSummary(of record: Record) -> String {
        let withDevice = record.results.filter { $0.deviceAfter != nil }
        guard !withDevice.isEmpty else { return "" }
        let played = withDevice.filter { $0.outcome?.played == true }
        let moved = played.filter { $0.deviceBefore != $0.deviceAfter }.count
        let matched = played.filter { $0.deviceMatches == true }.count
        let unmatched = played.filter { $0.deviceMatches == false }.count
        let wrong = played.filter { $0.ending?.chosen == false }.count
        let notPlaying = played.filter { $0.ending.map { $0.state != "playing" } ?? false }.count
        let changes = withDevice.compactMap { $0.timeline?.deviceChanges }.reduce(0, +)
        return """
            RateCue \(record.rateCueSwitchesDevice == true ? "was set to change the device" : "was not set to change the device"). \
            Of \(played.count) that played, the device ended in another format than it began in for \(moved), \
            in the track's format, or in another that RateCue holds on purpose, for \(matched), and in neither for \(unmatched). \
            Changes of the device's format seen: \(changes). \
            Left on another track at the end of the listening time: \(wrong). \
            Not playing at the end of the listening time: \(notPlaying).

            """
    }

    static func write<Value: Encodable>(_ value: Value, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(value).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
