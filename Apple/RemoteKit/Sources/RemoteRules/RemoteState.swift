// SPDX-License-Identifier: GPL-3.0-only

public enum Player: String, Sendable {
    case stopped, playing, paused
    /// Fast forwarding, rewinding, or a state this build does not know.
    case other
}

/// Music's repeat, a setting of Music's own that stays as it was last set: nothing again, the one
/// track again and again, or everything that plays again from its top.
public enum MusicRepeat: String, Sendable {
    case off, one, all

    /// The setting a tap on its mark asks for: from nothing to everything, to the one track, and to
    /// nothing again.
    public var next: MusicRepeat {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}

/// Whether the device has the playing track's format, as RateCue says it. The two may differ with nothing wrong, as while RateCue
/// holds the device ready for a better stream of the track. So nothing here compares the one with the other.
public enum DeviceMatch: String, Sendable {
    case matches
    /// The device has another format, and RateCue does not mean it to.
    case differs
    /// The device has another format because RateCue holds it there or leaves it so.
    case onPurpose
}

/// What the helper asks a remote to say in words. A notice this build does not know is kept and not
/// shown.
public enum Notices {
    public static let rateCueNotRunning = "ratecueNotRunning"
    public static let musicVolumeBelowFull = "musicVolumeBelowFull"
    public static let musicVolumeZero = "musicVolumeZero"
    /// Music is "paused" with nothing loaded, and does not act on play.
    public static let musicNotResponding = "musicNotResponding"
    /// Music did not answer the helper's question, or answered in a way the helper could not use.
    public static let musicNotAnswering = "musicNotAnswering"
    /// Music shows an alert of its own on the Mac's screen. It plays nothing while one stands, and the
    /// helper sends it nothing that plays.
    public static let musicShowsAlert = "musicShowsAlert"
    public static let otherRateSwitcher = "otherRateSwitcher"
    public static let logHelperNotRunning = "logHelperNotRunning"
}

/// Everything a remote shows, as one value. The helper sends it whole whenever it changes.
///
/// The format in it is RateCue's, as the helper read it from RateCue's status. Nothing here works
/// one out.
public struct RemoteState: Equatable, Sendable {
    public struct Music: Equatable, Sendable {
        public var running: Bool
        /// False when macOS has refused the helper control of Music.
        public var allowed: Bool
        public var player: Player
        public var volume: Int?
        /// What Music multiplies the playing track's samples by to even out its loudness, in percent, as RateCue reads it in Music's
        /// log: 58 where every sample is multiplied by 0.58, 129 where a quiet track is turned up, and 100 where the samples are left
        /// alone. `volume` does not show it. Nil with no track, from a helper up to 0.3.13, and where RateCue does not say, as up to
        /// its 0.10.2.
        public var soundCheckLevel: Int?
        /// True while a station plays, as far as the helper knows: one that a remote began, and not one begun at the Mac. False from a
        /// helper up to 0.3.17.
        public var station: Bool
        /// Music's own shuffle, on or off: a setting that stays as it was last set. Nil when Music was
        /// not read, and from a helper built before the state said it. Nil is not off.
        public var shuffle: Bool?
        /// Music's own repeat. At `one` a track that ends begins again, whatever was chosen. Nil when
        /// Music was not read, and from a helper whose state does not say it. Nil is not off.
        public var repeats: MusicRepeat?
        /// True from a helper that opens Music when it is asked to, where Music is closed. One built before that does not say it,
        /// and a remote then offers nothing of the kind.
        public var canOpen: Bool

        public init(
            running: Bool, allowed: Bool = true, player: Player, volume: Int? = nil, soundCheckLevel: Int? = nil, station: Bool = false,
            shuffle: Bool? = nil, repeats: MusicRepeat? = nil, canOpen: Bool = false
        ) {
            self.running = running
            self.allowed = allowed
            self.player = player
            self.volume = volume
            self.soundCheckLevel = soundCheckLevel
            self.station = station
            self.shuffle = shuffle
            self.repeats = repeats
            self.canOpen = canOpen
        }
    }

    public struct Track: Equatable, Sendable {
        public var title: String
        public var artist: String
        public var album: String
        public var duration: Double?
        public var position: Double?
        /// When `position` was read, by the helper's clock.
        public var positionAtMillis: Int?
        public var fromCatalog: Bool
        /// What to ask `artwork` for. It changes when the track does.
        public var artwork: String?
        /// Whether the listener has marked the track as a favorite, with Music's star. Nil when Music
        /// did not say, and from a helper whose state does not have it: there is then no star.
        public var favorite: Bool?

        public init(
            title: String, artist: String = "", album: String = "", duration: Double? = nil, position: Double? = nil,
            positionAtMillis: Int? = nil, fromCatalog: Bool = false, artwork: String? = nil, favorite: Bool? = nil
        ) {
            self.title = title
            self.artist = artist
            self.album = album
            self.duration = duration
            self.position = position
            self.positionAtMillis = positionAtMillis
            self.fromCatalog = fromCatalog
            self.artwork = artwork
            self.favorite = favorite
        }
    }

    public struct Format: Equatable, Sendable {
        /// False when RateCue is not running or its status is stale. There is then no format.
        public var available: Bool
        /// The format in RateCue's form, such as `96 kHz / 24-bit`, with `≈` before an estimate.
        public var text: String?
        public var rateHz: Int?
        public var bitDepth: Int?
        public var lossy: Bool
        public var dolbyAtmos: Bool
        /// RateCue's `certaintyLevel`, such as `decoderConfirmed`.
        public var level: String?
        /// True for the levels RateCue shows as confirmed.
        public var confirmed: Bool
        /// RateCue's `certainty`, in its own words.
        public var certainty: String?

        public init(
            available: Bool, text: String? = nil, rateHz: Int? = nil, bitDepth: Int? = nil, lossy: Bool = false, dolbyAtmos: Bool = false,
            level: String? = nil, confirmed: Bool = false, certainty: String? = nil
        ) {
            self.available = available
            self.text = text
            self.rateHz = rateHz
            self.bitDepth = bitDepth
            self.lossy = lossy
            self.dolbyAtmos = dolbyAtmos
            self.level = level
            self.confirmed = confirmed
            self.certainty = certainty
        }

        public static let none = Format(available: false)
    }

    public struct Upcoming: Equatable, Sendable {
        /// RateCue's stage: `prebuffered` or `queued`.
        public var stage: String
        /// Nil for a Dolby Atmos item.
        public var rateHz: Int?
        public var bitDepth: Int?
        public var dolbyAtmos: Bool

        public init(stage: String, rateHz: Int? = nil, bitDepth: Int? = nil, dolbyAtmos: Bool = false) {
            self.stage = stage
            self.rateHz = rateHz
            self.bitDepth = bitDepth
            self.dolbyAtmos = dolbyAtmos
        }
    }

    public struct Device: Equatable, Sendable {
        public var rateHz: Int
        public var bitDepth: Int?
        /// True while RateCue is set to switch the device to each track's format.
        public var switching: Bool
        /// Nil where RateCue does not say, as with an estimate and with nothing playing, from a RateCue up to 0.11.0, and from a helper
        /// up to 0.3.14. Nil is not a match.
        public var match: DeviceMatch?
        /// RateCue's words for it, those of the Status line in its menu, such as `Device matches the track format`.
        public var matchText: String?

        public init(rateHz: Int, bitDepth: Int? = nil, switching: Bool = false, match: DeviceMatch? = nil, matchText: String? = nil) {
            self.rateHz = rateHz
            self.bitDepth = bitDepth
            self.switching = switching
            self.match = match
            self.matchText = matchText
        }
    }

    /// Music came to a track by itself and does not play it, as after Apple's store has refused it one.
    public struct Standstill: Equatable, Sendable {
        /// The helper's words for it, which are shown as they come.
        public var text: String
        /// True once Music plays again. The words then say that it went on, and are no warning.
        public var over: Bool

        public init(text: String, over: Bool = false) {
            self.text = text
            self.over = over
        }
    }

    /// How the playing track was mastered, as Music's log has it and RateCue reads it there.
    public struct Master: Equatable, Sendable {
        /// How loud it is over its whole length, in LUFS: -6 for one of the loudest, -16 and less for one with room for its peaks.
        public var loudness: Double
        /// Its highest true peak, in decibels from full scale. That of a loud master stands above it at times. Nil where it is not known.
        public var truePeak: Double?
        /// How loud its loudest three seconds are, in LUFS. Nil where that is not known.
        public var loudestPassage: Double?

        public init(loudness: Double, truePeak: Double? = nil, loudestPassage: Double? = nil) {
            self.loudness = loudness
            self.truePeak = truePeak
            self.loudestPassage = loudestPassage
        }
    }

    /// When the helper made this state, by the helper's clock.
    public var atMillis: Int?
    public var music: Music
    /// Nil with no track, and from a helper or a RateCue that does not say, as RateCue up to 0.11.3.
    public var master: Master?
    /// Nil when Music has no current track.
    public var track: Track?
    public var format: Format
    /// What Music has prepared to play next, when RateCue has it.
    public var next: Upcoming?
    /// The device's format, when RateCue has a device chosen.
    public var device: Device?
    public var notices: [String]
    /// Why nothing is heard, for as long as Music stands at a track that it does not play. Nil at every other time, and from a helper
    /// up to 0.3.16, which does not look for it.
    public var standstill: Standstill?

    public init(
        atMillis: Int? = nil, music: Music, master: Master? = nil, track: Track? = nil, format: Format = .none, next: Upcoming? = nil,
        device: Device? = nil, notices: [String] = [], standstill: Standstill? = nil
    ) {
        self.atMillis = atMillis
        self.music = music
        self.master = master
        self.track = track
        self.format = format
        self.next = next
        self.device = device
        self.notices = notices
        self.standstill = standstill
    }

    public func says(_ notice: String) -> Bool { notices.contains(notice) }

    /// What Music turns the playing track down or up to by itself, in percent. Nil where it leaves the track alone and where nobody
    /// says. Nil too while Music does not play: RateCue gives no format then, and this stands beside the format.
    public var turnedTo: Int? { music.player == .playing && music.soundCheckLevel != 100 ? music.soundCheckLevel : nil }

    /// How the playing track was mastered. Nil while Music does not play, for the same reason.
    public var mastered: Master? { music.player == .playing ? master : nil }
}

extension RemoteState {
    /// Reads the `state` of an event or a reply. Nil when it is not one.
    init?(_ fields: JSONObject) {
        guard let music = fields.part("music") else { return nil }
        self.init(
            atMillis: Stamp.millis(fields.text("at")),
            music: Music(
                running: music.flag("running") ?? false,
                allowed: music.flag("allowed") ?? true,
                player: music.text("player").flatMap(Player.init(rawValue:)) ?? .other,
                volume: music.whole("volume"),
                soundCheckLevel: music.whole("soundCheckLevel"),
                station: music.flag("station") ?? false,
                shuffle: music.flag("shuffle"),
                repeats: music.text("repeat").flatMap(MusicRepeat.init(rawValue:)),
                canOpen: music.flag("canOpen") ?? false
            ),
            master: fields.part("master").flatMap(Master.init),
            track: fields.part("track").map(Track.init),
            format: fields.part("format").map(Format.init) ?? .none,
            next: fields.part("next").flatMap(Upcoming.init),
            device: fields.part("device").flatMap(Device.init),
            notices: (fields.list("notices") ?? []).compactMap(\.asText),
            standstill: fields.part("standstill").flatMap(Standstill.init)
        )
    }
}

extension RemoteState.Standstill {
    /// Nil where there are no words to show.
    init?(_ fields: JSONObject) {
        guard let text = fields.text("text"), !text.isBlank else { return nil }
        self.init(text: text, over: fields.flag("over") ?? false)
    }
}

extension RemoteState.Master {
    /// Nil where the loudness is none that a track can have. The way it is measured counts nothing below -70 LUFS.
    init?(_ fields: JSONObject) {
        guard let loudness = fields.number("loudness"), loudness > -70, loudness < 0 else { return nil }
        self.init(loudness: loudness, truePeak: fields.number("truePeak"), loudestPassage: fields.number("loudestPassage"))
    }
}

extension RemoteState.Track {
    init(_ fields: JSONObject) {
        self.init(
            title: fields.text("title") ?? "",
            artist: fields.text("artist") ?? "",
            album: fields.text("album") ?? "",
            duration: fields.number("duration").flatMap { $0 > 0 ? $0 : nil },
            position: fields.number("position").flatMap { $0 >= 0 ? $0 : nil },
            positionAtMillis: Stamp.millis(fields.text("positionAt")),
            fromCatalog: fields.text("from") == "catalog",
            artwork: fields.text("artwork")?.nonEmpty,
            favorite: fields.flag("favorite")
        )
    }
}

extension RemoteState.Format {
    init(_ fields: JSONObject) {
        guard fields.flag("available") == true else {
            self = .none
            return
        }
        self.init(
            available: true,
            text: fields.text("text")?.nonEmpty,
            rateHz: fields.whole("rateHz"),
            bitDepth: fields.whole("bitDepth"),
            lossy: fields.flag("lossy") ?? false,
            dolbyAtmos: fields.flag("dolbyAtmos") ?? false,
            level: fields.text("level"),
            confirmed: fields.flag("confirmed") ?? false,
            certainty: fields.text("certainty")?.nonEmpty
        )
    }
}

extension RemoteState.Upcoming {
    init?(_ fields: JSONObject) {
        guard let stage = fields.text("stage") else { return nil }
        self.init(stage: stage, rateHz: fields.whole("rateHz"), bitDepth: fields.whole("bitDepth"), dolbyAtmos: fields.flag("dolbyAtmos") ?? false)
    }
}

extension RemoteState.Device {
    init?(_ fields: JSONObject) {
        guard let rateHz = fields.whole("rateHz") else { return nil }
        self.init(
            rateHz: rateHz, bitDepth: fields.whole("bitDepth"), switching: fields.flag("switching") ?? false,
            match: fields.text("match").flatMap(DeviceMatch.init(rawValue:)), matchText: fields.text("matchText").flatMap { $0.isBlank ? nil : $0 }
        )
    }
}
