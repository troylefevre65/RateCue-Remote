// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform

/// The trials of milestone M1: play a list of albums and chosen tracks from search results, each for
/// a moment, and write down what Music did.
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
        if let settle = try RemoteCtl.option("--settle", in: &arguments).flatMap(Double.init) { settings.linkSettle = settle }
        let listen = try RemoteCtl.option("--listen", in: &arguments).flatMap(Double.init) ?? 3
        guard arguments.count == 2 else { throw RemoteCtl.Problem("trial run needs <plan.json> <record.json>.") }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let plan = try decoder.decode(Plan.self, from: Data(contentsOf: URL(fileURLWithPath: arguments[0])))

        let music = MusicApp()
        let pacing = RealPacing()
        let rateCue = RateCueStatusReader()
        let sequence = PlaySequence(settings: settings)
        var record = Record(
            startedAt: Date(), macOS: ProcessInfo.processInfo.operatingSystemVersionString, music: try music.version(),
            settings: settings, listenSeconds: listen, libraryBefore: try music.libraryCounts(),
            volumeBefore: try music.nowPlaying().volume ?? -1
        )

        for item in plan.items {
            var result = Result(item: item)
            do {
                let outcome = try sequence.run(item.request, music: music, pacing: pacing)
                result.outcome = outcome
                // Let it play for a moment, and watch what RateCue makes of it.
                let ended = pacing.now()
                var status: RateCueStatus?
                while pacing.now() - ended < listen {
                    status = rateCue.read()
                    if outcome.played, let status, status.playbackState == "playing", status.rateHz != nil {
                        if result.secondsToRateCueFormat == nil { result.secondsToRateCueFormat = pacing.now() - ended }
                        if status.confirmed, result.secondsToRateCueConfirmed == nil {
                            result.secondsToRateCueConfirmed = pacing.now() - ended
                        }
                    }
                    pacing.sleep(0.25)
                }
                result.rateCueText = status?.text
                result.rateCueLevel = status?.level
            } catch {
                result.error = "\(error)"
            }
            try? music.pause()
            record.results.append(result)
            print(line(for: result))
            pacing.sleep(1)
        }

        // Music is left stopped, whatever happened above.
        try? music.stop()
        record.libraryAfter = try? music.libraryCounts()
        record.volumeAfter = (try? music.nowPlaying())?.volume
        record.endedAt = Date()
        try write(record, to: arguments[1])
        print(summary(of: record))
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
        if outcome.linkRetried { parts.append("link twice") }
        if outcome.playCommands > 1 { parts.append("play sent \(outcome.playCommands) times") }
        if let failure = outcome.failure { parts.append(failure.rawValue) }
        if outcome.titleMatch == .normalized || outcome.albumMatch == .normalized { parts.append("title differs in form") }
        if outcome.heardOnTheWay > 0 { parts.append(String(format: "%.2f s of a skipped track heard", outcome.heardOnTheWay)) }
        if let sound = outcome.secondsToSound { parts.append(String(format: "sound %.2f s", sound)) }
        parts.append(String(format: "total %.2f s", outcome.secondsTotal))
        parts.append("RateCue " + (result.rateCueText ?? "no format") + " (\(result.rateCueLevel ?? "none"))")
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
            \(played) of \(record.results.count) played as chosen. \
            \(record.results.filter { $0.error != nil }.count) ended on an error from Music. \
            Skips sent: \(outcomes.map(\.skipsSent).reduce(0, +)), of which sent twice: \(outcomes.map(\.skipsRepeated).reduce(0, +)). \
            Links handed over twice: \(outcomes.filter(\.linkRetried).count). \
            Runs in which play was sent more than once: \(outcomes.filter { $0.playCommands > 1 }.count). \
            Runs in which a skipped track was heard: \(heard). \
            Music's volume \(volume). \
            Library \(unchanged ? "unchanged" : "CHANGED: \(record.libraryBefore) to \(String(describing: record.libraryAfter))").
            """
    }

    static func write<Value: Encodable>(_ value: Value, to path: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(value).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
