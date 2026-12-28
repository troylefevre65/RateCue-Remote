// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// Answers `lyrics`: the words of the track that Music is on, from a service outside the Mac.
///
/// Such a service is told the title, the artist, the album and the length of each track it is asked for. So it
/// is asked for a remote whose listener has said that it may be, which every request says anew. It is asked for
/// the track that Music is on and for no other, once for all the remotes, and what it said is good for a day. And
/// when it does not answer, or says that it was asked too often, it is left alone for a while, whoever asks.
///
/// Music is asked for nothing. The track is the one that the last look at Music found, which the remotes were told.
///
/// All of it is on the server's queue but the asking, which has a queue of its own where nobody else waits.
final class LyricsLookup {
    private let service: (any LyricsService)?
    private let notAskedAgainFor: Double
    private let serverQueue: DispatchQueue
    private let queue = DispatchQueue(label: "org.ratecue.remote.lyrics")
    /// The track that Music is on. Called on the server's queue, as `log` is.
    private let track: () -> RemoteState.Track?
    private let log: (String) -> Void
    private let clock: () -> Double

    /// What the service said, under each track's `key`. A track that it has no words for has no lines here.
    private var kept = RecentAnswers<Lyrics>(capacity: 200, lifetime: 86_400)
    /// The requests that wait for its answer, under the track they are for.
    private var waiting: [SungTrack: [(id: Int, reply: (String) -> Void)]] = [:]
    /// Until when the service is left alone, by the clock.
    private var leftAloneUntil = -Double.infinity
    /// The longest that it is left alone at its word, so that a number with no sense in it is not for good.
    static let leftAloneAtMost = 86_400.0

    init(
        service: (any LyricsService)?, notAskedAgainFor: Double, serverQueue: DispatchQueue,
        track: @escaping () -> RemoteState.Track?, log: @escaping (String) -> Void, clock: @escaping () -> Double = Clocks.continuous
    ) {
        self.service = service
        self.notAskedAgainFor = notAskedAgainFor
        self.serverQueue = serverQueue
        self.track = track
        self.log = log
        self.clock = clock
    }

    /// Answers a request for the words of the track with this number of Music's. On the server's queue.
    func answer(ofTrack databaseID: Int, ask: Set<String>, id: Int, _ reply: @escaping (String) -> Void) {
        func refuse(_ error: RemoteError) { reply(Messages.failure(id: id, error)) }
        guard let service else { return refuse(RemoteError(.lyricsUnavailable, "This helper has no way to look lyrics up.")) }
        guard let track = track(), PictureTiming.databaseID(inRef: track.artwork) == databaseID else { return refuse(.lyricsOfAnotherTrack) }
        let sung = SungTrack(track)
        // What is here already is told to every remote: nothing leaves the Mac for it.
        if let had = kept.value(for: sung.key, at: clock()) { return reply(Messages.reply(id: id, ["lyrics": had.json])) }
        guard ask.contains(service.name) else { return refuse(.lyricsNotAllowed) }
        waiting[sung, default: []].append((id, reply))
        // The first to ask has it looked up, for all who ask until it is.
        if waiting[sung]?.count == 1 { queue.async { self.ask(service, for: sung, named: track.artwork) } }
    }

    /// What a remote is told while the service is left alone. Nil when it can be asked.
    private func refusalWhileLeftAlone() -> RemoteError? {
        let seconds = leftAloneUntil - clock()
        return seconds > 0 ? .lyricsUnavailable(retryAfter: Int(seconds.rounded(.up))) : nil
    }

    private func isOn(_ sung: SungTrack) -> Bool { track().map { SungTrack($0) == sung } ?? false }

    /// Asks the service, on the queue for that, and answers whoever waits.
    private func ask(_ service: any LyricsService, for sung: SungTrack, named name: String) {
        // Its turn may have come only now that another track's words were looked for. Music may have gone on
        // meanwhile, and the service may have failed, or said that it is to be left alone.
        let inVain: RemoteError? = serverQueue.sync { isOn(sung) ? refusalWhileLeftAlone() : .lyricsOfAnotherTrack }
        if let inVain { return serverQueue.async { self.answerWhoeverWaits(for: sung) { Messages.failure(id: $0, inVain) } } }

        // Once it is not wanted it stays so, for a service that asks twice, wherever Music has gone since.
        var gaveUp = false
        let began = clock()
        let answer = service.lyrics(of: sung) {
            if !gaveUp { gaveUp = !self.serverQueue.sync { self.isOn(sung) } }
            return !gaveUp
        }
        let (took, hasGoneBy) = (String(format: "%.1f seconds", clock() - began), gaveUp)
        serverQueue.async {
            switch answer {
            case let .words(words): self.keep(words.tidied, for: sung, named: name, in: took)
            case .noneKnown: self.keep(Lyrics(from: service.name, lines: []), for: sung, named: name, in: took)
            case .notNow(_, after: nil) where hasGoneBy:
                // Given up here, and no fault of the service's.
                self.log("The lyrics of \(name) were given up after \(took): Music has gone on to another track.")
                self.answerWhoeverWaits(for: sung) { Messages.failure(id: $0, .lyricsOfAnotherTrack) }
            case let .notNow(why, after):
                let said = after.map { $0.isFinite ? min($0, Self.leftAloneAtMost) : 0 } ?? 0
                let seconds = max(said, self.notAskedAgainFor)
                self.leftAloneUntil = self.clock() + seconds
                let whole = Int(seconds.rounded(.up))
                self.log("The lyrics of \(name) could not be had from \(service.name), after \(took): \(why). It is left alone for \(whole) seconds.")
                self.answerWhoeverWaits(for: sung) { Messages.failure(id: $0, .lyricsUnavailable(retryAfter: whole)) }
            }
        }
    }

    /// Keeps what the service said for the next who ask, and answers whoever waits. The track may have gone by:
    /// they asked for its words, and are given them. The log has how many lines there are, and none of them.
    private func keep(_ words: Lyrics, for sung: SungTrack, named name: String, in took: String) {
        kept.keep(words, for: sung.key, at: clock())
        if words.isInstrumental {
            log("\(words.from) says that nothing is sung in \(name). It took \(took).")
        } else if words.lines.isEmpty {
            log("\(words.from) has no lyrics for \(name). It took \(took).")
        } else {
            let times = words.lines.contains { $0.at != nil } ? "with" : "without"
            log("The lyrics of \(name) came from \(words.from) in \(took). Lines: \(words.lines.count), \(times) times.")
        }
        answerWhoeverWaits(for: sung) { Messages.reply(id: $0, ["lyrics": words.json]) }
    }

    private func answerWhoeverWaits(for sung: SungTrack, _ message: (_ id: Int) -> String) {
        for (id, reply) in waiting.removeValue(forKey: sung) ?? [] { reply(message(id)) }
    }
}
