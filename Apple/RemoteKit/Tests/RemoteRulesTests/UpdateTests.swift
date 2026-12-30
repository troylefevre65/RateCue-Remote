// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

/// The check for updates: what the helper's answer is read as, and what Settings says of it. The answers
/// here are written out. The helper's own examples are read from the files in `FixtureTests`.
@Suite struct UpdateTests {
    private func fields(_ text: String) throws -> JSONObject { try #require(JSON(parsing: text)?.asObject, "\(text)") }

    private func reply(_ text: String) throws -> Reply {
        guard case let .reply(reply) = Incoming(reading: text) else { throw Fixtures.NotThere(name: text) }
        return reply
    }

    private func releases(_ text: String) throws -> Releases { try #require(try reply(text).releases, "\(text)") }

    private func refusal(_ text: String) throws -> RemoteError { try #require(try reply(text).error, "\(text)") }

    private let newerHelperAndAnApp = """
        {"id":43,"ok":true,"updates":{
        "app":{"newest":{"build":12,"commit":"1234abc","published":"2026-12-21T15:42:05.120Z","version":"0.2.0"}},
        "helper":{"build":210,"commit":"34e1f07","newer":true,
                  "newest":{"build":220,"commit":"bbbbbbb","published":"2026-12-20T16:42:05.120Z","version":"0.3.4"},"version":"0.3.3"},
        "lookedAt":"2026-12-21T16:42:05.120Z"}}
        """

    private let nothingNewer = """
        {"id":43,"ok":true,"updates":{
        "app":{},
        "helper":{"build":220,"commit":"bbbbbbb","newer":false,
                  "newest":{"build":220,"commit":"bbbbbbb","published":"2026-12-20T16:42:05.120Z","version":"0.3.4"},"version":"0.3.4"},
        "lookedAt":"2026-12-21T16:42:05.120Z"}}
        """

    @Test func theRequestIsOneWordAndSaysWhenTheHelperIsToLookNow() throws {
        #expect(try fields(Request.updates().text(id: 43)) == (try fields(#"{"type":"updates","id":43}"#)))
        #expect(try fields(Request.updates(fresh: true).text(id: 44)) == (try fields(#"{"type":"updates","id":44,"fresh":true}"#)))
    }

    @Test func theHelpersAnswerIsReadAsItSaysIt() throws {
        let newer = try releases(newerHelperAndAnApp)
        #expect(newer.helper == Releases.Release(version: "0.3.3", build: 210, commit: "34e1f07"))
        #expect(newer.newestHelper == Releases.Release(version: "0.3.4", build: 220, commit: "bbbbbbb", published: "2026-12-20T16:42:05.120Z"))
        #expect(newer.helperNewer)
        #expect(newer.lookedAt == "2026-12-21T16:42:05.120Z")

        #expect(try !releases(nothingNewer).helperNewer)

        // A reply to another request has nothing of releases, and an answer that says little is read as far
        // as it goes.
        #expect(try reply(#"{"id":43,"ok":true}"#).releases == nil)
        let bare = try releases(
            #"{"id":43,"ok":true,"updates":{"helper":{"version":"0.3.3","newer":"yes","newest":{"build":220}},"app":{"newest":{"version":""}}}}"#
        )
        #expect(bare.helper == Releases.Release(version: "0.3.3"))
        #expect(!bare.helperNewer, "A word is not a flag.")
        #expect(bare.newestHelper == nil, "A release with no version is none.")
        #expect(bare.lookedAt == nil)
    }

    @Test func settingsSaysWhatIsReleasedInPlainWords() throws {
        #expect(Says.helperRelease(try releases(newerHelperAndAnApp), in: .gmt)
            == "A newer helper is released: 0.3.4 (build 220), built from bbbbbbb, of Dec 20, 2026. The one on the Mac is 0.3.3 (build 210), built from 34e1f07.")
        #expect(Says.helperRelease(try releases(nothingNewer))
            == "The helper on the Mac is 0.3.4 (build 220), built from bbbbbbb. No newer one is released.")
        #expect(Says.helperRelease(Releases(helper: Releases.Release(version: "0.3.3"))) == "No helper is released. The one on the Mac is 0.3.3.")
    }

    @Test func theDayOfATimeIsTheOneWhereTheReaderIs() throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        #expect(Releases.day("2026-12-25T17:00:05.000Z", in: .gmt) == "Dec 25, 2026")
        // What came out in New York on one evening came out in Tokyo on the next morning.
        #expect(Releases.day("2026-12-26T01:46:08.000Z", in: newYork) == "Dec 25, 2026")
        #expect(Releases.day("2026-12-26T01:46:08.000Z", in: try #require(TimeZone(identifier: "Asia/Tokyo"))) == "Dec 26, 2026")
        #expect(Releases.day("2027-01-01T04:59:59Z", in: newYork) == "Dec 31, 2026")
        // A day written alone is said as it is, wherever that is.
        for name in ["Pacific/Honolulu", "UTC", "Pacific/Auckland"] {
            #expect(Releases.day("2027-01-01", in: try #require(TimeZone(identifier: name))) == "Jan 1, 2027", "\(name)")
        }
        #expect(Releases.day("2026-13-25T17:00:05.000Z") == nil)
        #expect(Releases.day("yesterday") == nil)
        #expect(Releases.day(nil) == nil)
    }

    @Test func whyThereIsNothingToSayIsInTheHelpersWordsAndAnOlderHelperSaysNothing() throws {
        let off = try refusal(#"{"error":"updatesOff","id":43,"message":"The check for updates is turned off at the Mac.","ok":false}"#)
        #expect(off.code == Errors.updatesOff)
        #expect(Says.noReleases(off) == "The check for updates is turned off at the Mac.")

        let words = "The releases were asked for too often from this network. They can be looked for again within the hour."
        let limited = try refusal(#"{"error":"updatesUnavailable","id":43,"message":"\#(words)","ok":false,"retryAfter":1200}"#)
        #expect(limited.code == Errors.updatesUnavailable)
        #expect(Says.noReleases(limited) == words)

        // A helper built before the check does not know the request. Settings then has no lines of releases
        // at all.
        let older = try refusal(#"{"error":"badRequest","id":43,"message":"The helper does not know the request \"updates\".","ok":false}"#)
        #expect(Says.noReleases(older) == nil)
    }

    // MARK: What is odd

    @Test func aBuildIsCountedFromOneAndADayIsFollowedByItsTimeOrByNothing() {
        #expect(Releases.Release(["version": " 0.3.4 ", "build": 0]) == Releases.Release(version: "0.3.4"))
        #expect(Releases.Release(["version": "0.3.4", "build": 1])?.build == 1)
        for text in ["2026-12-25 17:00", "2026-12-250", "2026-12-00", "2026-12-32", "2026-00-25"] { #expect(Releases.day(text) == nil, "\(text)") }
    }

    /// How long to wait is said of a search alone.
    @Test func theWaitOfAnotherRefusalIsNotSaid() {
        #expect(Says.refused(RemoteError(code: Errors.updatesUnavailable, message: "Not now.", retryAfter: 1_200)) == "Not now.")
    }
}
