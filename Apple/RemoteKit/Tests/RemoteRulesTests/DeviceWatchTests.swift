// SPDX-License-Identifier: GPL-3.0-only
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// A device that does not have the playing track's format, and when that is said without a tap.
@MainActor @Suite struct DeviceWatchTests {
    private let clock = HandClock()
    private let watch: DeviceWatch
    private let changes = Changes()

    private final class Changes { var count = 0 }

    init() { watch = DeviceWatch(clock: clock) { [changes] in changes.count += 1 } }

    private static let words = "Device is at 44.1 kHz / 16-bit; track is 96 kHz / 24-bit"
    private static let same = state(.matches, "Device matches the track format")
    private static let other = state(.differs, words)

    /// A device at 44.1 kHz and 16 bits, and what RateCue says of it.
    private static func state(_ match: DeviceMatch?, _ text: String? = nil, player: Player = .playing, switching: Bool = true) -> RemoteState {
        RemoteState(
            music: .init(running: true, player: player), device: .init(rateHz: 44_100, bitDepth: 16, switching: switching, match: match, matchText: text)
        )
    }

    @Test func aDifferenceIsSaidOnceItHasStoodForFiveSeconds() {
        watch.state(Self.same)
        clock.pass(60_000)
        #expect(watch.notice == nil)
        #expect(clock.waiting == 0)

        watch.state(Self.other)
        clock.pass(DeviceWatch.waits - 1)
        #expect(watch.notice == nil)
        #expect(changes.count == 0)
        // No state comes because the time is up. The screen is told.
        clock.pass(1)
        #expect(watch.notice == Self.words)
        #expect(changes.count == 1)
        #expect(clock.waiting == 0)

        // It stays for as long as it is so, and is gone with the state that has it otherwise.
        clock.pass(600_000)
        #expect(watch.notice == Self.words)
        watch.state(Self.same)
        #expect(watch.notice == nil)
        #expect(changes.count == 1)
    }

    @Test func aDeviceThatIsBehindForAMomentAtAChangeOfTrackIsNotSpokenOf() {
        for track in 1...5 {
            watch.state(Self.other)
            clock.pass(DeviceWatch.waits - 1)
            #expect(watch.notice == nil, "track \(track)")
            watch.state(Self.same)
            clock.pass(200)
        }
        clock.pass(600_000)
        #expect(watch.notice == nil)
        #expect(changes.count == 0)
        #expect(clock.waiting == 0)
    }

    @Test func theTimeCountsFromTheFirstStateAndTheWordsAreTheNewest() {
        watch.state(Self.other)
        clock.pass(3_000)
        // A state comes for other reasons too. It has nobody wait longer.
        let next = "Device is at 44.1 kHz / 16-bit; track is 48 kHz / 24-bit"
        watch.state(Self.state(.differs, next))
        clock.pass(1_999)
        #expect(watch.notice == nil)
        clock.pass(1)
        #expect(watch.notice == next)
        // On show, it follows RateCue's words at once.
        watch.state(Self.other)
        #expect(watch.notice == Self.words)
        #expect(changes.count == 1)
    }

    @Test func aPauseAndALostConnectionHaveItBeginAnew() {
        for between in [Self.state(nil, player: .paused), Self.state(.differs, Self.words, player: .paused), nil] {
            watch.state(Self.other)
            clock.pass(4_000)
            watch.state(between)
            clock.pass(4_000)
            #expect(watch.notice == nil)
            watch.state(Self.other)
            clock.pass(4_000)
            #expect(watch.notice == nil)
            clock.pass(1_000)
            #expect(watch.notice == Self.words)
            // What is on show goes at once too, and has to stand anew.
            watch.state(between)
            #expect(watch.notice == nil)
        }
        #expect(changes.count == 3)
        #expect(clock.waiting == 0)
    }

    @Test func whatRateCueMeansAndWhatTheListenerChoseIsNoFault() {
        // The device is ahead of the track on purpose, or at more bits. Or RateCue is not set to switch it, or has no words for it.
        for meant in [
            Self.state(.onPurpose, Self.words), Self.state(.differs, Self.words, switching: false), Self.state(nil, Self.words), Self.state(.differs),
            Self.state(nil)
        ] {
            watch.state(meant)
            clock.pass(600_000)
            #expect(watch.notice == nil)
        }
        #expect(changes.count == 0)
        #expect(clock.waiting == 0)
    }

    @Test func behindTheTapTheDevicesFormatIsSaidOnce() {
        #expect(DeviceWatch.behindTheTap(Self.same, noticed: false) == .init(format: "44.1 kHz / 16-bit", match: "Device matches the track format"))
        // RateCue's words for a difference have the format in them.
        #expect(DeviceWatch.behindTheTap(Self.other, noticed: false) == .init(match: Self.words))
        // While they stand in plain view, the format stands here.
        #expect(DeviceWatch.behindTheTap(Self.other, noticed: true) == .init(format: "44.1 kHz / 16-bit"))
        #expect(DeviceWatch.behindTheTap(Self.state(nil), noticed: false) == .init(format: "44.1 kHz / 16-bit"))
        #expect(DeviceWatch.behindTheTap(RemoteState(music: .init(running: true, player: .playing)), noticed: false) == nil)
    }
}
