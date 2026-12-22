// SPDX-License-Identifier: GPL-3.0-only
import Foundation

extension PlayRequest {
    /// The request for a catalog album from its top, or for one of its tracks. `album` is the album
    /// as Apple's search service lists it.
    public static func make(album: CatalogAlbum, trackID: Int?, country: String) throws -> PlayRequest {
        guard let link = MusicLink.album(album.albumID, track: trackID, country: country) else {
            throw RemoteError(.badRequest, "No link could be made for that album.")
        }
        guard let trackID else {
            return PlayRequest(link: link, album: album.title, title: album.tracks.first?.title)
        }
        guard let position = album.position(ofTrack: trackID) else {
            throw RemoteError(.badRequest, "That track is not on that album.")
        }
        guard album.tracks[position].streamable else {
            throw RemoteError(.notStreamable, "Apple Music does not stream \"\(album.tracks[position].title)\".")
        }
        return PlayRequest(link: link, album: album.title, title: album.tracks[position].title, skips: position)
    }
}

/// What the helper does to Music for a handset, with every failure named as the protocol names it.
/// It is used from one thread, the one that talks to Music.
public struct MusicService {
    public let music: any MusicControlling
    public let pacing: any Pacing
    public var settings = PlaySettings()
    /// True when the listener has turned the volume slider on. Otherwise only 100 is accepted.
    public var volumeSliderAllowed = false

    public init(music: any MusicControlling, pacing: any Pacing) {
        self.music = music
        self.pacing = pacing
    }

    public func transport(_ action: TransportAction) throws {
        try remote {
            switch action {
            case .play: try music.play()
            case .pause: try music.pause()
            case .playpause: try music.playPause()
            case .next: try music.nextTrack()
            case .back: try music.backTrack()
            case .previous: try music.previousTrack()
            case let .seek(position): try music.seek(to: position)
            }
        }
    }

    public func setVolume(_ percent: Int) throws {
        guard percent == 100 || volumeSliderAllowed else {
            throw RemoteError(.volumeLocked, "Music's volume is set to 100% only, unless the volume slider is turned on in the helper's settings.")
        }
        try remote { try music.setVolume(percent) }
    }

    public func playlists() throws -> [ResultItem] {
        try remote { try music.userPlaylists().map(ResultItem.init(playlist:)) }
    }

    public func searchLibrary(_ text: String, limit: Int) throws -> [ResultItem] {
        try remote { try music.searchLibrary(text, limit: limit).map(ResultItem.init(libraryTrack:)) }
    }

    /// The library, read from Music whole and ready to be listed from memory.
    public func library() throws -> LibraryIndex {
        try remote { LibraryIndex(tracks: try music.libraryTracks()) }
    }

    /// One of the listener's playlists with its tracks.
    public func playlist(_ persistentID: String) throws -> PlaylistContents {
        try remote {
            do {
                return try music.playlistTracks(persistentID: persistentID)
            } catch MusicError.failed(number: Self.noSuchObject, _) {
                throw RemoteError(.badRequest, "Music has no playlist for that reference.")
            }
        }
    }

    /// The number of the error Music answers with when it has no track or playlist for what was
    /// asked: AppleScript's "Can't get".
    public static let noSuchObject = -1_728

    /// Plays what a reference stands for. `album` is the catalog album, looked up beforehand, for a
    /// catalog reference. The outcome is returned with the error that describes it when it did not play.
    public func play(
        _ reference: ItemReference, album: CatalogAlbum?, country: String,
        isCancelled: () -> Bool = { false }, report: (PlayStage) -> Void = { _ in }
    ) throws -> (outcome: PlayOutcome, error: RemoteError?) {
        try remote {
            try MusicFitness.check(music)
            let sequence = PlaySequence(settings: settings)
            let outcome: PlayOutcome
            switch reference {
            case let .catalog(_, trackID):
                guard let album else { throw RemoteError(.badRequest, "The album was not looked up.") }
                let request = try PlayRequest.make(album: album, trackID: trackID, country: country)
                outcome = try sequence.run(request, music: music, pacing: pacing, isCancelled: isCancelled, report: report)
            case .library, .playlist, .playlistTrack:
                do {
                    outcome = try sequence.runLibrary(reference, music: music, pacing: pacing, isCancelled: isCancelled, report: report)
                } catch MusicError.failed(number: Self.noSuchObject, _) {
                    throw RemoteError(.playFailed, "Music no longer has what was chosen.")
                }
            case .librarySet:
                throw RemoteError(.badRequest, "An artist, an album, a genre or a composer of the library is listed and not played.")
            }
            return (outcome, Self.error(for: outcome))
        }
    }

    /// The protocol's error for a sequence that did not play, in words for the screen.
    public static func error(for outcome: PlayOutcome) -> RemoteError? {
        guard let failure = outcome.failure else { return nil }
        let left = outcome.leftOn.map { " Music is on \"\($0.title)\" from \"\($0.album)\"." } ?? ""
        switch failure {
        case .musicDidNotStart: return RemoteError(.playFailed, "Music did not start playing.")
        case .wrongAlbum: return RemoteError(.wrongTrack, "Music started another album than the one chosen." + left)
        case .wrongTrack: return RemoteError(.wrongTrack, "The track Music reached is not the one chosen." + left)
        case .skipNotActedOn: return RemoteError(.playFailed, "Music did not act on a skip, sent twice." + left)
        case .noSound: return RemoteError(.playFailed, "Music says it is playing and the track has not begun." + left)
        case .replaced: return RemoteError(.replaced, "Another choice took this one's place.")
        case .tookTooLong: return RemoteError(.playFailed, "Music took too long, and the helper stopped waiting." + left)
        case .emptyPlaylist: return RemoteError(.playFailed, "That playlist has no tracks to play.")
        }
    }

    private func remote<Value>(_ body: () throws -> Value) throws -> Value {
        do {
            return try body()
        } catch let error as RemoteError {
            throw error
        } catch let error as MusicError {
            throw RemoteError(error)
        }
    }
}

/// Keeps the helper's searches within what Apple's search service allows, about 20 a minute.
public struct SearchLimiter: Sendable {
    public let limit: Int
    public let window: Double
    private var times: [Double] = []

    public init(limit: Int = 20, window: Double = 60) {
        self.limit = limit
        self.window = window
    }

    /// Nil when the search may go out now, and it is then counted. Otherwise the seconds to wait.
    public mutating func admit(at now: Double) -> Int? {
        times.removeAll { now - $0 >= window }
        if times.count < limit {
            times.append(now)
            return nil
        }
        return max(1, Int((window - (now - times[0])).rounded(.up)))
    }
}

/// The helper's recent answers from the search service, so that the same question is not asked twice
/// in a few minutes.
public struct RecentAnswers<Value: Sendable>: Sendable {
    public let capacity: Int
    public let lifetime: Double
    private var entries: [(key: String, at: Double, value: Value)] = []

    public init(capacity: Int = 40, lifetime: Double = 300) {
        self.capacity = capacity
        self.lifetime = lifetime
    }

    public mutating func value(for key: String, at now: Double) -> Value? {
        entries.removeAll { now - $0.at >= lifetime }
        return entries.first { $0.key == key }?.value
    }

    public mutating func keep(_ value: Value, for key: String, at now: Double) {
        entries.removeAll { $0.key == key }
        entries.append((key, now, value))
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }
}
