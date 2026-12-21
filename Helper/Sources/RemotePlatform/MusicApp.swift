// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import RemoteCore

/// Music, through its scripting interface. Every command sent is one of Music's scripting
/// dictionary. Music is never started from here: a command for a Music that is not running fails.
///
/// Text from a handset is never put into AppleScript source. The script below is fixed, and what a
/// handset sent reaches it as a parameter of one of its handlers.
///
/// AppleScript is run on the thread that calls. The helper and `remotectl` both call from the main
/// thread, and nothing else may.
public final class MusicApp: MusicControlling {
    public static let bundleIdentifier = "com.apple.Music"

    private var compiled: NSAppleScript?

    public init() {}

    public var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).isEmpty
    }

    // MARK: MusicControlling

    public func nowPlaying() throws -> NowPlaying {
        // One round trip for everything, so that Music is asked as little as possible.
        let reply = try call("nowplaying")
        guard reply.numberOfItems >= 2, let stateText = reply.atIndex(1)?.stringValue else { throw MusicError.unreadableReply }
        let state = PlayerState(rawValue: stateText) ?? .other
        let volume = reply.atIndex(2).map { Int($0.int32Value) }
        guard reply.numberOfItems >= 10, let title = reply.atIndex(4)?.stringValue else {
            return NowPlaying(state: state, volume: volume)
        }
        let track = TrackInfo(
            title: title, artist: reply.atIndex(5)?.stringValue ?? "", album: reply.atIndex(6)?.stringValue ?? "",
            duration: reply.atIndex(7).flatMap(Self.number), databaseID: Int(reply.atIndex(8)?.int32Value ?? 0),
            persistentID: reply.atIndex(9)?.stringValue ?? "", fromCatalog: reply.atIndex(10)?.stringValue == "URL track"
        )
        return NowPlaying(state: state, position: reply.atIndex(3).flatMap(Self.number), track: track, volume: volume)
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

    public func searchLibrary(_ text: String, limit: Int) throws -> [LibraryEntry] {
        let reply = try call("searchlibrary", [.init(string: text), .init(int32: Int32(limit))])
        return items(in: reply).compactMap { row in
            guard row.numberOfItems == 5, let id = row.atIndex(1)?.stringValue, LibraryEntry.isPersistentID(id) else { return nil }
            return LibraryEntry(
                persistentID: id, title: row.atIndex(2)?.stringValue ?? "", artist: row.atIndex(3)?.stringValue ?? "",
                album: row.atIndex(4)?.stringValue ?? "", duration: row.atIndex(5).flatMap(Self.number)
            )
        }
    }

    public func userPlaylists() throws -> [LibraryEntry] {
        items(in: try call("userplaylists")).compactMap { row in
            guard row.numberOfItems == 3, let id = row.atIndex(1)?.stringValue, LibraryEntry.isPersistentID(id) else { return nil }
            return LibraryEntry(persistentID: id, title: row.atIndex(2)?.stringValue ?? "", trackCount: Int(row.atIndex(3)?.int32Value ?? 0))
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

    // MARK: What only the helper and the trials read

    /// The picture Music has for its current track, as Music holds it, with that track's database
    /// identifier. Nil when the track has none.
    public func currentArtwork() throws -> (databaseID: Int, data: Data)? {
        let reply = try call("currentartwork")
        guard reply.numberOfItems == 2, let id = reply.atIndex(1)?.int32Value, let data = reply.atIndex(2)?.data, !data.isEmpty else {
            return nil
        }
        return (Int(id), data)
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

    /// The whole of what is ever said to Music. Each handler waits 15 seconds at most for Music.
    private static let source = """
        on nowplaying()
            tell application "Music"
                with timeout of 15 seconds
                    set theState to (player state as text)
                    set theVolume to sound volume
                    try
                        set t to current track
                        return {theState, theVolume, player position, name of t, artist of t, album of t, duration of t, database ID of t, persistent ID of t, (class of t as text)}
                    on error
                        return {theState, theVolume}
                    end try
                end timeout
            end tell
        end nowplaying

        on openlink(theLink)
            tell application "Music"
                with timeout of 15 seconds
                    open location theLink
                end timeout
            end tell
        end openlink

        on stopmusic()
            tell application "Music" to stop
        end stopmusic

        on playmusic()
            tell application "Music" to play
        end playmusic

        on pausemusic()
            tell application "Music" to pause
        end pausemusic

        on playpausemusic()
            tell application "Music" to playpause
        end playpausemusic

        on skipforward()
            tell application "Music" to next track
        end skipforward

        on skipback()
            tell application "Music" to back track
        end skipback

        on skipprevious()
            tell application "Music" to previous track
        end skipprevious

        on seekto(thePosition)
            tell application "Music" to set player position to thePosition
        end seekto

        on setvolume(thePercent)
            tell application "Music" to set sound volume to thePercent
        end setvolume

        on searchlibrary(theText, theLimit)
            tell application "Music"
                with timeout of 30 seconds
                    set found to (search library playlist 1 for theText)
                    set out to {}
                    repeat with t in found
                        if (count of out) is greater than or equal to theLimit then exit repeat
                        try
                            set end of out to {persistent ID of t, name of t, artist of t, album of t, duration of t}
                        end try
                    end repeat
                    return out
                end timeout
            end tell
        end searchlibrary

        on userplaylists()
            tell application "Music"
                with timeout of 30 seconds
                    set out to {}
                    repeat with p in (every user playlist)
                        try
                            if (class of p is user playlist) and (special kind of p is none) then
                                set end of out to {persistent ID of p, name of p, count of tracks of p}
                            end if
                        end try
                    end repeat
                    return out
                end timeout
            end tell
        end userplaylists

        on playlibrarytrack(theID)
            tell application "Music" to play (first track of library playlist 1 whose persistent ID is theID)
        end playlibrarytrack

        on playuserplaylist(theID)
            tell application "Music" to play (first user playlist whose persistent ID is theID)
        end playuserplaylist

        on currentartwork()
            tell application "Music"
                with timeout of 15 seconds
                    try
                        set t to current track
                        if (count of artworks of t) is 0 then return {}
                        return {database ID of t, raw data of artwork 1 of t}
                    on error
                        return {}
                    end try
                end timeout
            end tell
        end currentartwork

        on librarycounts()
            tell application "Music"
                return {count of tracks of library playlist 1, count of URL tracks of library playlist 1, count of user playlists}
            end tell
        end librarycounts

        on musicversion()
            tell application "Music" to return version
        end musicversion
        """

    @discardableResult
    private func call(_ handler: String, _ arguments: [NSAppleEventDescriptor] = []) throws -> NSAppleEventDescriptor {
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

        var errorInfo: NSDictionary?
        guard let reply = compiled?.executeAppleEvent(event, error: &errorInfo), errorInfo == nil else {
            let number = errorInfo?[NSAppleScript.errorNumber] as? Int ?? 0
            let message = errorInfo?[NSAppleScript.errorMessage] as? String ?? ""
            switch number {
            case -1743: throw MusicError.notAllowed
            case -1712: throw MusicError.timedOut
            case -600: throw MusicError.notRunning
            default: throw MusicError.failed(number: number, message: message)
            }
        }
        return reply
    }

    private static func code(_ text: String) -> FourCharCode {
        text.utf8.reduce(0) { ($0 << 8) | FourCharCode($1) }
    }

    private func items(in list: NSAppleEventDescriptor) -> [NSAppleEventDescriptor] {
        guard list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { list.atIndex($0) }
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
