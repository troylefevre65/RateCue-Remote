// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Whether macOS lets the helper use Apple Music for the account Music is signed in to.
///
/// It is not what stands between the helper and Apple. On Dec 23, 2026 a helper built by the package
/// and started from a terminal was told `allowed` with nobody having been asked. So the helper has
/// a switch of its own for Home, off until the person at the Mac turns it on, and this is looked at
/// after it.
public enum HomeLeave: String, Equatable, Sendable {
    /// macOS has not asked yet. Nothing has been sent to Apple, and nothing is until it has.
    case notAsked
    case allowed
    case refused
    /// The Mac is set to let no program use Apple Music, and the person at it cannot change that.
    case restricted
}

/// One thing Apple Music has picked for the listener, as Apple Music gives it and before the helper
/// has decided what to make of it.
public struct HomePick: Equatable, Sendable {
    public var kind: HomeLine.Kind
    /// Apple Music's own identifier for it, as text.
    public var id: String
    public var title: String
    /// An album's artist, or whose a playlist is. Empty where Apple Music gives none.
    public var artist: String
    public var trackCount: Int?

    public init(kind: HomeLine.Kind, id: String, title: String, artist: String = "", trackCount: Int? = nil) {
        self.kind = kind
        self.id = id
        self.title = title
        self.artist = artist
        self.trackCount = trackCount
    }
}

/// One part of Apple Music's Home as Apple Music gives it: its picks under a title, with a reason
/// where there is one.
public struct HomeRecommendation: Equatable, Sendable {
    public var title: String?
    public var reason: String?
    public var picks: [HomePick]

    public init(title: String? = nil, reason: String? = nil, picks: [HomePick]) {
        self.title = title
        self.reason = reason
        self.picks = picks
    }
}

/// One line of Home as a handset is given it. It has a reference when the helper plays what it
/// names, and none when it does not. A handset shows a line with no reference and offers nothing
/// for it.
public struct HomeLine: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable { case album, playlist, station }

    public var kind: Kind
    public var title: String
    public var artist = ""
    public var trackCount: Int?
    public var item: ItemReference?

    public init(kind: Kind, title: String, artist: String = "", trackCount: Int? = nil, item: ItemReference? = nil) {
        self.kind = kind
        self.title = title
        self.artist = artist
        self.trackCount = trackCount
        self.item = item
    }

    public var json: [String: Any] {
        var fields: [String: Any] = ["kind": kind.rawValue, "title": title]
        if !artist.isEmpty { fields["artist"] = artist }
        if let trackCount { fields["trackCount"] = trackCount }
        if let item { fields["item"] = item.json }
        return fields
    }
}

/// One part of Home under the title Apple Music gives it. The words are Apple Music's, passed on.
public struct HomeSection: Equatable, Sendable {
    public var title: String
    public var reason: String?
    public var lines: [HomeLine]

    public init(title: String, reason: String? = nil, lines: [HomeLine]) {
        self.title = title
        self.reason = reason
        self.lines = lines
    }

    public var json: [String: Any] {
        var fields: [String: Any] = ["title": title, "items": lines.map(\.json)]
        if let reason { fields["reason"] = reason }
        return fields
    }
}

/// Home as the reply to `home` gives it: its sections, in the order Apple Music has them.
public struct HomeListing: Equatable, Sendable {
    public var sections: [HomeSection]

    public init(sections: [HomeSection]) {
        self.sections = sections
    }

    public var json: [String: Any] { ["sections": sections.map(\.json)] }

    public var lines: Int { sections.reduce(0) { $0 + $1.lines.count } }
    /// How many of the lines have a reference, and so can be chosen on a handset.
    public var offered: Int { sections.reduce(0) { $0 + $1.lines.filter { $0.item != nil }.count } }
}

/// Makes the list a handset is given out of what Apple Music gave.
public enum HomeBuilder {
    /// The most sections given, and the most lines in one. Apple Music gives fewer of each.
    public static let mostSections = 40
    public static let mostLines = 40
    /// The longest a title, a reason or a name is passed on, in characters.
    public static let longestText = 200

    /// An album of the catalog gets the reference a search gives for it, so that a handset lists
    /// its tracks and plays it as it does a found album. A playlist of Apple Music's and a station
    /// get none: the specification offers neither. With `onlyWhatPlays` a line with no reference
    /// is left out. A pick with no title is left out, and so is a section with no line left in it.
    public static func listing(from recommendations: [HomeRecommendation], onlyWhatPlays: Bool) -> HomeListing {
        var sections: [HomeSection] = []
        for recommendation in recommendations {
            var lines: [HomeLine] = []
            for pick in recommendation.picks {
                let title = text(pick.title)
                guard !title.isEmpty else { continue }
                var item: ItemReference?
                if pick.kind == .album, let albumID = catalogAlbum(pick.id) { item = .catalog(albumID: albumID, trackID: nil) }
                if onlyWhatPlays, item == nil { continue }
                let count = pick.trackCount.flatMap { $0 > 0 ? $0 : nil }
                lines.append(HomeLine(kind: pick.kind, title: title, artist: text(pick.artist), trackCount: count, item: item))
                if lines.count == mostLines { break }
            }
            guard !lines.isEmpty else { continue }
            let reason = text(recommendation.reason ?? "")
            sections.append(HomeSection(title: text(recommendation.title ?? ""), reason: reason.isEmpty ? nil : reason, lines: lines))
            if sections.count == mostSections { break }
        }
        return HomeListing(sections: sections)
    }

    /// The catalog's number for an album, from Apple Music's identifier for it. An album of the
    /// catalog has a number there. An album of the listener's own library has an identifier that
    /// is no number, and no search would find it.
    public static func catalogAlbum(_ id: String) -> Int? {
        guard !id.isEmpty, id.count <= 15, id.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }),
              let number = Int(id), number > 0 else { return nil }
        return number
    }

    static func text(_ words: String) -> String {
        String(words.trimmingCharacters(in: .whitespacesAndNewlines).prefix(longestText))
    }
}

/// Why there is no Home to give.
public enum HomeFailure: Error, Equatable, Sendable {
    /// Home has not been turned on at the Mac, or was turned off there. Nothing is sent to Apple.
    case turnedOff
    /// macOS has not let the helper use Apple Music: not asked yet, refused, or not this Mac's to give.
    case leave(HomeLeave)
    /// Music at the Mac is signed in to no Apple Account.
    case notSignedIn
    /// Apple Music's privacy notice has not been agreed to at the Mac.
    case privacyNoticeNotAgreed
    /// Apple gave the helper nothing to show which developer asks. That is so for a helper that is
    /// not signed by its developer, or that Apple does not have registered for MusicKit.
    case developerNotKnown
    /// The account has no Apple Music subscription, or Apple would not say for whom it answers.
    case accountRefused
    /// This helper was started with no way to Apple Music.
    case notInThisHelper
    /// Anything else, with a word for the helper's log.
    case noAnswer(String)
}

extension RemoteError {
    /// What a failure to get Home is called on the wire, in words for a handset's screen. The app
    /// shows them under its search field, at about 45 letters to a line, and three lines read
    /// well: so each is a sentence or two, and none has a command in it, which the phone would
    /// break at a hyphen. The helper's own commands at the Mac say which command does what.
    public init(_ failure: HomeFailure) {
        switch failure {
        case .turnedOff:
            self.init(.homeNotAllowed, "Apple Music's Home is off at the Mac. The helper's setup turns it on there.")
        case .leave(.notAsked):
            self.init(.homeNotAllowed, "macOS has not yet said whether the helper may use Apple Music. Its question may be waiting on the Mac's screen.")
        case .leave(.refused):
            self.init(.homeNotAllowed, "macOS has not let the helper use Apple Music. It is allowed at the Mac, in Privacy & Security, under Media & Apple Music.")
        case .leave(.restricted):
            self.init(.homeNotAllowed, "This Mac is set to let no program use Apple Music.")
        case .leave(.allowed):
            self.init(.homeUnavailable, "Apple Music gave no Home.")
        case .notSignedIn:
            self.init(.homeUnavailable, "Music at the Mac is not signed in to an Apple Account.")
        case .privacyNoticeNotAgreed:
            self.init(.homeUnavailable, "Apple Music's privacy notice has not been agreed to at the Mac. Music shows it there.")
        case .developerNotKnown:
            // Not a failure of the moment: it stands until the helper's developer has it registered,
            // and a search needs none of it. So it is answered as Home that is not allowed, which a
            // handset says in plain words after its words for searching, and not as a warning.
            self.init(.homeNotAllowed, "Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac.")
        case .accountRefused:
            self.init(.homeUnavailable, "Apple Music gave no Home for the account at the Mac. Home takes an Apple Music subscription.")
        case .notInThisHelper:
            self.init(.homeUnavailable, "This helper was started with no way to Apple Music's Home.")
        case .noAnswer:
            self.init(.homeUnavailable, "Apple Music did not answer.")
        }
    }
}
