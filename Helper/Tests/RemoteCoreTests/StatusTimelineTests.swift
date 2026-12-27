// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

@Suite struct StatusTimelineTests {
    /// RateCue's status with a track's format and a device's, as its snapshot gives them.
    static func status(
        track: (rate: Int, depth: Int?)?, device: (rate: Int, depth: Int?)?, level: String = "decoderConfirmed",
        playback: String = "playing", more: String = ""
    ) throws -> RateCueStatus {
        var fields = [#""playbackState": "\#(playback)", "certaintyLevel": "\#(level)""#]
        if let track {
            fields.append(#""displayRateHz": \#(track.rate)"#)
            if let depth = track.depth { fields.append(#""displayBitDepth": \#(depth)"#) }
        }
        if let device {
            fields.append(#""deviceRateHz": \#(device.rate)"#)
            if let depth = device.depth { fields.append(#""deviceBitDepth": \#(depth)"#) }
        }
        if !more.isEmpty { fields.append(more) }
        return try RateCueStatus.parse(RateCueStatusTests.snapshot(fields.joined(separator: ", ")))
    }

    @Test func theDeviceReadsInRateCuesForm() throws {
        #expect(try Self.status(track: nil, device: (96_000, 24)).deviceText == "96 kHz / 24-bit")
        #expect(try Self.status(track: nil, device: (44_100, 16)).deviceText == "44.1 kHz / 16-bit")
        #expect(try Self.status(track: nil, device: (176_400, nil)).deviceText == "176.4 kHz / —")
        #expect(try Self.status(track: (44_100, 16), device: nil).deviceText == nil)
    }

    @Test func theDeviceMatchesByRateAndByDepthWhereBothAreGiven() throws {
        #expect(try Self.status(track: (96_000, 24), device: (96_000, 24)).deviceMatchesTrack == true)
        #expect(try Self.status(track: (96_000, 24), device: (44_100, 16)).deviceMatchesTrack == false)
        #expect(try Self.status(track: (44_100, 16), device: (44_100, 24)).deviceMatchesTrack == false)
        // Where one side gives no depth, the rate decides.
        #expect(try Self.status(track: (44_100, nil), device: (44_100, 24)).deviceMatchesTrack == true)
        #expect(try Self.status(track: (48_000, 24), device: (48_000, nil)).deviceMatchesTrack == true)
        // A lossy track has no bit depth to match.
        #expect(try Self.status(track: (44_100, nil), device: (44_100, 16), more: #""displayLossy": true"#).deviceMatchesTrack == true)
    }

    @Test func thereIsNoMatchToSpeakOfWithoutBothFormatsOrForDolbyAtmos() throws {
        #expect(try Self.status(track: nil, device: (96_000, 24)).deviceMatchesTrack == nil)
        #expect(try Self.status(track: (96_000, 24), device: nil).deviceMatchesTrack == nil)
        #expect(try Self.status(track: (48_000, nil), device: (48_000, 24), more: #""displayDolbyAtmos": true"#).deviceMatchesTrack == nil)
    }

    /// RateCue knows why it holds a device as it is, and the two formats do not show it.
    @Test func rateCuesOwnWordOnTheMatchGoesBeforeTheTwoFormats() throws {
        let more = { (word: String) in "\"deviceMatch\": \"\(word)\"" }
        #expect(try Self.status(track: (44_100, 16), device: (44_100, 24), more: more("onPurpose")).deviceMatchesTrack == true)
        #expect(try Self.status(track: (192_000, 24), device: (96_000, 24), more: more("matches")).deviceMatchesTrack == true)
        #expect(try Self.status(track: (44_100, 16), device: (44_100, 16), more: more("differs")).deviceMatchesTrack == false)
        #expect(try Self.status(track: (44_100, 16), device: (44_100, 24), more: more("aWordOfALaterVersion")).deviceMatchesTrack == false)
    }

    @Test func onlyChangesAreKept() throws {
        var timeline = StatusTimeline()
        let before = try Self.status(track: (44_100, 16), device: (44_100, 16))
        let after = try Self.status(track: (96_000, 24), device: (96_000, 24))
        timeline.note(before, switcher: "Device already at 44.1 kHz / 16-bit; no change needed.", at: 0)
        timeline.note(before, switcher: "Device already at 44.1 kHz / 16-bit; no change needed.", at: 0.25)
        timeline.note(before, switcher: "Switching to 96 kHz / 24-bit from decoder evidence…", at: 2.504)
        timeline.note(after, switcher: "Device set to 96 kHz / 24-bit.", at: 4.75)
        timeline.note(after, switcher: "Device set to 96 kHz / 24-bit.", at: 7)
        #expect(timeline.readings.map(\.at) == [0, 2.5, 4.75])
        #expect(timeline.readings.last?.switcher == "Device set to 96 kHz / 24-bit.")
        #expect(timeline.deviceFormats == ["44.1 kHz / 16-bit", "96 kHz / 24-bit"])
        #expect(timeline.deviceChanges == 1)
        #expect(timeline.lastDeviceChangeAt == 4.75)
    }

    @Test func aStepUpShowsAsTwoFormatsOfTheTrackAndTheDeviceFollowing() throws {
        var timeline = StatusTimeline()
        timeline.note(try Self.status(track: (44_100, 16), device: (96_000, 24)), at: 0)
        timeline.note(try Self.status(track: (44_100, 16), device: (44_100, 16)), at: 2)
        timeline.note(try Self.status(track: (192_000, 24), device: (44_100, 16)), at: 9)
        timeline.note(try Self.status(track: (192_000, 24), device: (192_000, 24)), at: 11)
        #expect(timeline.trackFormats == ["44.1 kHz / 16-bit", "192 kHz / 24-bit"])
        #expect(timeline.deviceFormats == ["96 kHz / 24-bit", "44.1 kHz / 16-bit", "192 kHz / 24-bit"])
        #expect(timeline.deviceChanges == 2)
        #expect(timeline.lastDeviceChangeAt == 11)
    }

    @Test func aStatusThatCannotBeTrustedIsAReadingOfItsOwn() throws {
        var timeline = StatusTimeline()
        let playing = try Self.status(track: (48_000, 24), device: (48_000, 24))
        timeline.note(playing, at: 0)
        timeline.note(nil, switcher: "A line of a status that was not trusted", at: 3)
        timeline.note(nil, at: 4)
        timeline.note(playing, at: 6)
        #expect(timeline.readings.map(\.available) == [true, false, true])
        #expect(timeline.readings[1].switcher == nil)
        // The device did not change: for three seconds nothing was known of it.
        #expect(timeline.deviceChanges == 0)
        #expect(timeline.lastDeviceChangeAt == nil)
    }

    @Test func aTimelineWithNoDeviceHasNoChanges() throws {
        var timeline = StatusTimeline()
        timeline.note(try Self.status(track: (44_100, 16), device: nil), at: 0)
        #expect(timeline.deviceFormats.isEmpty)
        #expect(timeline.deviceChanges == 0)
        #expect(timeline.trackFormats == ["44.1 kHz / 16-bit"])
    }
}
