// SPDX-License-Identifier: GPL-3.0-only
import Foundation
@testable import RemoteCore

/// A stand-in for Music and for the clock, behaving as Music 1.7.3 did in the trials of Dec 21, 2026:
/// a link sets the album that `play` will start, and takes a moment to do so; until then `play` does
/// nothing, as it does nothing while a track is playing; Music says "playing" before the position moves; a skip changes the
/// track a moment after it is sent, or not at all when Music does not act on it.
final class FakeMusic: MusicControlling, Pacing {
    struct Album {
        let title: String
        let tracks: [String]
    }

    struct Refusal: Error {}

    // How this Music behaves.
    var albums: [String: Album] = [:]
    var linkTakes = 0.4
    var startTakes = 0.1
    var skipTakes = 0.3
    var buffering = 1.2
    /// Which skip commands, counted from 1, Music does not act on.
    var skipsNotActedOn: Set<Int> = []
    /// How many links Music takes no notice of, staying on the page it shows.
    var linksNotActedOn = 0
    /// A command this Music answers with an error, such as "next".
    var refuses: String?

    // What it is doing.
    private(set) var clock = 0.0
    private(set) var state = PlayerState.stopped
    private(set) var commands: [String] = []
    /// The album `play` starts: the one on the page Music shows.
    var shown: Album?
    private var current: (album: Album, index: Int, since: Double)?
    private var skipCommands = 0
    private var pending: [(at: Double, change: () -> Void)] = []

    /// Starts this Music playing `album`, as when the listener already has something on.
    func startPlaying(_ album: Album) {
        shown = album
        state = .playing
        current = (album, 0, clock - 60)
    }

    // MARK: Pacing

    func now() -> Double { clock }

    func sleep(_ seconds: Double) {
        clock += seconds
        let due = pending.filter { $0.at <= clock }.sorted { $0.at < $1.at }
        pending.removeAll { $0.at <= clock }
        due.forEach { $0.change() }
    }

    // MARK: MusicControlling

    func nowPlaying() throws -> NowPlaying {
        try note("now")
        guard let current else { return NowPlaying(state: state) }
        let position = state == .playing ? max(0, clock - current.since - buffering) : 0
        let albumNumber = albums.values.map(\.title).sorted().firstIndex(of: current.album.title) ?? 9
        return NowPlaying(state: state, position: position, track: TrackInfo(
            title: current.album.tracks[current.index], artist: "", album: current.album.title,
            databaseID: (albumNumber + 1) * 1_000 + current.index
        ))
    }

    func openLocation(_ link: MusicLink) throws {
        try note("open \(link.text)")
        if linksNotActedOn > 0 {
            linksNotActedOn -= 1
            return
        }
        guard let album = albums[link.text] else { return }
        // Music leaves the page it showed at once, and has nothing to play until the new one has loaded.
        shown = nil
        pending.append((clock + linkTakes, { self.shown = album }))
    }

    func stop() throws {
        try note("stop")
        state = .stopped
        current = nil
    }

    func play() throws {
        try note("play")
        guard state != .playing else { return }
        pending.append((clock + startTakes, {
            guard let album = self.shown else { return }
            self.state = .playing
            self.current = (album, 0, self.clock)
        }))
    }

    func pause() throws {
        try note("pause")
        if state == .playing { state = .paused }
    }

    func nextTrack() throws {
        try note("next")
        skipCommands += 1
        guard !skipsNotActedOn.contains(skipCommands) else { return }
        pending.append((clock + skipTakes, {
            guard let current = self.current, current.index + 1 < current.album.tracks.count else { return }
            self.current = (current.album, current.index + 1, self.clock)
        }))
    }

    /// The commands sent, without the questions about what is playing.
    var sent: [String] { commands.filter { $0 != "now" } }

    private func note(_ command: String) throws {
        commands.append(command)
        if let refuses, command.hasPrefix(refuses) { throw Refusal() }
    }
}
