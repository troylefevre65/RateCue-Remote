// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// The check for updates: what is read from the list of releases, and what is made of it.
@Suite struct UpdatesTests {
    static func release(_ tag: String, _ title: String = "", at stamp: String? = nil, draft: Bool = false) -> PublishedRelease {
        PublishedRelease(tag: tag, title: title, published: stamp.flatMap { ISO8601DateFormatter().date(from: $0) }, draft: draft)
    }

    /// GitHub's own answer for this project's repository, as it came on Dec 24, 2026, with no login.
    @Test func theListOfReleasesIsReadAsGitHubGivesIt() throws {
        let list = try Releases.parse(try CatalogTests.fixture("releases-ratecue-remote"))
        #expect(list.map(\.tag) == ["helper-0.3.3-34e1f07", "helper-0.3.2-dc8e2dd", "helper-0.3.1-8d9a31e", "helper-0.3.0-b29e0c9"])
        #expect(list.first?.title == "Helper 0.3.3 (build 210)")
        #expect(list.allSatisfy { !$0.draft })
        let newest = try #require(Releases.newest(.helper, among: list))
        #expect(newest == ReleasedBuild(version: "0.3.3", build: 210, commit: "34e1f07", published: ISO8601DateFormatter().date(from: "2026-12-24T22:06:31Z")))
        // No app was released by then.
        #expect(Releases.newest(.app, among: list) == nil)
        // What is no list of releases is said to be none.
        #expect(throws: UpdatesFailure.unreadable) { try Releases.parse(Data(#"{"message":"Not Found"}"#.utf8)) }
        #expect(throws: UpdatesFailure.unreadable) { try Releases.parse(Data("<html>".utf8)) }
        #expect(try Releases.parse(Data("[]".utf8)).isEmpty)
    }

    @Test func aVersionIsLaterByItsNumbers() {
        #expect(Releases.isNewer("0.3.4", than: "0.3.3"))
        #expect(Releases.isNewer("0.10.0", than: "0.9.9"))
        #expect(Releases.isNewer("1.0.0", than: "0.99.99"))
        #expect(!Releases.isNewer("0.3.3", than: "0.3.3"))
        #expect(!Releases.isNewer("0.3.2", than: "0.3.3"))
        #expect(Releases.isNewer("0.4", than: "0.3.9"))
        // What is not a version is later than nothing, and nothing is later than it.
        #expect(!Releases.isNewer("newest", than: "0.3.3"))
        #expect(!Releases.isNewer("0.3.4", than: "0.3.x"))
        #expect(!Releases.isNewer("99999.0.0", than: "0.3.3"))
    }

    @Test func onlyAReleaseWithATagOfTheProgramsKindCounts() {
        let list = [
            Self.release("app-0.2.0-1234abc", "App 0.2.0 (build 12)", at: "2026-12-30T10:00:00Z"),
            Self.release("helper-0.9.0-aaaaaaa", "Helper 0.9.0 (build 300)", at: "2026-12-29T10:00:00Z", draft: true),
            Self.release("helper-0.3.4-bbbbbbb", "Helper 0.3.4 (build 220)", at: "2026-12-25T10:00:00Z"),
            Self.release("helper-0.3.10-ccccccc", "Helper 0.3.10", at: "2026-12-28T10:00:00Z"),
            Self.release("v0.9.5", "RateCue 0.9.5 preview"),
            Self.release("helper-0.4.0", "no commit"),
            Self.release("helper-0.4.x-ddddddd", "no version"),
            Self.release("helper-0.4.0-NOTHEX0", "no commit of a commit's letters"),
            Self.release("helper-0.4.0-eeeeeee-more", "more than a tag has"),
            Self.release("helper-0.4.0-<script>", "nothing a handset should be shown")
        ]
        // The highest version, wherever it stands in the list, and not a draft.
        #expect(Releases.newest(.helper, among: list) == ReleasedBuild(
            version: "0.3.10", build: nil, commit: "ccccccc", published: ISO8601DateFormatter().date(from: "2026-12-28T10:00:00Z")
        ))
        #expect(Releases.newest(.app, among: list)?.version == "0.2.0")
        #expect(Releases.newest(.app, among: list)?.build == 12)
        #expect(Releases.newest(.helper, among: []) == nil)
        // An app for Apple's devices is not the one the phone is told of, whatever its version.
        let both = [Self.release("app-0.2.1-76c565f", at: "2026-12-25T10:00:00Z"), Self.release("ios-1.0.0-ccccccc", at: "2026-12-26T10:00:00Z"), Self.release("apple-1.0.0-ddddddd", at: "2026-12-26T10:00:00Z")]
        #expect(Releases.newest(.app, among: both)?.version == "0.2.1")
        // Of two releases of one version, the one published last.
        let twice = [Self.release("helper-0.3.4-aaaaaaa", at: "2026-12-25T10:00:00Z"), Self.release("helper-0.3.4-bbbbbbb", at: "2026-12-26T10:00:00Z")]
        #expect(Releases.newest(.helper, among: twice)?.commit == "bbbbbbb")
    }

    @Test func theAnswerSaysWhetherANewerHelperIsOutAndLeavesTheAppToTheApp() throws {
        let at = try #require(ISO8601DateFormatter().date(from: "2026-12-25T18:00:00Z"))
        let newest = ReleasedBuild(version: "0.3.4", build: 220, commit: "bbbbbbb", published: at)
        let behind = UpdatesAnswer(lookedAt: at, installed: InstalledHelper(version: "0.3.3", build: 210, commit: "34e1f07"), newestHelper: newest, newestApp: nil)
        #expect(behind.aNewerHelperIsOut)
        let helper = try #require(behind.json["helper"] as? [String: Any])
        #expect(helper["version"] as? String == "0.3.3")
        #expect(helper["build"] as? Int == 210)
        #expect(helper["commit"] as? String == "34e1f07")
        #expect(helper["newer"] as? Bool == true)
        #expect((helper["newest"] as? [String: Any])?["version"] as? String == "0.3.4")
        #expect((helper["newest"] as? [String: Any])?["published"] as? String == "2026-12-25T18:00:00.000Z")
        // No app is released: `app` is there and has no `newest`.
        #expect((behind.json["app"] as? [String: Any])?.isEmpty == true)
        #expect(behind.json["lookedAt"] as? String == "2026-12-25T18:00:00.000Z")
        // The newest one itself, and a build of the source that says neither build nor commit.
        let level = UpdatesAnswer(lookedAt: at, installed: InstalledHelper(version: "0.3.4"), newestHelper: newest, newestApp: nil)
        #expect(!level.aNewerHelperIsOut)
        #expect((level.json["helper"] as? [String: Any])?["newer"] as? Bool == false)
        #expect((level.json["helper"] as? [String: Any])?["build"] == nil)
        // With no helper released, none is newer.
        #expect(!UpdatesAnswer(lookedAt: at, installed: InstalledHelper(version: "0.3.4"), newestHelper: nil, newestApp: nil).aNewerHelperIsOut)
    }

    @Test func thePersonAtATerminalIsToldInSentences() throws {
        let at = try #require(ISO8601DateFormatter().date(from: "2026-12-25T18:05:00Z"))
        let utc = try #require(TimeZone(identifier: "UTC"))
        let newest = ReleasedBuild(version: "0.3.4", build: 220, commit: "bbbbbbb", published: at)
        let app = ReleasedBuild(version: "0.2.0", commit: "1234abc", published: at)
        let behind = UpdatesAnswer(lookedAt: at, installed: InstalledHelper(version: "0.3.3", build: 210, commit: "34e1f07"), newestHelper: newest, newestApp: app)
        #expect(UpdatesWords.lines(behind.json, zone: utc) == [
            "A newer helper is released: 0.3.4 (build 220), built from bbbbbbb, of Dec 25, 2026. This one is 0.3.3 (build 210), built from 34e1f07.",
            "The newest released app for Android is 0.2.0, built from 1234abc, of Dec 25, 2026.",
            "The releases were looked at on Dec 25, 2026 at 6:05 PM."
        ])
        let level = UpdatesAnswer(lookedAt: at, installed: InstalledHelper(version: "0.3.4", build: 220, commit: "bbbbbbb"), newestHelper: newest, newestApp: nil)
        #expect(UpdatesWords.lines(level.json, zone: utc).prefix(2) == [
            "This helper is 0.3.4 (build 220), built from bbbbbbb. No newer one is released.", "No app for Android is released."
        ])
    }

    @Test func eachFailureHasWordsForAHandset() {
        #expect(RemoteError(UpdatesFailure.turnedOff) == RemoteError(.updatesOff, "The check for updates is turned off at the Mac."))
        #expect(RemoteError(UpdatesFailure.noAnswer("the network is down")).code == .updatesUnavailable)
        // The word for the log is not in what a handset is shown.
        #expect(!RemoteError(UpdatesFailure.noAnswer("the network is down")).message.contains("network is down"))
        #expect(RemoteError(UpdatesFailure.limited(retryAfter: 1_200)).retryAfter == 1_200)
        #expect(RemoteError(UpdatesFailure.unreadable).code == .updatesUnavailable)
        #expect(RemoteError(UpdatesFailure.notInThisHelper).code == .updatesUnavailable)
    }
}
