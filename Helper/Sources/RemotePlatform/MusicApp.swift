// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Darwin
import Foundation
import RemoteCore

/// Music, through its scripting interface. Every command sent is one of Music's scripting
/// dictionary. Music is never started from here: a command for a Music that is not running fails.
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

        on nowplaying()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    set theState to (player state as text)
                    set theVolume to sound volume
                    try
                        set t to current track
                        return {theState, theVolume, player position, name of t, artist of t, album of t, duration of t, database ID of t, persistent ID of t, (class of t as text)}
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return {theState, theVolume}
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

        on searchlibrary(theText, theLimit)
            ensure()
            tell application "Music"
                with timeout of 30 seconds
                    set found to (search library playlist 1 for theText)
                    set out to {}
                    repeat with t in found
                        if (count of out) is greater than or equal to theLimit then exit repeat
                        try
                            set end of out to {persistent ID of t, name of t, artist of t, album of t, duration of t}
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
                                set end of out to {persistent ID of p, name of p, count of tracks of p}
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

        on currentartwork()
            ensure()
            tell application "Music"
                with timeout of 10 seconds
                    try
                        set t to current track
                        if (count of artworks of t) is 0 then return {}
                        return {database ID of t, raw data of artwork 1 of t}
                    on error number theNumber
                        if theNumber is -1712 or theNumber is -1743 then error number theNumber
                        return {}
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
