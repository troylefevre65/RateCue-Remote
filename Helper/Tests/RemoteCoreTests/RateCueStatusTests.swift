// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct RateCueStatusTests {
    /// A snapshot with the fields RateCue 0.9.2 writes that the remote reads, and one it does not.
    static func snapshot(_ fields: String, schema: Int = 2) -> Data {
        Data("""
            {"schemaVersion": \(schema), "snapshotAt": "2026-12-21T16:47:13Z", "processIdentifier": 70548,
             "menuTitle": "RateCue", "aFieldOfALaterVersion": true, \(fields)}
            """.utf8)
    }

    static let stamp = ISO8601DateFormatter().date(from: "2026-12-21T16:47:13Z")!

    @Test func aConfirmedFormatReadsAsRateCueShowsIt() throws {
        let status = try RateCueStatus.parse(Self.snapshot("""
            "playbackState": "playing", "displayRateHz": 96000, "displayBitDepth": 24, "displayLossy": false,
            "certaintyLevel": "decoderConfirmed", "certainty": "Confirmed by Music's decoder",
            "deviceRateHz": 96000, "deviceBitDepth": 24, "musicVolume": 100
            """))
        #expect(status.text == "96 kHz / 24-bit")
        #expect(status.confirmed)
        #expect(status.certainty == "Confirmed by Music's decoder")
        #expect(status.deviceRateHz == 96000)
        #expect(status.musicVolume == 100)
        #expect(status.processIdentifier == 70548)
    }

    @Test func anEstimateIsMarked() throws {
        let status = try RateCueStatus.parse(Self.snapshot("""
            "displayRateHz": 44100, "displayBitDepth": 16, "certaintyLevel": "estimated"
            """))
        #expect(status.text == "≈44.1 kHz / 16-bit")
        #expect(!status.confirmed)
    }

    @Test func lossyAndDolbyAtmosAndNoDepthReadAsRateCueShowsThem() throws {
        let lossy = try RateCueStatus.parse(Self.snapshot(#""displayRateHz": 44100, "displayLossy": true, "certaintyLevel": "trackKind""#))
        #expect(lossy.text == "≈44.1 kHz / lossy")
        let atmos = try RateCueStatus.parse(Self.snapshot(#""displayRateHz": 48000, "displayLossy": true, "displayDolbyAtmos": true, "certaintyLevel": "decoderConfirmed""#))
        #expect(atmos.text == "48 kHz / Dolby Atmos")
        let noDepth = try RateCueStatus.parse(Self.snapshot(#""displayRateHz": 176400, "certaintyLevel": "estimated""#))
        #expect(noDepth.text == "≈176.4 kHz / —")
    }

    @Test func noRateIsNoFormat() throws {
        let status = try RateCueStatus.parse(Self.snapshot(#""playbackState": "stopped", "certaintyLevel": "unknown""#))
        #expect(status.text == nil)
        #expect(!status.confirmed)
    }

    @Test func aSnapshotOlderThanFiveSecondsIsNotFresh() throws {
        let status = try RateCueStatus.parse(Self.snapshot(#""certaintyLevel": "unknown""#))
        #expect(status.isFresh(at: Self.stamp.addingTimeInterval(0)))
        #expect(status.isFresh(at: Self.stamp.addingTimeInterval(5)))
        #expect(!status.isFresh(at: Self.stamp.addingTimeInterval(5.5)))
        // A snapshot from well ahead of the clock is not trusted either.
        #expect(!status.isFresh(at: Self.stamp.addingTimeInterval(-30)))
    }

    @Test func whatIsNotASnapshotIsRefused() {
        #expect(throws: RateCueStatus.Failure.notASnapshot) { try RateCueStatus.parse(Data("{}".utf8)) }
        #expect(throws: RateCueStatus.Failure.notASnapshot) { try RateCueStatus.parse(Data("not json".utf8)) }
        #expect(throws: RateCueStatus.Failure.unsupportedSchema(1)) {
            try RateCueStatus.parse(Self.snapshot(#""certaintyLevel": "unknown""#, schema: 1))
        }
    }
}
