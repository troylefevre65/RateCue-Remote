// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Music, with every call to it timed. A call that Music is slow to answer, or leaves unanswered,
/// is reported with what was asked. The helper writes each to its log, which until Dec 22, 2026
/// said that Music had not answered and not which question it had left.
///
/// It also remembers whether Music answered the last call. Music is asked from one thread, the one
/// that talks to it. `leftUnanswered` may be read from any thread.
///
/// And it holds what somebody asked for against the time that has gone by, once more before the first
/// thing that changes something in Music: `beforeTheFirstChange`.
public final class TimedMusic: MusicControlling {
    /// A call to Music that took `TimedMusic.slowAfter` seconds or more, or that Music left unanswered.
    public struct SlowCall: Equatable, Sendable {
        /// What was asked, in a few words that name no track.
        public let what: String
        public let seconds: Double
        /// False when Music gave no answer in the time it is allowed.
        public let answered: Bool

        public init(what: String, seconds: Double, answered: Bool) {
            self.what = what
            self.seconds = seconds
            self.answered = answered
        }

        /// The line for the helper's log.
        public var line: String {
            let time = String(format: "%.1f", seconds)
            return answered ? "Music was slow, \(time) seconds: \(what)." : "Music gave no answer in \(time) seconds: \(what)."
        }
    }

    public static let slowAfter = 2.0

    /// True from a call that Music left unanswered until the next call it answers, with a value or
    /// with an error of its own. A Music that is not answering still takes what it is sent, and
    /// acts on all of it at once when it comes back: on Dec 22, 2026 it was silent for 67 seconds
    /// and then answered everything sent meanwhile within one second. So the helper sends it
    /// nothing but the question about what is playing until that question is answered.
    public var leftUnanswered: Bool {
        lock.lock()
        defer { lock.unlock() }
        return unanswered
    }

    private let lock = NSLock()
    private var unanswered = false

    private func note(unanswered value: Bool) {
        lock.lock()
        unanswered = value
        lock.unlock()
    }

    /// Asked before the first thing that a command changes in Music, and let go once that may be sent. It throws
    /// where it is too late for the command, and then nothing of it is sent. A command begins with
    /// questions, and Music can take seconds over those: how many tracks a playlist has, for one. Set
    /// for a command when its turn has come, and taken away when it is through. On the thread that talks to Music.
    ///
    /// One change does not let it go: the stop for a Music that looks stuck, which comes before those questions.
    public var beforeTheFirstChange: (() throws -> Void)?

    /// The same as `timed`, for what changes something in Music.
    private func change<T>(_ what: String, _ work: () throws -> T) throws -> T {
        try beforeTheFirstChange?()
        beforeTheFirstChange = nil
        return try timed(what, work)
    }

    private let music: any MusicControlling
    private let clock: () -> Double
    private let report: (SlowCall) -> Void

    /// `report` is called on the thread that asked, straight after the call it is about.
    public init(_ music: any MusicControlling, clock: @escaping () -> Double, report: @escaping (SlowCall) -> Void) {
        self.music = music
        self.clock = clock
        self.report = report
    }

    /// Runs `work`, which asks Music for `what`, and reports it when it was slow or unanswered.
    public func timed<T>(_ what: String, _ work: () throws -> T) throws -> T {
        let began = clock()
        do {
            let value = try work()
            note(unanswered: false)
            let took = clock() - began
            if took >= Self.slowAfter { report(SlowCall(what: what, seconds: took, answered: true)) }
            return value
        } catch {
            let took = clock() - began
            if error as? MusicError == .timedOut {
                note(unanswered: true)
                report(SlowCall(what: what, seconds: took, answered: false))
            } else {
                // An error of Music's own is an answer. Music not running, or macOS not letting the
                // helper ask, is told to the client in its own words and is not a silence.
                note(unanswered: false)
                if took >= Self.slowAfter { report(SlowCall(what: what, seconds: took, answered: true)) }
            }
            throw error
        }
    }

    // MARK: MusicControlling

    public func nowPlaying() throws -> NowPlaying { try timed("what is playing") { try music.nowPlaying() } }
    public func openLocation(_ link: MusicLink) throws { try change("open a link") { try music.openLocation(link) } }
    public func stop() throws { try change("stop") { try music.stop() } }

    /// Held against the time as every change is, and the check stays for the change that follows. This stop comes
    /// before a command's questions, and it is over those that Music can take seconds.
    public func stopWhatLooksStuck() throws {
        try beforeTheFirstChange?()
        try timed("stop") { try music.stopWhatLooksStuck() }
    }
    public func play() throws { try change("play") { try music.play() } }
    public func pause() throws { try change("pause") { try music.pause() } }
    public func nextTrack() throws { try change("next track") { try music.nextTrack() } }
    public func playPause() throws { try change("play or pause") { try music.playPause() } }
    public func backTrack() throws { try change("back") { try music.backTrack() } }
    public func previousTrack() throws { try change("previous track") { try music.previousTrack() } }
    public func seek(to seconds: Double) throws { try change("a new position") { try music.seek(to: seconds) } }
    public func setVolume(_ percent: Int) throws { try change("a new volume") { try music.setVolume(percent) } }
    public func setShuffle(_ on: Bool) throws { try change(on ? "shuffle on" : "shuffle off") { try music.setShuffle(on) } }
    public func setRepeat(_ mode: SongRepeat) throws { try change("repeat \(mode.rawValue)") { try music.setRepeat(mode) } }
    public func setFavorite(_ on: Bool, ofTrack databaseID: Int) throws -> Bool {
        try change(on ? "favourite on" : "favourite off") { try music.setFavorite(on, ofTrack: databaseID) }
    }

    public var windowAllowed: Bool { music.windowAllowed }
    public var showsAnAlert: Bool { music.showsAnAlert }
    public func playNext(_ item: NextItem) throws { try change("play next") { try music.playNext(item) } }

    public func addable(trackWithDatabaseID databaseID: Int) throws -> AddableTrack {
        try timed("the library, for a track to add") { try music.addable(trackWithDatabaseID: databaseID) }
    }

    public func look(intoPlaylist playlistID: String, forTrack persistentID: String?) throws -> PlaylistLook {
        try timed("a playlist, for a track to add") { try music.look(intoPlaylist: playlistID, forTrack: persistentID) }
    }

    public func addToPlaylist(_ playlistID: String, track persistentID: String?, whilePlaying databaseID: Int) throws -> PlaylistAddition {
        try change("add to a playlist") { try music.addToPlaylist(playlistID, track: persistentID, whilePlaying: databaseID) }
    }

    public func addToLibrary(trackWithDatabaseID databaseID: Int) throws -> LibraryAddition {
        try change("add to the library") { try music.addToLibrary(trackWithDatabaseID: databaseID) }
    }

    public func userPlaylists() throws -> [LibraryEntry] { try timed("the playlists") { try music.userPlaylists() } }

    public func playLibraryTrack(persistentID: String) throws {
        try change("play a track of the library") { try music.playLibraryTrack(persistentID: persistentID) }
    }

    public func playPlaylist(persistentID: String) throws {
        try change("play a playlist") { try music.playPlaylist(persistentID: persistentID) }
    }

    public func libraryTracks() throws -> [LibraryTrack] { try timed("the library") { try music.libraryTracks() } }

    public func playlistTracks(persistentID: String) throws -> PlaylistContents {
        try timed("the tracks of a playlist") { try music.playlistTracks(persistentID: persistentID) }
    }

    public func playPlaylistTrack(playlistID: String, trackID: String, index: Int) throws {
        try change("play a playlist from one of its tracks") {
            try music.playPlaylistTrack(playlistID: playlistID, trackID: trackID, index: index)
        }
    }

    public func tracksToPlay(for reference: ItemReference) throws -> Int {
        try timed("the tracks of what was chosen") { try music.tracksToPlay(for: reference) }
    }
}
