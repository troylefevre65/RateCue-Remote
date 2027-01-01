// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Everything a handset shows, as one value. The helper sends it whole whenever it changes.
public struct RemoteState: Equatable, Sendable {
    public struct Music: Equatable, Sendable {
        public var running: Bool
        /// False when macOS has refused the helper control of Music.
        public var allowed: Bool
        public var player: PlayerState
        public var volume: Int?
        /// The level that Music gives the track by itself, in percent, by RateCue's status: 100 leaves
        /// the samples alone. Nil without a track, and when RateCue gives none.
        public var soundCheckLevel: Int?
        /// True while a station plays, as far as the helper knows: `StationWatch` has it.
        public var station = false
        /// True while Music's shuffle is on. Nil when Music was not read.
        public var shuffle: Bool?
        /// How Music's repeat stands. Nil when Music was not read.
        public var repeats: SongRepeat?
        /// True while Music is not open and this helper opens it when a remote asks: `openMusic`.
        public var canOpen = false
    }

    public struct Track: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var album: String
        public var duration: Double?
        public var position: Double?
        /// When `position` was read. The handset works the position out from the two and the state.
        public var positionAt: Date
        public var fromCatalog: Bool
        /// What to ask `artwork` for. It changes when the track does.
        public var artwork: String
        /// Whether the track is a favourite of the listener's. Nil when Music did not say.
        public var favorite: Bool?
    }

    /// The format, from RateCue's status and from nowhere else.
    public struct Format: Equatable, Sendable {
        public var available: Bool
        public var text: String?
        public var rateHz: Int?
        public var bitDepth: Int?
        public var lossy = false
        public var dolbyAtmos = false
        public var level: String?
        public var confirmed = false
        public var certainty: String?
    }

    public struct Device: Equatable, Sendable {
        public var rateHz: Int
        public var bitDepth: Int?
        public var switching: Bool
        /// Whether it is as the track wants it, by RateCue's word, and RateCue's sentence for it.
        /// Nothing here works that out: the two formats can differ with nothing wrong.
        public var match: String?
        public var matchText: String?
    }

    /// Music came to a track and does not play it, in words for the screen: `RemoteCore.Standstill`
    /// finds it.
    public struct Standstill: Equatable, Sendable {
        public var text: String
        /// True once Music has gone on and nobody asked for it, for some seconds.
        public var over = false
    }

    public var at: Date
    public var music: Music
    /// How the track was mastered, by RateCue's status. Nil without a track, and when RateCue gives none.
    public var master: RateCueStatus.Master?
    public var track: Track?
    public var format: Format
    public var next: RateCueStatus.Upcoming?
    public var device: Device?
    public var notices: [String]
    public var standstill: Standstill?

    /// True when a listener would see no difference: nothing changed but the clock, and the position
    /// is about where the passing of time alone would have put it. `PlaceTold` has what about means.
    public func looksTheSame(as earlier: RemoteState) -> Bool {
        guard music == earlier.music, master == earlier.master, format == earlier.format, next == earlier.next, device == earlier.device,
              notices == earlier.notices, standstill == earlier.standstill else { return false }
        switch (track, earlier.track) {
        case (nil, nil): return true
        case let (now?, before?):
            var a = now, b = before
            a.position = nil
            b.position = nil
            a.positionAt = b.positionAt
            guard a == b else { return false }
            guard let off = isAhead(of: earlier) else { return now.position == before.position }
            return abs(off) <= PlaceTold.far
        default: return false
        }
    }

    /// How many seconds further on the track is than a remote has it that was told `earlier` and counts on from there. Less than 0
    /// where it is behind that. Nil where one of the two has no position.
    public func isAhead(of earlier: RemoteState) -> Double? {
        guard let track, let before = earlier.track, let position = track.position, let was = before.position else { return nil }
        let elapsed = music.player == .playing ? track.positionAt.timeIntervalSince(before.positionAt) : 0
        return position - (was + elapsed)
    }

    public var json: [String: Any] {
        var music: [String: Any] = ["running": self.music.running, "allowed": self.music.allowed, "player": self.music.player.rawValue]
        if let volume = self.music.volume { music["volume"] = volume }
        if let level = self.music.soundCheckLevel { music["soundCheckLevel"] = level }
        if self.music.station { music["station"] = true }
        if let shuffle = self.music.shuffle { music["shuffle"] = shuffle }
        if let repeats = self.music.repeats { music["repeat"] = repeats.rawValue }
        if self.music.canOpen { music["canOpen"] = true }
        var state: [String: Any] = ["at": Messages.stamp(at), "music": music, "notices": notices]
        if let master {
            var fields: [String: Any] = ["loudness": master.loudness]
            if let loudestPassage = master.loudestPassage { fields["loudestPassage"] = loudestPassage }
            if let truePeak = master.truePeak { fields["truePeak"] = truePeak }
            state["master"] = fields
        }
        if let track {
            var fields: [String: Any] = [
                "title": track.title, "artist": track.artist, "album": track.album,
                "positionAt": Messages.stamp(track.positionAt), "from": track.fromCatalog ? "catalog" : "library",
                "artwork": track.artwork
            ]
            if let duration = track.duration { fields["duration"] = duration }
            if let position = track.position { fields["position"] = position }
            if let favorite = track.favorite { fields["favorite"] = favorite }
            state["track"] = fields
        }
        var format: [String: Any] = ["available": self.format.available]
        if self.format.available {
            format["lossy"] = self.format.lossy
            format["dolbyAtmos"] = self.format.dolbyAtmos
            format["confirmed"] = self.format.confirmed
            if let text = self.format.text { format["text"] = text }
            if let rateHz = self.format.rateHz { format["rateHz"] = rateHz }
            if let bitDepth = self.format.bitDepth { format["bitDepth"] = bitDepth }
            if let level = self.format.level { format["level"] = level }
            if let certainty = self.format.certainty { format["certainty"] = certainty }
        }
        state["format"] = format
        if let next {
            var fields: [String: Any] = ["stage": next.stage, "dolbyAtmos": next.dolbyAtmos]
            if let rateHz = next.rateHz { fields["rateHz"] = rateHz }
            if let bitDepth = next.bitDepth { fields["bitDepth"] = bitDepth }
            state["next"] = fields
        }
        if let device {
            var fields: [String: Any] = ["rateHz": device.rateHz, "switching": device.switching]
            if let bitDepth = device.bitDepth { fields["bitDepth"] = bitDepth }
            if let match = device.match { fields["match"] = match }
            if let matchText = device.matchText { fields["matchText"] = matchText }
            state["device"] = fields
        }
        if let standstill { state["standstill"] = ["text": standstill.text, "over": standstill.over] }
        return state
    }
}

public enum StateBuilder {
    /// Puts what Music says and what RateCue's status says into one state. `rateCue` is nil when
    /// RateCue is not running or its status is not to be trusted, and the state then has no format.
    ///
    /// `stuckIsConfirmed` is false when Music has only just been seen "paused" with nothing loaded.
    /// It passes through that state for a moment as it quits, and the notice is for a Music that
    /// stays there. `opensMusic` is true for a helper that opens Music when a remote asks. `standstill`
    /// is what there is to tell of a track that Music came to and did not play. `station` is true where the
    /// helper has it that a station plays, and `levelIsUnsettled` where its track has just begun, so that the level
    /// RateCue gives may not be that track's: the remotes are told of none then. `readAt` is when Music gave the
    /// position, and `now` where nobody says.
    public static func make(
        music: Result<NowPlaying, MusicError>, rateCue: RateCueStatus?, now: Date, readAt: Date? = nil, stuckIsConfirmed: Bool = true, showsAnAlert: Bool = false,
        opensMusic: Bool = false, standstill: RemoteState.Standstill? = nil, station: Bool = false, levelIsUnsettled: Bool = false
    ) -> RemoteState {
        var notices: [String] = []
        if showsAnAlert { notices.append("musicShowsAlert") }
        var playing: NowPlaying?
        var musicState = RemoteState.Music(running: true, allowed: true, player: .stopped, volume: nil)
        switch music {
        case let .success(now):
            playing = now
            musicState.player = now.state
            musicState.volume = now.volume
            musicState.shuffle = now.shuffle
            musicState.repeats = now.repeats
        case .failure(.notRunning):
            musicState.running = false
            musicState.canOpen = opensMusic
        case .failure(.notAllowed): musicState.allowed = false
        case .failure: notices.append("musicNotAnswering")
        }

        var track: RemoteState.Track?
        if let info = playing?.track {
            track = RemoteState.Track(
                title: info.title, artist: info.artist, album: info.album, duration: info.duration,
                position: playing?.position, positionAt: readAt ?? now, fromCatalog: info.fromCatalog,
                artwork: "track-\(info.databaseID)", favorite: info.favorite
            )
            musicState.station = station
        }

        var format = RemoteState.Format(available: false)
        var device: RemoteState.Device?
        var master: RateCueStatus.Master?
        if let rateCue {
            format = RemoteState.Format(
                available: true, text: rateCue.text, rateHz: rateCue.rateHz, bitDepth: rateCue.bitDepth,
                lossy: rateCue.lossy, dolbyAtmos: rateCue.dolbyAtmos, level: rateCue.level,
                confirmed: rateCue.confirmed, certainty: rateCue.certainty
            )
            if let rateHz = rateCue.deviceRateHz {
                device = RemoteState.Device(
                    rateHz: rateHz, bitDepth: rateCue.deviceBitDepth, switching: rateCue.switchesDevice,
                    match: rateCue.deviceMatch, matchText: rateCue.deviceMatchText
                )
            }
            if track != nil {
                if !(station && levelIsUnsettled) { musicState.soundCheckLevel = rateCue.soundCheckLevel }
                master = rateCue.master
            }
            if rateCue.switchesDevice, !rateCue.otherRateSwitchers.isEmpty { notices.append("otherRateSwitcher") }
            if !rateCue.logHelperRunning { notices.append("logHelperNotRunning") }
        } else {
            notices.append("ratecueNotRunning")
        }

        if let volume = musicState.volume {
            if volume == 0 { notices.append("musicVolumeZero") } else if volume < 100 { notices.append("musicVolumeBelowFull") }
        }
        if let playing, MusicFitness.looksStuck(playing), stuckIsConfirmed { notices.append("musicNotResponding") }

        // RateCue's menu gives the next track's format only while Music plays, and so does the remote.
        let next = musicState.player == .playing ? rateCue?.next : nil
        return RemoteState(
            at: now, music: musicState, master: master, track: track, format: format, next: next, device: device,
            notices: notices.sorted(), standstill: standstill
        )
    }
}

/// Whether Music is fit to be told to play. The trials of Dec 21, 2026 found two states in which it
/// is not: its own volume at 0, where it does not start, and "paused" with no current track, where
/// stop and play do nothing.
public enum MusicFitness {
    /// What a handset is told of a Music that stands in an alert of its own.
    public static let alertWords = "Music is showing a message on the Mac's screen, and plays nothing until it is answered there."

    /// Throws when Music is showing an alert, before anything that plays is sent to it. A Music that
    /// stands in one keeps what it is sent and acts on all of it when the alert is closed: on
    /// Dec 24, 2026, on the Hi-Fi Mac, that was 13 plays and 2 stops, nearly two hours late.
    public static func checkForAnAlert(_ music: any MusicControlling) throws {
        if music.showsAnAlert { throw RemoteError(.playFailed, alertWords + " Nothing was sent to Music.") }
    }

    public static func checkTheVolume(_ now: NowPlaying) throws {
        guard now.volume == 0 else { return }
        throw RemoteError(.musicVolumeZero, "Music's own volume is at 0, and Music does not start playing there. Set it to 100%.")
    }

    public static func looksStuck(_ now: NowPlaying) -> Bool {
        now.state == .paused && now.track == nil
    }

    /// Throws the protocol's error when Music is in one of the two states. For the second it sends
    /// stop once first: a Music that is merely paused with nothing loaded then reads as stopped.
    /// It returns what Music said of itself, so that whoever asked need not ask again.
    @discardableResult
    public static func check(_ music: any MusicControlling) throws -> NowPlaying {
        try checkForAnAlert(music)
        var now = try music.nowPlaying()
        try checkTheVolume(now)
        guard looksStuck(now) else { return now }
        try music.stopWhatLooksStuck()
        now = try music.nowPlaying()
        if looksStuck(now) {
            throw RemoteError(
                .musicNotResponding,
                "Music is paused with nothing loaded and does not act on play. In the trials, playing a track of the library in Music itself brought it back."
            )
        }
        return now
    }
}
