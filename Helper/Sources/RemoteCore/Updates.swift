// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The check for updates: whether a newer helper is released, and which app is the newest.
///
/// The owner asked for it on Dec 24, 2026, for a check that tells and installs nothing. The helper
/// makes it for both programs, since a handset speaks to the helper and to nothing else. A released
/// helper is a release of the project's repository whose tag is `helper-<version>-<commit>`, and a
/// released app is one whose tag is `app-<version>-<commit>`. The helper asks where the releases are
/// published for the list, with no account and no identifier, only when it is asked to and no more
/// often than once a day unless somebody says to look now.

/// One release as the place the releases are published lists it.
public struct PublishedRelease: Equatable, Sendable {
    public var tag: String
    public var title: String
    public var published: Date?
    /// True for a release that is still being written, which is no release yet.
    public var draft: Bool

    public init(tag: String, title: String = "", published: Date? = nil, draft: Bool = false) {
        self.tag = tag
        self.title = title
        self.published = published
        self.draft = draft
    }
}

/// Which of the product's two programs a release is of.
///
/// `app` is the app for Android, which is a file to download. One for Apple's devices is none, and
/// has no tag of this form: the helper would take it for Android's.
public enum ReleaseKind: String, Sendable {
    case helper, app
}

/// A released build, as a handset is told of it.
public struct ReleasedBuild: Equatable, Sendable {
    public var version: String
    /// The build's number, which a release's title has: "Helper 0.3.3 (build 210)".
    public var build: Int?
    /// The commit it was built from, which ends the release's tag.
    public var commit: String
    public var published: Date?

    public init(version: String, build: Int? = nil, commit: String, published: Date? = nil) {
        self.version = version
        self.build = build
        self.commit = commit
        self.published = published
    }

    public var json: [String: Any] {
        var fields: [String: Any] = ["version": version, "commit": commit]
        if let build { fields["build"] = build }
        if let published { fields["published"] = Messages.stamp(published) }
        return fields
    }
}

public enum Releases {
    /// The longest a tag or a title is read. Nothing longer is one of this project's.
    static let longestText = 100

    /// Reads the list of releases as GitHub gives it: an array of objects, of which the tag, the
    /// title, the day and whether it is a draft are taken. Nothing else in the answer is used, and
    /// nothing in it is fetched or followed.
    public static func parse(_ data: Data) throws -> [PublishedRelease] {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { throw UpdatesFailure.unreadable }
        let formatter = ISO8601DateFormatter()
        return list.compactMap { fields in
            guard let tag = fields["tag_name"] as? String, tag.count <= longestText else { return nil }
            return PublishedRelease(
                tag: tag, title: String((fields["name"] as? String ?? "").prefix(longestText)),
                published: (fields["published_at"] as? String).flatMap { formatter.date(from: $0) },
                draft: fields["draft"] as? Bool ?? false
            )
        }
    }

    /// The build a release is of, when its tag is one of that program's: `helper-0.3.3-34e1f07` is
    /// the helper's version 0.3.3, built from `34e1f07`. Nil for any other tag and for a draft. So
    /// what a handset is told holds digits, dots and a commit's letters, whatever the list held.
    public static func build(of release: PublishedRelease, kind: ReleaseKind) -> ReleasedBuild? {
        guard !release.draft, release.tag.hasPrefix(kind.rawValue + "-") else { return nil }
        let rest = release.tag.dropFirst(kind.rawValue.count + 1).split(separator: "-", omittingEmptySubsequences: false)
        guard rest.count == 2, numbers(String(rest[0]))?.count == 3 else { return nil }
        let commit = String(rest[1])
        guard (7...40).contains(commit.count), commit.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) }) else {
            return nil
        }
        return ReleasedBuild(version: String(rest[0]), build: buildNumber(inTitle: release.title), commit: commit, published: release.published)
    }

    /// The newest released build of a program: the one with the highest version, and of several
    /// with one version the one published last.
    public static func newest(_ kind: ReleaseKind, among releases: [PublishedRelease]) -> ReleasedBuild? {
        releases.compactMap { build(of: $0, kind: kind) }.max { one, other in
            if one.version != other.version { return isNewer(other.version, than: one.version) }
            return (one.published ?? .distantPast) < (other.published ?? .distantPast)
        }
    }

    /// True when `version` is a later one than `other`, by its numbers: 0.10.0 is later than 0.9.9.
    /// A version that is not numbers with dots between is later than nothing.
    public static func isNewer(_ version: String, than other: String) -> Bool {
        guard let mine = numbers(version), let theirs = numbers(other) else { return false }
        for index in 0..<max(mine.count, theirs.count) {
            let (one, two) = (index < mine.count ? mine[index] : 0, index < theirs.count ? theirs[index] : 0)
            if one != two { return one > two }
        }
        return false
    }

    /// The numbers of a version, or nil when it is not up to four numbers of up to four digits.
    static func numbers(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard (1...4).contains(part.count), part.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }), let number = Int(part) else { return nil }
            numbers.append(number)
        }
        return numbers
    }

    /// The build's number in a release's title, as the publishing script writes it: "(build 210)".
    static func buildNumber(inTitle title: String) -> Int? {
        guard let open = title.range(of: "(build "), let close = title[open.upperBound...].firstIndex(of: ")") else { return nil }
        let digits = title[open.upperBound..<close]
        guard (1...9).contains(digits.count), digits.unicodeScalars.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }
        return Int(digits)
    }
}

/// The helper that is asked: its version, and its build and commit when its build says them.
public struct InstalledHelper: Equatable, Sendable {
    public var version: String
    public var build: Int?
    public var commit: String?

    public init(version: String, build: Int? = nil, commit: String? = nil) {
        self.version = version
        self.build = build
        self.commit = commit
    }
}

/// What the reply to `updates` gives: the helper that answers, the newest released helper and
/// whether it is a later one, the newest released app, and when the releases were looked at.
public struct UpdatesAnswer: Equatable, Sendable {
    public var lookedAt: Date
    public var installed: InstalledHelper
    public var newestHelper: ReleasedBuild?
    public var newestApp: ReleasedBuild?

    public init(lookedAt: Date, installed: InstalledHelper, newestHelper: ReleasedBuild?, newestApp: ReleasedBuild?) {
        self.lookedAt = lookedAt
        self.installed = installed
        self.newestHelper = newestHelper
        self.newestApp = newestApp
    }

    /// True when a helper with a later version than this one is released.
    public var aNewerHelperIsOut: Bool {
        newestHelper.map { Releases.isNewer($0.version, than: installed.version) } ?? false
    }

    /// `app` has no `newest` while no app is released. The app holds its own version against it:
    /// the helper does not know which app a handset runs.
    public var json: [String: Any] {
        var helper: [String: Any] = ["version": installed.version, "newer": aNewerHelperIsOut]
        if let build = installed.build { helper["build"] = build }
        if let commit = installed.commit { helper["commit"] = commit }
        if let newestHelper { helper["newest"] = newestHelper.json }
        var app: [String: Any] = [:]
        if let newestApp { app["newest"] = newestApp.json }
        return ["lookedAt": Messages.stamp(lookedAt), "helper": helper, "app": app]
    }
}

/// Where the releases are published, asked for the list of them. The tests answer from records.
public protocol ReleaseLooking: Sendable {
    func releases() throws -> [PublishedRelease]
}

/// Why there is nothing to say of the releases.
public enum UpdatesFailure: Error, Equatable, Sendable {
    /// The check was turned off at the Mac. Nothing is asked of anybody.
    case turnedOff
    /// This helper was started with no way to the releases.
    case notInThisHelper
    /// The place was asked too often from this network, and says when it answers again.
    case limited(retryAfter: Int?)
    /// It did not answer, with a word for the helper's log.
    case noAnswer(String)
    /// What came was no list of releases.
    case unreadable
}

extension RemoteError {
    /// What a failure to look for releases is called on the wire, in words for a handset's screen.
    public init(_ failure: UpdatesFailure) {
        switch failure {
        case .turnedOff:
            self.init(.updatesOff, "The check for updates is turned off at the Mac.")
        case .notInThisHelper:
            self.init(.updatesUnavailable, "This helper was started with no way to look for releases.")
        case let .limited(retryAfter):
            self.init(.updatesUnavailable, "The releases were asked for too often from this network. They can be looked for again within the hour.", retryAfter: retryAfter)
        case .noAnswer:
            self.init(.updatesUnavailable, "The place the releases are published did not answer.")
        case .unreadable:
            self.init(.updatesUnavailable, "The list of releases came in a form the helper could not read.")
        }
    }
}

/// What the reply to `updates` says, in sentences for a person at a terminal. The helper's own
/// command and `remotectl` both say it so.
public enum UpdatesWords {
    public static func lines(_ found: [String: Any], zone: TimeZone = .current) -> [String] {
        let helper = found["helper"] as? [String: Any] ?? [:]
        var lines: [String] = []
        if let newest = helper["newest"] as? [String: Any] {
            if helper["newer"] as? Bool == true {
                lines.append("A newer helper is released: \(name(newest))\(day(newest, zone)). This one is \(name(helper)).")
            } else {
                lines.append("This helper is \(name(helper)). No newer one is released.")
            }
        } else {
            lines.append("This helper is \(name(helper)). No helper is released.")
        }
        if let app = (found["app"] as? [String: Any])?["newest"] as? [String: Any] {
            lines.append("The newest released app for Android is \(name(app))\(day(app, zone)).")
        } else {
            lines.append("No app for Android is released.")
        }
        if let looked = (found["lookedAt"] as? String).flatMap({ date($0) }) {
            lines.append("The releases were looked at on \(words(looked, "MMM d, yyyy 'at' h:mm a", zone)).")
        }
        return lines
    }

    /// A build by its version, its build's number and its commit, as far as each is given.
    static func name(_ build: [String: Any]) -> String {
        "\(build["version"] as? String ?? "?")" + ((build["build"] as? Int).map { " (build \($0))" } ?? "")
            + ((build["commit"] as? String).map { ", built from \($0)" } ?? "")
    }

    static func day(_ build: [String: Any], _ zone: TimeZone) -> String {
        (build["published"] as? String).flatMap { date($0) }.map { ", of \(words($0, "MMM d, yyyy", zone))" } ?? ""
    }

    static func date(_ stamp: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: stamp)
    }

    static func words(_ date: Date, _ format: String, _ zone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}
