// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Darwin
import Foundation
import RemoteCore

/// Music, through its scripting interface. Every command sent is one of Music's scripting
/// dictionary. Music is never started from here: a command for a Music that is not running fails.
///
/// `playNext` is the one thing done besides: Music's scripting has no command for its queue, so
/// the track is shown in Music's window by the scripting, and Play Next is chosen for it there, by
/// `MusicWindow`.
///
/// Text from a handset is never put into AppleScript source. The script below is fixed, and what a
/// handset sent reaches it as a parameter of one of its handlers.
///
/// AppleScript is run on the thread that calls, and that must be the main thread: a call from any
/// other fails without Music being asked. Until Dec 22, 2026 the helper called from whichever
/// thread of the pool served its main queue, a different one from call to call.
public final class MusicApp: MusicControlling {
    public static let bundleIdentifier = "com.apple.Music"

    private var compiled: NSAppleScript?
    private var follower = MusicProcessFollower()
    /// How many times the list of running applications had no Music while Music was running.
    public private(set) var looksThatMissedMusic = 0
    /// How many times AppleScript's own look said Music was not running while its process was alive.
    public private(set) var scriptLooksThatMissedMusic = 0

    public init() {}

    /// True while Music is running. The list of running applications has left Music out for one look
    /// while it played, so a look that finds none is checked against the process found before.
    public var isRunning: Bool {
        let lookup = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).first?.processIdentifier
        let running = follower.isRunning(lookup: lookup, isMusic: Self.isMusic)
        if running, lookup == nil { looksThatMissedMusic += 1 }
        return running
    }

    /// Music's process, for what asks Music by another way than its scripting. `follower` is that
    /// asker's own, which it uses from one queue.
    public static func process(_ follower: inout MusicProcessFollower) -> pid_t? {
        let lookup = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first?.processIdentifier
        return follower.isRunning(lookup: lookup, isMusic: isMusic) ? follower.processID : nil
    }

    /// True while `pid` is a live process running Music's executable. This asks the kernel, and not
    /// the list of running applications.
    static func isMusic(_ pid: Int32) -> Bool {
        guard pid > 0 else { return false }
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = Int(proc_pidpath(pid, &buffer, UInt32(buffer.count)))
        guard length > 0, length <= buffer.count else { return false }
        return String(decoding: buffer[..<length], as: UTF8.self).hasSuffix("/Music.app/Contents/MacOS/Music")
    }

    // MARK: MusicControlling

    public func nowPlaying() throws -> NowPlaying {
        // One round trip for everything, so that Music is asked as little as possible.
        let reply = try call("nowplaying")
        guard reply.numberOfItems >= 2, let stateText = reply.atIndex(1)?.stringValue else { throw MusicError.unreadableReply }
        let state = PlayerState(rawValue: stateText) ?? .other
        let volume = reply.atIndex(2).map { Int($0.int32Value) }
        let shuffle = reply.atIndex(3).flatMap(Self.flag)
        // Music's repeat is the last thing in the answer, after the track's when there is a track.
        let hasTrack = reply.numberOfItems >= 11
        let repeats = reply.atIndex(hasTrack ? 12 : 4)?.stringValue.flatMap(SongRepeat.init(rawValue:))
        guard hasTrack, let title = reply.atIndex(5)?.stringValue else {
            return NowPlaying(state: state, volume: volume, shuffle: shuffle, repeats: repeats)
        }
        let kind = reply.atIndex(11)?.stringValue
        let track = TrackInfo(
            title: title, artist: reply.atIndex(6)?.stringValue ?? "", album: reply.atIndex(7)?.stringValue ?? "",
            duration: reply.atIndex(8).flatMap(Self.number), databaseID: Int(reply.atIndex(9)?.int32Value ?? 0),
            persistentID: reply.atIndex(10)?.stringValue ?? "", fromCatalog: kind == "URL track",
            fromTheCloud: kind.map { $0 == "shared track" }, favorite: reply.atIndex(13).flatMap(Self.flag)
        )
        return NowPlaying(
            state: state, position: reply.atIndex(4).flatMap(Self.number), track: track, volume: volume, shuffle: shuffle, repeats: repeats
        )
    }

    public func openLocation(_ link: MusicLink) throws { try call("openlink", [.init(string: link.text)]) }
    public func stop() throws { try call("stopmusic") }
    public func play() throws { try call("playmusic") }
    public func pause() throws { try call("pausemusic") }
    public func nextTrack() throws { try call("skipforward") }
    public func playPause() throws { try call("playpausemusic") }
    public func backTrack() throws { try call("skipback") }
    public func previousTrack() throws { try call("skipprevious") }
    public func seek(to seconds: Double) throws { try call("seekto", [.init(double: max(0, seconds))]) }

    public func setVolume(_ percent: Int) throws {
        try call("setvolume", [.init(int32: Int32(min(max(percent, 0), 100)))])
    }

    public func setShuffle(_ on: Bool) throws { try call("setshuffle", [.init(boolean: on)]) }

    public func setRepeat(_ mode: SongRepeat) throws { try call("setrepeat", [.init(string: mode.rawValue)]) }

    public func setFavorite(_ on: Bool, ofTrack databaseID: Int) throws -> Bool {
        try call("setfavorite", [.init(int32: Int32(truncatingIfNeeded: databaseID)), .init(boolean: on)]).stringValue == "done"
    }

    public func addToPlaylist(trackWithDatabaseID databaseID: Int, playlist persistentID: String) throws -> PlaylistAddition {
        guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
        let said = try call("addtoplaylist", [.init(int32: Int32(truncatingIfNeeded: databaseID)), .init(string: persistentID)]).stringValue ?? ""
        switch said {
        case "done": return .added
        case "other": return .otherTrack
        case "already": return .alreadyThere
        case "gone": return .noSuchPlaylist
        case "rule": return .takesNoTracks
        case "outside": return .notInLibrary
        default:
            guard said.hasPrefix("refused "), let number = Int(said.dropFirst("refused ".count)) else { throw MusicError.unreadableReply }
            return .refused(number)
        }
    }

    public func addToLibrary(trackWithDatabaseID databaseID: Int) throws -> LibraryAddition {
        let said = try call("addtolibrary", [.init(int32: Int32(truncatingIfNeeded: databaseID))]).stringValue ?? ""
        switch said {
        case "done": return .asked
        case "other": return .otherTrack
        default:
            guard said.hasPrefix("refused "), let number = Int(said.dropFirst("refused ".count)) else { throw MusicError.unreadableReply }
            return .refused(number)
        }
    }

    public var windowAllowed: Bool { MusicWindow.isAllowed }

    public var showsAnAlert: Bool {
        guard let music = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).first else { return false }
        return MusicAlert.isShown(by: music.processIdentifier)
    }

    /// True once macOS has been asked, in this run, to list the program under Accessibility.
    private var askedForTheWindow = false

    public func playNext(_ item: NextItem) throws {
        guard MusicWindow.isAllowed else {
            // macOS is asked once in each run to put the program in its list, where it can be allowed.
            if !askedForTheWindow {
                askedForTheWindow = true
                MusicWindow.askToBeAllowed()
            }
            throw MusicError.windowNotAllowed
        }
        guard isRunning, let pid = follower.processID else { throw MusicError.notRunning }
        let window = MusicWindow(processIdentifier: pid)
        try window.checkAccess()
        // Music shows the track, selected, and says what it is called.
        let title: String
        switch item {
        case let .catalog(link, chosen):
            try openLocation(link)
            title = chosen
        case let .library(persistentID):
            guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
            title = try call("revealtrack", [.init(string: persistentID)]).stringValue ?? ""
        case let .playlistTrack(playlistID, trackID):
            guard LibraryEntry.isPersistentID(playlistID), LibraryEntry.isPersistentID(trackID) else { throw MusicError.unreadableReply }
            title = try call("revealplaylisttrack", [.init(string: playlistID), .init(string: trackID)]).stringValue ?? ""
        }
        guard !title.isEmpty else { throw MusicError.window("The track has no title to find it by in Music's window.") }
        try window.choosePlayNext(forRowTitled: title, activate: { try self.call("activatemusic") })
    }

    public func searchLibrary(_ text: String, limit: Int) throws -> [LibraryEntry] {
        let reply = try call("searchlibrary", [.init(string: text), .init(int32: Int32(limit))])
        return items(in: reply).compactMap { row in
            guard row.numberOfItems == 7, let id = row.atIndex(1)?.stringValue, LibraryEntry.isPersistentID(id) else { return nil }
            return LibraryEntry(
                persistentID: id, title: row.atIndex(2)?.stringValue ?? "", artist: row.atIndex(3)?.stringValue ?? "",
                album: row.atIndex(4)?.stringValue ?? "", duration: row.atIndex(5).flatMap(Self.number),
                passedOver: PassedOver(
                    ticked: row.atIndex(6).flatMap(Self.flag) ?? true, heldAsAFileThatIsMissing: row.atIndex(7).flatMap(Self.flag) ?? false
                )
            )
        }
    }

    public func userPlaylists() throws -> [LibraryEntry] {
        items(in: try call("userplaylists")).compactMap { row in
            guard row.numberOfItems == 4, let id = row.atIndex(1)?.stringValue, LibraryEntry.isPersistentID(id) else { return nil }
            // A playlist Music fills by a rule takes no track. One Music does not say it of is taken for such.
            return LibraryEntry(
                persistentID: id, title: row.atIndex(2)?.stringValue ?? "", trackCount: Int(row.atIndex(3)?.int32Value ?? 0),
                takesTracks: row.atIndex(4).flatMap(Self.flag) == false
            )
        }
    }

    public func playLibraryTrack(persistentID: String) throws {
        guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
        try call("playlibrarytrack", [.init(string: persistentID)])
    }

    public func playPlaylist(persistentID: String) throws {
        guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
        try call("playuserplaylist", [.init(string: persistentID)])
    }

    /// Every track of the library. Music is asked for one column at a time, the titles of every
    /// track and then the artists and so on, which takes it about as long for a thousand tracks as
    /// for one: on the Hi-Fi Mac on Dec 22, 2026 each question took it about 17 ms, and asking track
    /// by track took that for every value.
    public func libraryTracks() throws -> [LibraryTrack] {
        let reply = items(in: try call("librarycolumns"))
        guard !reply.isEmpty else { return [] }
        // Seventeen columns, and after them the tracks Music holds as files, with where each file is.
        guard reply.count == 19 else { throw MusicError.unreadableReply }
        let columns = Array(reply.prefix(17))
        let noFile = Self.tracksWithNoFile(ids: reply[17], locations: reply[18])
        // A library that changed while it was read gives columns of different lengths.
        guard let count = columns.first?.numberOfItems, count > 0,
              columns.allSatisfy({ $0.numberOfItems == count }) else { throw MusicError.unreadableReply }
        return (1...count).compactMap { row in
            func text(_ column: Int) -> String { columns[column].atIndex(row).flatMap(Self.text) ?? "" }
            func whole(_ column: Int) -> Int { Int(columns[column].atIndex(row)?.int32Value ?? 0) }
            let id = text(0)
            guard LibraryEntry.isPersistentID(id) else { return nil }
            return LibraryTrack(
                persistentID: id, title: text(1), artist: text(2), albumArtist: text(3), album: text(4), genre: text(5),
                composer: text(6), trackNumber: whole(7), discNumber: whole(8), year: whole(10),
                duration: columns[9].atIndex(row).flatMap(Self.number), compilation: columns[11].atIndex(row)?.booleanValue ?? false,
                sortTitle: text(12), sortArtist: text(13), sortAlbumArtist: text(14), sortAlbum: text(15),
                passedOver: PassedOver(
                    ticked: columns[16].atIndex(row).flatMap(Self.flag) ?? true, heldAsAFileThatIsMissing: noFile.contains(id)
                )
            )
        }
    }

    /// Which of the tracks Music holds as files have no file. `ids` and `locations` are what Music
    /// gave for `every file track` of a list, in one order: the lasting identifier of each, and
    /// where its file is, which is `missing value` for a track whose file Music does not have. Two
    /// lists of different lengths say nothing, and no track is then marked.
    static func tracksWithNoFile(ids: NSAppleEventDescriptor, locations: NSAppleEventDescriptor) -> Set<String> {
        let count = ids.numberOfItems
        guard count > 0, locations.numberOfItems == count else { return [] }
        var found: Set<String> = []
        for place in 1...count {
            guard let id = ids.atIndex(place)?.stringValue, let location = locations.atIndex(place) else { continue }
            if isMissingValue(location) { found.insert(id) }
        }
        return found
    }

    /// True for AppleScript's `missing value`, and for no value at all.
    static func isMissingValue(_ descriptor: NSAppleEventDescriptor) -> Bool {
        switch descriptor.descriptorType {
        case typeNull: true
        case typeType: descriptor.typeCodeValue == code("msng")
        default: false
        }
    }

    public func playlistTracks(persistentID: String) throws -> PlaylistContents {
        guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
        let columns = items(in: try call("playlistcolumns", [.init(string: persistentID)]))
        guard let title = columns.first.flatMap(Self.text) else { throw MusicError.unreadableReply }
        // A playlist with no tracks is answered with its name alone.
        guard columns.count > 1 else { return PlaylistContents(persistentID: persistentID, title: title, tracks: []) }
        // The name, six columns, and after them the tracks Music holds as files, with where each file is.
        guard columns.count == 9, columns[1...6].allSatisfy({ $0.numberOfItems == columns[1].numberOfItems }) else {
            throw MusicError.unreadableReply
        }
        let count = columns[1].numberOfItems
        guard count > 0 else { return PlaylistContents(persistentID: persistentID, title: title, tracks: []) }
        let noFile = Self.tracksWithNoFile(ids: columns[7], locations: columns[8])
        let tracks: [LibraryEntry] = (1...count).map { row in
            func text(_ column: Int) -> String { columns[column].atIndex(row).flatMap(Self.text) ?? "" }
            return LibraryEntry(
                persistentID: text(1), title: text(2), artist: text(3), album: text(4),
                duration: columns[5].atIndex(row).flatMap(Self.number),
                passedOver: PassedOver(
                    ticked: columns[6].atIndex(row).flatMap(Self.flag) ?? true, heldAsAFileThatIsMissing: noFile.contains(text(1))
                )
            )
        }
        // Every track keeps its place, since a place is what the playlist is played from.
        guard tracks.allSatisfy({ LibraryEntry.isPersistentID($0.persistentID) }) else { throw MusicError.unreadableReply }
        return PlaylistContents(persistentID: persistentID, title: title, tracks: tracks)
    }

    public func playPlaylistTrack(playlistID: String, trackID: String, index: Int) throws {
        guard LibraryEntry.isPersistentID(playlistID), LibraryEntry.isPersistentID(trackID), index >= 1 else {
            throw MusicError.unreadableReply
        }
        try call("playplaylisttrack", [.init(string: playlistID), .init(string: trackID), .init(int32: Int32(clamping: index))])
    }

    public func showPlaylistTrack(playlistID: String, trackID: String, index: Int) throws {
        guard LibraryEntry.isPersistentID(playlistID), LibraryEntry.isPersistentID(trackID), index >= 1 else {
            throw MusicError.unreadableReply
        }
        try call("showplaylisttrack", [.init(string: playlistID), .init(string: trackID), .init(int32: Int32(clamping: index))])
    }

    public func tracksToPlay(for reference: ItemReference) throws -> Int {
        switch reference {
        case let .library(persistentID):
            guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
            try Self.checkHasAFile(try call("librarytrackthere", [.init(string: persistentID)]))
            return 1
        case let .playlist(persistentID):
            guard LibraryEntry.isPersistentID(persistentID) else { throw MusicError.unreadableReply }
            let reply = try call("playlisttrackcount", [.init(string: persistentID)])
            guard reply.descriptorType == typeSInt32 else { throw MusicError.unreadableReply }
            return Int(reply.int32Value)
        case let .playlistTrack(playlistID, trackID, _):
            guard LibraryEntry.isPersistentID(playlistID), LibraryEntry.isPersistentID(trackID) else { throw MusicError.unreadableReply }
            try Self.checkHasAFile(try call("playlisttrackthere", [.init(string: playlistID), .init(string: trackID)]))
            return 1
        // None is a choice from the library: an album of the catalog and a station are played by
        // their links, and a part of the library is listed and not played.
        case .catalog, .librarySet, .catalogArtist, .station: return 0
        }
    }

    /// Music's answer about one track it has: the track's identifier, and whether it is a track
    /// Music holds as a file and has no file for.
    private static func checkHasAFile(_ reply: NSAppleEventDescriptor) throws {
        guard reply.numberOfItems == 2 else { throw MusicError.unreadableReply }
        if reply.atIndex(2).flatMap(flag) == true { throw MusicError.trackHasNoFile }
    }

    // MARK: What only the helper and the trials read

    /// The picture Music has for its current track, as Music holds it, when that track is the one
    /// with this database identifier. Otherwise why there is none: Music is on another track by
    /// now, the track has no picture, or Music gave an error of its own.
    ///
    /// Music is not to be asked this of a track it has only just begun: it stops answering everyone
    /// for a minute. `PictureTiming` has what was seen and says when to ask. The identifier is
    /// checked in the script itself, in the moment before the picture is asked for, so that a
    /// track that has begun since the caller looked is not asked about.
    public func artwork(ofTrack databaseID: Int) throws -> PictureTiming.Answer {
        let reply = try call("currentartwork", [.init(int32: Int32(truncatingIfNeeded: databaseID))])
        switch reply.atIndex(1)?.stringValue {
        case "picture":
            guard let data = reply.atIndex(2)?.data, !data.isEmpty else { return .none }
            return .picture(data)
        case "other": return .otherTrack
        case "failed": return .failed(Int(reply.atIndex(2)?.int32Value ?? 0))
        default: return .none
        }
    }

    public struct LibraryCounts: Codable, Equatable, Sendable {
        public let tracks: Int
        public let streams: Int
        public let playlists: Int
    }

    /// How many tracks, streams and playlists the library holds. A trial counts them before and
    /// after, because nothing the product does may change them.
    public func libraryCounts() throws -> LibraryCounts {
        let reply = try call("librarycounts")
        guard reply.numberOfItems == 3 else { throw MusicError.unreadableReply }
        return LibraryCounts(
            tracks: Int(reply.atIndex(1)?.int32Value ?? -1), streams: Int(reply.atIndex(2)?.int32Value ?? -1),
            playlists: Int(reply.atIndex(3)?.int32Value ?? -1)
        )
    }

    public func version() throws -> String {
        try call("musicversion").stringValue ?? ""
    }

    // MARK: AppleScript

    /// The whole of what is ever said to Music.
    ///
    /// Every handler does two things before anything else. It checks that Music is running, because
    /// an Apple Event to a Music that has just quit would start it again, and the helper never
    /// starts Music. And it sets how long it will wait: left alone, AppleScript waits two minutes
    /// for a Music that does not answer, and the helper would answer nobody meanwhile.
    ///
    /// The time is for each question a handler puts, and a handler puts several. Where a handler
    /// expects an error, as from a Music that has no current track, it passes two on all the same:
    /// Music not answering in time (-1712) and macOS not letting the helper ask (-1743). Caught with
    /// the rest, as they were until Dec 22, 2026, a Music that had stopped answering looked like a
    /// Music with nothing playing, and a search that it left unanswered went on to the next track
    /// and waited again.
    private static let source = """
        on ensure()
            if application "Music" is not running then error "Music is not running." number -600
        end ensure

        -- True for a track Music holds as a file and has no file for.
        on hasnofile(t)
            tell application "Music"
                try
                    if ((get class of t) is file track) then return ((get location of t) is missing value)
                on error number theNumber
                    if theNumber is -1712 or theNumber is -1743 then error number theNumber
                end try
            end tell
            return false
        end hasnofile

        on nowplaying()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set theState to (player state as text)
                    set theVolume to sound volume
                    set theShuffle to missing value
                    try
                        set theShuffle to shuffle enabled
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    end try
                    set theRepeat to missing value
                    try
                        set theRepeat to (song repeat as text)
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    end try
                    try
                        set t to current track
                        set theFavorite to missing value
                        try
                            set theFavorite to favorited of t
                        on error number theNumber
                            if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        end try
                        return {theState, theVolume, theShuffle, player position, name of t, artist of t, album of t, duration of t, database ID of t, persistent ID of t, (class of t as text), theRepeat, theFavorite}
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return {theState, theVolume, theShuffle, theRepeat}
                    end try
                end timeout
            end tell
        end nowplaying

        on openlink(theLink)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    open location theLink
                end timeout
            end tell
        end openlink

        on stopmusic()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    stop
                end timeout
            end tell
        end stopmusic

        on playmusic()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    play
                end timeout
            end tell
        end playmusic

        on pausemusic()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    pause
                end timeout
            end tell
        end pausemusic

        on playpausemusic()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    playpause
                end timeout
            end tell
        end playpausemusic

        on skipforward()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    next track
                end timeout
            end tell
        end skipforward

        on skipback()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    back track
                end timeout
            end tell
        end skipback

        on skipprevious()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    previous track
                end timeout
            end tell
        end skipprevious

        on seekto(thePosition)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set player position to thePosition
                end timeout
            end tell
        end seekto

        on setvolume(thePercent)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set sound volume to thePercent
                end timeout
            end tell
        end setvolume

        on setshuffle(theFlag)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set shuffle enabled to theFlag
                end timeout
            end tell
        end setshuffle

        on setfavorite(theID, theValue)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set t to current track
                    if (database ID of t) is not theID then return "other"
                    set favorited of t to theValue
                    return "done"
                end timeout
            end tell
        end setfavorite

        on addtoplaylist(theID, thePlaylistID)
            ensure()
            tell application "Music"
                with timeout of 15 seconds
                    set t to current track
                    if (database ID of t) is not theID then return "other"
                    try
                        set p to (first user playlist whose persistent ID is thePlaylistID)
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return "gone"
                    end try
                    if (class of p is not user playlist) or (special kind of p is not none) or (smart of p) then return "rule"
                    -- A track of Apple Music that plays from outside the library is added to no
                    -- playlist by Music's scripting: error -10006, on Dec 24, 2026. The track of the
                    -- library with its title, artist and album is, and that one is added.
                    if (class of t) is URL track then
                        set t to my librarytwin(t)
                        if t is missing value then return "outside"
                    end if
                    set theTrackID to persistent ID of t
                    try
                        if (count of (tracks of p whose persistent ID is theTrackID)) > 0 then return "already"
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    end try
                    try
                        duplicate t to p
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return "refused " & theNumber
                    end try
                    return "done"
                end timeout
            end tell
        end addtoplaylist

        -- The track of the library that has the title, the artist and the album of the given one,
        -- or missing value when the library has none.
        on librarytwin(t)
            tell application "Music"
                set theName to name of t
                set theArtist to artist of t
                set theAlbum to album of t
                if theName is "" then return missing value
                try
                    set found to (tracks of library playlist 1 whose name is theName and artist is theArtist and album is theAlbum)
                    if (count of found) is 0 then return missing value
                    return item 1 of found
                on error number theNumber
                    if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    return missing value
                end try
            end tell
        end librarytwin

        -- Asks the playing track into the library. Music answers at once, and has the track there
        -- some seconds later, as another track than the one that goes on playing.
        on addtolibrary(theID)
            ensure()
            tell application "Music"
                with timeout of 15 seconds
                    set t to current track
                    if (database ID of t) is not theID then return "other"
                    try
                        duplicate t to (first source whose kind is library)
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return "refused " & theNumber
                    end try
                    return "done"
                end timeout
            end tell
        end addtolibrary

        on setrepeat(theMode)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    if theMode is "one" then
                        set song repeat to one
                    else if theMode is "all" then
                        set song repeat to all
                    else
                        set song repeat to off
                    end if
                end timeout
            end tell
        end setrepeat

        on activatemusic()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    activate
                end timeout
            end tell
        end activatemusic

        on revealtrack(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set t to (first track of library playlist 1 whose persistent ID is theID)
                    reveal t
                    return name of t
                end timeout
            end tell
        end revealtrack

        on revealplaylisttrack(thePlaylistID, theTrackID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set p to (first user playlist whose persistent ID is thePlaylistID)
                    set t to (first track of p whose persistent ID is theTrackID)
                    reveal t
                    return name of t
                end timeout
            end tell
        end revealplaylisttrack

        on searchlibrary(theText, theLimit)
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    set found to (search library playlist 1 for theText)
                    set out to {}
                    repeat with t in found
                        if (count of out) is greater than or equal to theLimit then exit repeat
                        try
                            set end of out to {persistent ID of t, name of t, artist of t, album of t, duration of t, enabled of t, my hasnofile(contents of t)}
                        on error number theNumber
                            if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        end try
                    end repeat
                    return out
                end timeout
            end tell
        end searchlibrary

        on userplaylists()
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    set out to {}
                    repeat with p in (every user playlist)
                        try
                            if (class of p is user playlist) and (special kind of p is none) then
                                set isSmart to missing value
                                try
                                    set isSmart to smart of p
                                end try
                                set end of out to {persistent ID of p, name of p, count of tracks of p, isSmart}
                            end if
                        on error number theNumber
                            if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        end try
                    end repeat
                    return out
                end timeout
            end tell
        end userplaylists

        on playlibrarytrack(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    play (first track of library playlist 1 whose persistent ID is theID)
                end timeout
            end tell
        end playlibrarytrack

        on playuserplaylist(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    play (first user playlist whose persistent ID is theID)
                end timeout
            end tell
        end playuserplaylist

        on librarycolumns()
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    tell library playlist 1
                        if (count of tracks) is 0 then return {}
                        set fileIDs to {}
                        set fileLocations to {}
                        try
                            set fileIDs to persistent ID of every file track
                            set fileLocations to location of every file track
                        on error number theNumber
                            if theNumber is -1712 or theNumber is -1743 then error number theNumber
                            set fileIDs to {}
                            set fileLocations to {}
                        end try
                        return {persistent ID of every track, name of every track, artist of every track, album artist of every track, album of every track, genre of every track, composer of every track, track number of every track, disc number of every track, duration of every track, year of every track, compilation of every track, sort name of every track, sort artist of every track, sort album artist of every track, sort album of every track, enabled of every track, fileIDs, fileLocations}
                    end tell
                end timeout
            end tell
        end librarycolumns

        on playlistcolumns(theID)
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    set p to (first user playlist whose persistent ID is theID)
                    if (count of tracks of p) is 0 then return {name of p}
                    set fileIDs to {}
                    set fileLocations to {}
                    try
                        set fileIDs to persistent ID of every file track of p
                        set fileLocations to location of every file track of p
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        set fileIDs to {}
                        set fileLocations to {}
                    end try
                    return {name of p, persistent ID of every track of p, name of every track of p, artist of every track of p, album of every track of p, duration of every track of p, enabled of every track of p, fileIDs, fileLocations}
                end timeout
            end tell
        end playlistcolumns

        on librarytrackthere(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set t to (first track of library playlist 1 whose persistent ID is theID)
                    return {persistent ID of t, my hasnofile(t)}
                end timeout
            end tell
        end librarytrackthere

        on playlisttrackcount(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    return count of tracks of (first user playlist whose persistent ID is theID)
                end timeout
            end tell
        end playlisttrackcount

        on playlisttrackthere(thePlaylistID, theTrackID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set p to (first user playlist whose persistent ID is thePlaylistID)
                    set t to (first track of p whose persistent ID is theTrackID)
                    return {persistent ID of t, my hasnofile(t)}
                end timeout
            end tell
        end playlisttrackthere

        on playplaylisttrack(thePlaylistID, theTrackID, thePlace)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set p to (first user playlist whose persistent ID is thePlaylistID)
                    set stillThere to false
                    try
                        set stillThere to ((persistent ID of track thePlace of p) is theTrackID)
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    end try
                    if stillThere then
                        play track thePlace of p
                    else
                        play (first track of p whose persistent ID is theTrackID)
                    end if
                end timeout
            end tell
        end playplaylisttrack

        on showplaylisttrack(thePlaylistID, theTrackID, thePlace)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set p to (first user playlist whose persistent ID is thePlaylistID)
                    set stillThere to false
                    try
                        set stillThere to ((persistent ID of track thePlace of p) is theTrackID)
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                    end try
                    if stillThere then
                        reveal track thePlace of p
                    else
                        reveal (first track of p whose persistent ID is theTrackID)
                    end if
                end timeout
            end tell
        end showplaylisttrack

        on currentartwork(theID)
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    try
                        set t to current track
                        if (database ID of t) is not theID then return {"other"}
                        if (count of artworks of t) is 0 then return {"none"}
                        return {"picture", raw data of artwork 1 of t}
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return {"failed", theNumber}
                    end try
                end timeout
            end tell
        end currentartwork

        on librarycounts()
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    return {count of tracks of library playlist 1, count of URL tracks of library playlist 1, count of user playlists}
                end timeout
            end tell
        end librarycounts

        on musicversion()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    return version
                end timeout
            end tell
        end musicversion
        """

    @discardableResult
    private func call(_ handler: String, _ arguments: [NSAppleEventDescriptor] = []) throws -> NSAppleEventDescriptor {
        guard Thread.isMainThread else {
            throw MusicError.failed(number: 0, message: "Music was asked from a thread other than the main one, and was not sent the question.")
        }
        guard isRunning else { throw MusicError.notRunning }
        if compiled == nil {
            let script = NSAppleScript(source: Self.source)
            var problem: NSDictionary?
            guard let script, script.compileAndReturnError(&problem) else {
                throw MusicError.failed(number: 0, message: "The script could not be compiled: \(problem ?? [:])")
            }
            compiled = script
        }
        // The Apple Event that calls a handler of a script by name: 'ascr' / 'psbr', with the name
        // under 'snam'. These are AppleScript's own codes, written out so that Carbon is not imported.
        let event = NSAppleEventDescriptor(
            eventClass: Self.code("ascr"), eventID: Self.code("psbr"), targetDescriptor: nil,
            returnID: AEReturnID(-1), transactionID: AETransactionID(0)
        )
        event.setParam(NSAppleEventDescriptor(string: handler), forKeyword: Self.code("snam"))
        let list = NSAppleEventDescriptor.list()
        for (index, argument) in arguments.enumerated() { list.insert(argument, at: index + 1) }
        event.setParam(list, forKeyword: keyDirectObject)

        var refusals = 0
        while true {
            var errorInfo: NSDictionary?
            if let reply = compiled?.executeAppleEvent(event, error: &errorInfo), errorInfo == nil { return reply }
            let number = errorInfo?[NSAppleScript.errorNumber] as? Int ?? 0
            let message = errorInfo?[NSAppleScript.errorMessage] as? String ?? ""
            switch number {
            case -1743: throw MusicError.notAllowed
            case -1712: throw MusicError.timedOut
            case -600:
                // The handler's own look found no Music, and so sent it nothing. If Music's process
                // is alive all the same, that look was wrong, as the system's list has been.
                refusals += 1
                guard follower.shouldSendAgain(afterRefusals: refusals, isMusic: Self.isMusic) else { throw MusicError.notRunning }
                scriptLooksThatMissedMusic += 1
                Thread.sleep(forTimeInterval: 0.15)
            default: throw MusicError.failed(number: number, message: message)
            }
        }
    }

    private static func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    private func items(in list: NSAppleEventDescriptor) -> [NSAppleEventDescriptor] {
        guard list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { list.atIndex($0) }
    }

    /// The text of a value. Nil for `missing value`, which Music gives where it has none.
    private static func text(_ descriptor: NSAppleEventDescriptor) -> String? {
        switch descriptor.descriptorType {
        case typeNull, typeType: nil
        default: descriptor.stringValue
        }
    }

    /// True or false. Nil for anything else, `missing value` among it.
    private static func flag(_ descriptor: NSAppleEventDescriptor) -> Bool? {
        switch descriptor.descriptorType {
        case typeTrue: true
        case typeFalse: false
        case typeBoolean: descriptor.booleanValue
        default: nil
        }
    }

    private static func number(_ descriptor: NSAppleEventDescriptor) -> Double? {
        switch descriptor.descriptorType {
        case typeNull, typeType: nil  // `missing value`
        default: descriptor.doubleValue
        }
    }
}

/// The clock and the wait of the running program.
public struct RealPacing: Pacing {
    public init() {}
    public func now() -> Double { ProcessInfo.processInfo.systemUptime }
    public func sleep(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }
}

/// Makes a picture small enough to send to a handset.
public enum ArtworkScaler {
    /// A JPEG of the picture, no larger than `side` pixels on its longer side. Nil when the data is
    /// not a picture.
    public static func jpeg(from data: Data, side: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, "public.jpeg" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}
