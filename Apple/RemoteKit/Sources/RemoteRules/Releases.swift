// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What the helper says of the releases, in the reply to `updates`: which helper answers, which
/// released helper is the newest, and whether it is a later one.
///
/// The helper looks, where the project is published, and compares its own version for itself. It
/// fetches and installs nothing. What it says of an app is of the app for Android, which is released
/// as a file. The app for Apple's devices is not, so nothing here is held against its own version.
public struct Releases: Equatable, Sendable {
    /// One build of the helper: its version, and its build's number, its commit and the time it was
    /// published where each is said.
    public struct Release: Equatable, Sendable {
        public var version: String
        public var build: Int?
        public var commit: String?
        public var published: String?

        public init(version: String, build: Int? = nil, commit: String? = nil, published: String? = nil) {
            self.version = version
            self.build = build
            self.commit = commit
            self.published = published
        }

        /// Nil for what names no version.
        init?(_ fields: JSONObject) {
            guard let version = fields.words("version"), version.utf16.count <= Releases.longest,
                  !version.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else { return nil }
            self.init(
                version: version, build: fields.whole("build").flatMap { $0 > 0 ? $0 : nil },
                commit: Releases.word(fields.text("commit")), published: Releases.word(fields.text("published"))
            )
        }
    }

    /// When the helper last looked at the releases, as it wrote it: a time in UTC.
    public var lookedAt: String?
    /// The helper that answers.
    public var helper: Release?
    /// The newest released helper. Nil when none is released.
    public var newestHelper: Release?
    /// True when the newest released helper has a later version than the one that answers. That is the
    /// helper's own comparing.
    public var helperNewer: Bool

    public init(lookedAt: String? = nil, helper: Release? = nil, newestHelper: Release? = nil, helperNewer: Bool = false) {
        self.lookedAt = lookedAt
        self.helper = helper
        self.newestHelper = newestHelper
        self.helperNewer = helperNewer
    }

    /// Reads the `updates` of a reply. What is not said is left out, and nothing is made up for it.
    init(_ fields: JSONObject) {
        let helper = fields.part("helper")
        self.init(
            lookedAt: Self.word(fields.text("lookedAt")), helper: helper.flatMap(Release.init),
            newestHelper: helper?.part("newest").flatMap(Release.init), helperNewer: helper?.flag("newer") == true
        )
    }

    /// Counted in UTF-16, as every length here.
    static let longest = 40

    /// One word of forty characters at most, as a commit and a time are.
    static func word(_ text: String?) -> String? { text.flatMap { (1...longest).contains($0.utf16.count) && !$0.hasSpaceOrControl ? $0 : nil } }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    /// The day of a time the helper wrote, in words: `Dec 25, 2026` from `2026-12-26T01:46:08.000Z`,
    /// read in New York. The helper writes its times in UTC, by which what was released in America on
    /// one evening is of the next day. What is written as a day alone is said as it is. Nil for what
    /// does not begin with a day.
    public static func day(_ time: String?, in zone: TimeZone = .autoupdatingCurrent) -> String? {
        if let at = Stamp.millis(time) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let there = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(at) / 1_000))
            guard let year = there.year, let month = there.month, let day = there.day else { return nil }
            return "\(months[month - 1]) \(day), \(year)"
        }
        guard let time, time.count == 10 || time.dropFirst(10).first == "T" else { return nil }
        let parts = time.prefix(10).split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2], parts.allSatisfy({ $0.unicodeScalars.allSatisfy { ("0"..."9").contains($0) } }),
              let month = Int(parts[1]), (1...12).contains(month), let day = Int(parts[2]), (1...31).contains(day) else { return nil }
        return "\(months[month - 1]) \(day), \(parts[0])"
    }
}
