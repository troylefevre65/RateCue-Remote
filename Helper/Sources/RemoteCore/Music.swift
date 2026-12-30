// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum PlayerState: String, Codable, Equatable, Sendable {
    case stopped, playing, paused
    /// Fast forwarding, rewinding, or a state this build does not know.
    case other
}

/// What Music says of its current track. A catalog track has no track number in Music (it gives 0),
/// so a track is told from another by its database identifier and checked by title and album.
public struct TrackInfo: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Double?
    public let databaseID: Int
    /// Music's lasting identifier for the track, 16 hexadecimal digits. Empty when Music gave none.
    public let persistentID: String
    /// True for a track Music streams from the catalog, which it gives the class `URL track`.
    public let fromCatalog: Bool
    /// True for a track of the library that Music streams from the account's cloud library, which it
    /// gives the class `shared track`. Nil when Music did not say.
    public let fromTheCloud: Bool?
    /// Whether the track is one of the listener's favourites, as Music's `favorited` gives it. Nil
    /// when Music did not say.
    public let favorite: Bool?

    public init(
        title: String, artist: String, album: String, duration: Double? = nil, databaseID: Int,
        persistentID: String = "", fromCatalog: Bool = true, fromTheCloud: Bool? = nil, favorite: Bool? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.databaseID = databaseID
        self.persistentID = persistentID
        self.fromCatalog = fromCatalog
        self.fromTheCloud = fromTheCloud
        self.favorite = favorite
    }

    /// Whether `other` is this track, by the number Music gives it and by its title and album.
    public func isTheSame(as other: TrackInfo) -> Bool {
        databaseID == other.databaseID && title == other.title && album == other.album
    }
}

public struct NowPlaying: Codable, Equatable, Sendable {
    public let state: PlayerState
    /// Seconds into the track. Music reports "playing" before any sound: the position stays at 0
    /// until the stream has begun, so a position above 0 is what says the track is heard.
    public let position: Double?
    public let track: TrackInfo?
    /// Music's own volume, 0 to 100. Nil when it was not read.
    public let volume: Int?
    /// True while Music's shuffle is on. Nil when it was not read.
    public let shuffle: Bool?
    /// How Music's repeat stands. Nil when it was not read.
    public let repeats: SongRepeat?

    public init(
        state: PlayerState, position: Double? = nil, track: TrackInfo? = nil, volume: Int? = nil, shuffle: Bool? = nil,
        repeats: SongRepeat? = nil
    ) {
        self.state = state
        self.position = position
        self.track = track
        self.volume = volume
        self.shuffle = shuffle
        self.repeats = repeats
    }
}

/// Music's repeat, its property `song repeat`: off, one track over and over, or everything that
/// is playing from its top again when it has ended.
public enum SongRepeat: String, Codable, Equatable, Sendable, CaseIterable {
    case off, one, all
}

/// Why Music passes a track over when it plays the list the track is in.
///
/// Seen on the Hi-Fi Mac on Dec 23, 2026: a playlist played from its top went from its first place
/// to its third, seventh and eighth. The second and fourth were not ticked in the library, and the
/// fifth and sixth were tracks Music holds as files of its own and had no file for.
public enum PassedOver: String, Codable, Equatable, Sendable {
    /// The track's tick is off in the library: Music's `enabled` is false for it.
    case unticked
    /// Music holds the track as a file, and has no file for it: a `file track` whose `location` is
    /// `missing value`. Music puts nothing next for such a track either.
    case noFile

    /// What Music's two answers come to. A track with no file is said to have none, ticked or not.
    public init?(ticked: Bool, heldAsAFileThatIsMissing: Bool) {
        if heldAsAFileThatIsMissing { self = .noFile } else if !ticked { self = .unticked } else { return nil }
    }
}

/// A track or playlist of the listener's library, as the remote lists it.
public struct LibraryEntry: Codable, Equatable, Sendable {
    public let persistentID: String
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Double?
    /// For a playlist in the list of playlists: how many tracks it holds.
    public let trackCount: Int?
    /// For a track: why Music passes it over when it plays a list. Nil for a track it plays.
    public let passedOver: PassedOver?
    /// For a playlist in the list of playlists: true when a track can be added to it, which is so
    /// for one the listener fills by hand and not for one Music fills by a rule.
    public let takesTracks: Bool

    public init(
        persistentID: String, title: String, artist: String = "", album: String = "", duration: Double? = nil, trackCount: Int? = nil,
        passedOver: PassedOver? = nil, takesTracks: Bool = false
    ) {
        self.takesTracks = takesTracks
        self.persistentID = persistentID
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.trackCount = trackCount
        self.passedOver = passedOver
    }

    /// Music's lasting identifiers are 16 hexadecimal digits. Nothing else is handed back to Music.
    public static func isPersistentID(_ text: String) -> Bool {
        text.count == 16 && text.unicodeScalars.allSatisfy { ("0"..."9").contains($0) || ("A"..."F").contains($0) }
    }
}

/// What there is of the playing track for a playlist.
public enum AddableTrack: Equatable, Sendable {
    /// It is a track of the library, with this lasting identifier.
    case ofTheLibrary(persistentID: String)
    /// It is a track of Apple Music that plays from outside the library, and is so long in seconds.
    /// Music's scripting adds no such track to a playlist: it gave its error -10006 on Dec 24, 2026.
    /// `twins` are the library's tracks with its title, its artist and its album, as Music lists them.
    case fromOutside(duration: Double, twins: [LibraryTwin])
    /// Music had gone on to another track than the one named.
    case otherTrack
    /// Music did not say what its library has of it, and gave this error number.
    case unsure(Int)
}

/// How a playlist stands to a track.
public enum PlaylistLook: Equatable, Sendable {
    case has, hasNot
    /// Music no longer has the playlist.
    case noSuchPlaylist
    /// The playlist is one Music fills by a rule of its own, or a folder, and takes no track.
    case takesNoTracks
    /// Music did not say, and gave this error number.
    case unsure(Int)
}

/// What became of a track that Music was told to add to a playlist.
public enum PlaylistAddition: Equatable, Sendable {
    /// Music gave no error. Whether the playlist has the track is another question.
    case taken
    /// Music had gone on to another track than the one named. Nothing was added.
    case otherTrack
    /// Music would not add it, with its own error number.
    case refused(Int)
}

/// What became of a track of Apple Music that was to be taken into the library.
public enum LibraryAddition: Equatable, Sendable {
    /// Music took the asking. The track is in the library some seconds later: four to six, on Dec 24, 2026.
    case asked
    /// Music had gone on to another track than the one named. Nothing was asked.
    case otherTrack
    /// Music would not take it, with its own error number.
    case refused(Int)
}

/// What went wrong between this program and Music.
public enum MusicError: Error, Equatable, CustomStringConvertible, Sendable {
    case notRunning
    /// macOS has not let this program control Music (Apple Event error -1743).
    case notAllowed
    /// Music did not answer in time (-1712).
    case timedOut
    case failed(number: Int, message: String)
    case unreadableReply
    /// The track chosen is one Music holds as a file and has no file for. Music was sent no command.
    case trackHasNoFile
    /// macOS has not let this program work Music's window: it has not been given the access that
    /// macOS calls Accessibility.
    case windowNotAllowed
    /// The access is given, and macOS refuses the program Music's window all the same. macOS 27.3
    /// does so while its own question about the program and Music is unanswered.
    case windowWithheld
    /// What was to be done in Music's window could not be, in words for the screen.
    case window(String)

    public var description: String {
        switch self {
        case .notRunning: "Music is not running."
        case .notAllowed: "macOS has not let this program control Music."
        case .timedOut: "Music did not answer in time."
        case let .failed(number, message): "Music answered with error \(number): \(message)"
        case .unreadableReply: "Music's answer could not be read."
        case .trackHasNoFile: "Music has no file for that track."
        case .windowNotAllowed: "macOS has not let this program use Music's window."
        case .windowWithheld: "macOS is keeping this program from Music's window."
        case let .window(message): message
        }
    }
}

/// A track to be put after the one that plays, by how Music is made to show it.
public enum NextItem: Equatable, Sendable {
    /// A track of a catalog album: its link, and what the row Music shows is checked against.
    case catalog(link: MusicLink, row: TrackRow)
    case library(persistentID: String)
    /// A track of one of the listener's playlists. It is the track that is put next, and not the playlist.
    case playlistTrack(playlistID: String, trackID: String)

    /// True when both are one track, whichever way each was chosen. A track has the same identifier
    /// in the library and in every playlist it is in.
    public func isTheSameTrack(as other: NextItem) -> Bool { identifier == other.identifier }

    private var identifier: String {
        switch self {
        case let .catalog(link, _): return link.text
        case let .library(persistentID): return persistentID
        case let .playlistTrack(_, trackID): return trackID
        }
    }
}

/// Everything the product asks of Music. Each is one command or property of Music's scripting
/// dictionary. Nothing here sets Music's `mute` property, and the volume is set only by `setVolume`,
/// which the service allows for 100 alone unless the listener has turned the slider on. Music's
/// shuffle is set only by `setShuffle`, and its repeat only by `setRepeat`.
///
/// One thing is not in the dictionary, and is done in Music's window: `playNext`.
public protocol MusicControlling {
    func nowPlaying() throws -> NowPlaying

    // The play sequence.
    func openLocation(_ link: MusicLink) throws
    func stop() throws
    /// The stop for a Music that is paused with nothing loaded, which then reads as stopped: `MusicFitness.check`
    /// sends it. It ends nothing that a listener hears. To Music it is the same command as `stop`.
    func stopWhatLooksStuck() throws
    func play() throws
    func pause() throws
    func nextTrack() throws

    // The rest of the transport.
    func playPause() throws
    /// To the start of the track, or to the track before when already at the start.
    func backTrack() throws
    func previousTrack() throws
    func seek(to seconds: Double) throws
    func setVolume(_ percent: Int) throws
    /// Turns Music's shuffle on or off: its property `shuffle enabled`. What is playing goes on.
    func setShuffle(_ on: Bool) throws
    /// Sets Music's repeat: its property `song repeat`. What is playing goes on.
    func setRepeat(_ mode: SongRepeat) throws
    /// Marks Music's current track as a favourite of the listener's, or takes the mark off, when it
    /// is still the track with this database identifier. False when Music is on another track, and
    /// nothing was marked. It is the one thing the helper changes in the listener's library, which
    /// the owner asked for on Dec 24, 2026.
    func setFavorite(_ on: Bool, ofTrack databaseID: Int) throws -> Bool
    /// What there is of Music's current track for a playlist, when it is still the track with this
    /// database identifier. It changes nothing.
    func addable(trackWithDatabaseID databaseID: Int) throws -> AddableTrack
    /// Whether one of the listener's playlists takes a track, and whether it has the one with this
    /// lasting identifier already. With no identifier it is the first alone. It changes nothing.
    func look(intoPlaylist playlistID: String, forTrack persistentID: String?) throws -> PlaylistLook
    /// Adds a track to one of the listener's playlists, and says what became of it: the track of the
    /// library with this lasting identifier, or with none Music's current track, when it is still the
    /// one with this database identifier. It is the second thing the helper changes in the listener's
    /// library, which the owner asked for on Dec 24, 2026.
    func addToPlaylist(_ playlistID: String, track persistentID: String?, whilePlaying databaseID: Int) throws -> PlaylistAddition
    /// Asks Music's current track into the library, when it is still the track with this database
    /// identifier. It is asked only for a track that is to go into a playlist, and that Music adds
    /// to none while it is outside the library.
    func addToLibrary(trackWithDatabaseID databaseID: Int) throws -> LibraryAddition
    /// True when macOS lets this program use Music's window, which `playNext` takes. Nothing is
    /// asked of Music or of anybody.
    var windowAllowed: Bool { get }
    /// Whether Music is showing an alert of its own on the Mac's screen. A Music that stands in one
    /// plays nothing it is sent and acts on all of it when the alert is closed, so nothing that
    /// plays is sent into one. Music is not asked: the system's list of windows says it.
    var showsAnAlert: Bool { get }

    /// Puts a track after the one that plays, with Music's own Play Next. Music's scripting has no
    /// command for its queue, so Music is made to show the track in its window, and Play Next is
    /// chosen from the menu Music has for the track's row. What is playing goes on.
    func playNext(_ item: NextItem) throws

    // The library.
    /// The listener's own playlists. Apple Music's playlists in the library are left out.
    func userPlaylists() throws -> [LibraryEntry]
    func playLibraryTrack(persistentID: String) throws
    func playPlaylist(persistentID: String) throws
    /// Every track of the library, in the order Music gives them.
    func libraryTracks() throws -> [LibraryTrack]
    /// One of the listener's playlists with its tracks, in the playlist's own order.
    func playlistTracks(persistentID: String) throws -> PlaylistContents
    /// Plays a playlist from one of its tracks: the one at `index`, counted from 1, when that is
    /// still the track `trackID`, and otherwise the first that is.
    func playPlaylistTrack(playlistID: String, trackID: String, index: Int) throws
    /// How many tracks Music has to play for a choice from the library: 1 for a track of the library
    /// or of a playlist, and for a playlist as many as it holds, which can be none. It is a question
    /// and changes nothing. Music answers it with its own error, "Can't get", when it no longer has
    /// the track or the playlist. For a track Music holds as a file and has no file for, it throws
    /// `MusicError.trackHasNoFile`.
    func tracksToPlay(for reference: ItemReference) throws -> Int
}

public extension MusicControlling {
    func stopWhatLooksStuck() throws { try stop() }
}

/// Time, as the play sequence sees it. The tests hand it a clock of their own.
public protocol Pacing {
    func now() -> Double
    func sleep(_ seconds: Double)
}
