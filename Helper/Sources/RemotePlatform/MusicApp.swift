// SPDX-License-Identifier: GPL-3.0-only
import AppKit
import Foundation
import RemoteCore

public enum MusicError: Error, Equatable, CustomStringConvertible {
    case notRunning
    /// macOS has not let this program control Music (Apple Event error -1743).
    case notAllowed
    /// Music did not answer in time (-1712).
    case timedOut
    case failed(number: Int, message: String)
    case unreadableReply

    public var description: String {
        switch self {
        case .notRunning: "Music is not running."
        case .notAllowed: "macOS has not let this program control Music."
        case .timedOut: "Music did not answer in time."
        case let .failed(number, message): "Music answered with error \(number): \(message)"
        case .unreadableReply: "Music's answer could not be read."
        }
    }
}

/// Music, through its scripting interface. Every command sent is one of Music's scripting
/// dictionary. Music is never started from here: a command for a Music that is not running fails.
///
/// AppleScript is run on the thread that calls, which for `remotectl` is the main thread.
public struct MusicApp: MusicControlling {
    public static let bundleIdentifier = "com.apple.Music"

    public init() {}

    public var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).isEmpty
    }

    // MARK: The play sequence's commands

    public func nowPlaying() throws -> NowPlaying {
        // One Apple Event round trip for everything, so that Music is asked as little as possible.
        let reply = try run("""
            tell application "Music"
                set theState to (player state as text)
                try
                    set t to current track
                    return {theState, player position, name of t, artist of t, album of t, duration of t, database ID of t, (class of t as text)}
                on error
                    return {theState}
                end try
            end tell
            """)
        guard reply.numberOfItems >= 1, let stateText = reply.atIndex(1)?.stringValue else { throw MusicError.unreadableReply }
        let state = PlayerState(rawValue: stateText) ?? .other
        guard reply.numberOfItems >= 8, let title = reply.atIndex(3)?.stringValue else {
            return NowPlaying(state: state)
        }
        let position = reply.atIndex(2).flatMap(Self.number)
        let track = TrackInfo(
            title: title, artist: reply.atIndex(4)?.stringValue ?? "", album: reply.atIndex(5)?.stringValue ?? "",
            duration: reply.atIndex(6).flatMap(Self.number), databaseID: Int(reply.atIndex(7)?.int32Value ?? 0),
            fromCatalog: reply.atIndex(8)?.stringValue == "URL track"
        )
        return NowPlaying(state: state, position: position, track: track)
    }

    public func openLocation(_ link: MusicLink) throws {
        // A MusicLink is built from numbers and a two-letter code, so it holds nothing to escape.
        try run("tell application \"Music\" to open location \"\(link.text)\"")
    }

    public func stop() throws { try run("tell application \"Music\" to stop") }
    public func play() throws { try run("tell application \"Music\" to play") }
    public func pause() throws { try run("tell application \"Music\" to pause") }
    public func nextTrack() throws { try run("tell application \"Music\" to next track") }
    public func backTrack() throws { try run("tell application \"Music\" to back track") }

    // MARK: What a trial reads

    /// Music's own volume, 0 to 100. It is read and never set from here.
    public func soundVolume() throws -> Int {
        Int(try run("tell application \"Music\" to get sound volume").int32Value)
    }

    public struct LibraryCounts: Codable, Equatable, Sendable {
        public let tracks: Int
        public let streams: Int
        public let playlists: Int
    }

    /// How many tracks, streams and playlists the library holds. A trial counts them before and
    /// after, because nothing the product does may change them.
    public func libraryCounts() throws -> LibraryCounts {
        let reply = try run("""
            tell application "Music"
                return {count of tracks of library playlist 1, count of URL tracks of library playlist 1, count of user playlists}
            end tell
            """)
        guard reply.numberOfItems == 3 else { throw MusicError.unreadableReply }
        return LibraryCounts(
            tracks: Int(reply.atIndex(1)?.int32Value ?? -1), streams: Int(reply.atIndex(2)?.int32Value ?? -1),
            playlists: Int(reply.atIndex(3)?.int32Value ?? -1)
        )
    }

    public func version() throws -> String {
        try run("tell application \"Music\" to get version").stringValue ?? ""
    }

    // MARK: AppleScript

    @discardableResult
    private func run(_ source: String) throws -> NSAppleEventDescriptor {
        guard isRunning else { throw MusicError.notRunning }
        guard let script = NSAppleScript(source: source) else { throw MusicError.unreadableReply }
        var errorInfo: NSDictionary?
        let reply = script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            let number = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? ""
            switch number {
            case -1743: throw MusicError.notAllowed
            case -1712: throw MusicError.timedOut
            case -600: throw MusicError.notRunning
            default: throw MusicError.failed(number: number, message: message)
            }
        }
        return reply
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
