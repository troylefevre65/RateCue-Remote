// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the listener chose: an album from its top, or one track of it.
public struct PlayRequest: Codable, Equatable, Sendable {
    public let link: MusicLink
    /// The album's title, which what Music plays is checked against.
    public let album: String
    /// The chosen track's title. Nil for the album from its top.
    public let title: String?
    /// How many tracks of the album come before the chosen one. 0 for the album from its top.
    public let skips: Int

    public init(link: MusicLink, album: String, title: String? = nil, skips: Int = 0) {
        self.link = link
        self.album = album
        self.title = title
        self.skips = max(0, skips)
    }
}

public struct PlaySettings: Codable, Equatable, Sendable {
    /// The wait between handing Music the link and telling it to play.
    public var linkSettle = 1.0
    /// The wait used for the one second try, made when Music played another album than the linked one.
    public var linkSettleOnRetry = 3.0
    /// How long Music may take to say it is playing.
    public var startTimeout = 10.0
    /// How long to wait for Music to start before sending play again.
    public var playResend = 1.5
    /// How long Music may take to change track after a skip, before the skip is sent once more.
    public var skipTimeout = 3.0
    /// How long the chosen track's position may stay at 0 once Music says it is playing.
    public var soundTimeout = 10.0
    public var poll = 0.1

    public init() {}
}

public enum PlayFailure: String, Codable, Equatable, Sendable {
    /// Music did not say it was playing in time. Music 1.7.3 does not start at all while its own
    /// volume is at 0.
    case musicDidNotStart
    /// Music is playing an album other than the linked one, after the second try as well.
    case wrongAlbum
    /// Music did not change track after a skip, sent twice.
    case skipNotActedOn
    /// The track reached is not the chosen one.
    case wrongTrack
    /// Music says it is playing and the position did not move.
    case noSound
}

public enum PlayStage: Equatable, Sendable {
    case opening
    case starting
    case skipping(track: Int, of: Int)
    case playing
    case failed(PlayFailure)
}

/// What a run of the play sequence came to, with what a trial needs to count.
public struct PlayOutcome: Codable, Equatable, Sendable {
    public var played = false
    public var failure: PlayFailure?
    /// What Music was left on, played or not.
    public var leftOn: TrackInfo?
    public var albumMatch: TitleMatch?
    public var titleMatch: TitleMatch?
    /// True when Music played another album at the first try and the link was handed over again.
    public var linkRetried = false
    /// How many times play was sent before Music started. More than 1 means the album's page was
    /// still loading when the first went out.
    public var playCommands = 0
    public var skipsSent = 0
    /// Skips sent a second time because Music's track had not changed.
    public var skipsRepeated = 0
    /// Each track Music made current on the way, the first track of the album first.
    public var titlesPassed: [String] = []
    /// How far each track that was skipped over was last seen to have played before Music left it,
    /// in seconds. A value above 0 means some of that track was heard.
    public var skippedTrackPositions: [Double] = []
    /// From the play command until Music said it was playing.
    public var secondsToPlayingState: Double?
    /// From the play command until the position of the track left playing had moved.
    public var secondsToSound: Double?
    /// From the first command to the end of the sequence.
    public var secondsTotal = 0.0

    /// The most that any skipped-over track had played. 0 when none was heard.
    public var heardOnTheWay: Double { skippedTrackPositions.max() ?? 0 }

    public init() {}
}

/// Makes Music play a catalog album, or one track of it, with the commands of its scripting
/// dictionary: a link, stop, play, and one skip at a time. Each step waits for Music and checks what
/// it reports. A sequence ends within its timeouts and never loops.
///
/// It sends Music nothing else. In particular it never touches Music's volume or its `mute`
/// property: in Music 1.7.3, setting `mute` puts the volume at 0 and clearing it does not bring the
/// volume back (seen Dec 21, 2026).
public struct PlaySequence {
    public let settings: PlaySettings

    public init(settings: PlaySettings = PlaySettings()) {
        self.settings = settings
    }

    public func run(
        _ request: PlayRequest, music: any MusicControlling, pacing: any Pacing,
        report: (PlayStage) -> Void = { _ in }
    ) throws -> PlayOutcome {
        var outcome = PlayOutcome()
        let begun = pacing.now()
        try perform(request, music: music, pacing: pacing, outcome: &outcome, report: report)
        outcome.secondsTotal = pacing.now() - begun
        report(outcome.failure.map(PlayStage.failed) ?? .playing)
        return outcome
    }

    private func perform(
        _ request: PlayRequest, music: any MusicControlling, pacing: any Pacing,
        outcome: inout PlayOutcome, report: (PlayStage) -> Void
    ) throws {
        // The album, from its first track.
        var playCommandAt = 0.0
        var started: TrackInfo?
        for (attempt, settle) in [settings.linkSettle, settings.linkSettleOnRetry].enumerated() {
            report(.opening)
            try music.openLocation(request.link)
            pacing.sleep(settle)
            // Play does nothing while a track is playing, so Music is stopped first.
            try music.stop()
            report(.starting)
            playCommandAt = pacing.now()
            // Until Music has loaded the album's page, play does nothing, and how long the page takes
            // varies. So play is sent again until Music starts. It does nothing once a track is playing.
            var begun: TrackInfo?
            while begun == nil {
                try music.play()
                outcome.playCommands += 1
                let left = playCommandAt + settings.startTimeout - pacing.now()
                begun = try waitFor(music: music, pacing: pacing, timeout: min(settings.playResend, max(left, 0)), where: { now in
                    now.state == .playing ? now.track : nil
                })
                if pacing.now() >= playCommandAt + settings.startTimeout { break }
            }
            guard let track = begun else {
                outcome.failure = .musicDidNotStart
                outcome.leftOn = try music.nowPlaying().track
                return
            }
            outcome.secondsToPlayingState = pacing.now() - playCommandAt
            outcome.albumMatch = Titles.compare(track.album, request.album)
            started = track
            if outcome.albumMatch != .different { break }
            // Music played something else: the link had not taken. One more try, with a longer wait.
            if attempt == 0 { outcome.linkRetried = true }
        }
        guard var current = started else { return }
        outcome.leftOn = current
        outcome.titlesPassed = [current.title]
        guard outcome.albumMatch != .different else {
            outcome.failure = .wrongAlbum
            return
        }

        // The chosen track, one skip at a time.
        if request.skips > 0 {
            for skip in 1...request.skips {
                report(.skipping(track: skip + 1, of: request.skips + 1))
                var next: TrackInfo?
                // How far the track being left is seen to have played before Music leaves it.
                var heard = 0.0
                for attempt in 1...2 {
                    try music.nextTrack()
                    outcome.skipsSent += 1
                    if attempt == 2 { outcome.skipsRepeated += 1 }
                    let before = current
                    next = try waitFor(music: music, pacing: pacing, timeout: settings.skipTimeout, where: { now in
                        guard let track = now.track else { return nil }
                        guard track.databaseID != before.databaseID else {
                            heard = max(heard, now.position ?? 0)
                            return nil
                        }
                        return track
                    })
                    if next != nil { break }
                }
                outcome.skippedTrackPositions.append(heard)
                guard let reached = next else {
                    outcome.failure = .skipNotActedOn
                    return
                }
                current = reached
                outcome.leftOn = reached
                outcome.titlesPassed.append(reached.title)
            }
            outcome.albumMatch = Titles.compare(current.album, request.album)
        }

        // What plays is checked, and a wrong track is never taken for the chosen one.
        if let title = request.title {
            outcome.titleMatch = Titles.compare(current.title, title)
        }
        if outcome.titleMatch == .different || outcome.albumMatch == .different {
            outcome.failure = .wrongTrack
            return
        }

        // Music says "playing" before any sound. The position moving is what says it is heard.
        let playing = current
        let heard = try waitFor(music: music, pacing: pacing, timeout: settings.soundTimeout, where: { now in
            guard let track = now.track, track.databaseID == playing.databaseID, (now.position ?? 0) > 0 else { return nil }
            return track
        })
        guard heard != nil else {
            outcome.failure = .noSound
            return
        }
        outcome.secondsToSound = pacing.now() - playCommandAt
        outcome.played = true
    }

    /// Asks Music what is playing until `accept` returns a track or the time is up.
    private func waitFor(
        music: any MusicControlling, pacing: any Pacing, timeout: Double, where accept: (NowPlaying) -> TrackInfo?
    ) throws -> TrackInfo? {
        let deadline = pacing.now() + timeout
        while true {
            if let track = accept(try music.nowPlaying()) { return track }
            if pacing.now() >= deadline { return nil }
            pacing.sleep(settings.poll)
        }
    }
}
