// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// What RateCue tells a remote while it runs against made-up devices and a made-up Music, held against what is so there. RateCue's own
/// test makes the cases and the helper's code the events. `Protocol/replay` has them, one on a line, and a page that says how they are
/// made. The test of the Kotlin reads the same lines.
///
/// What stands on the screen has to be true in every one of them.
@Suite struct ReplayTests {
    private struct Case: CustomStringConvertible {
        var name: String
        var state: RemoteState
        /// The stream that is heard. One that is not lossless has no bits.
        var heard: (rate: Int, bits: Int?)
        /// What the device is at.
        var has: (rate: Int, bits: Int)

        var match: DeviceMatch? { state.device?.match }
        /// The stream as RateCue writes it.
        var inWords: String { heard.bits.map { FormatWords.format(heard.rate, $0) } ?? "\(FormatWords.rate(heard.rate)) / lossy" }
        var deviceHasIt: Bool { has.rate == heard.rate && (heard.bits == nil || has.bits == heard.bits) }
        /// The device's format as the app writes it. A device may give its rate and not its bits, and nothing is said of them then.
        var deviceInWords: String { FormatWords.format(has.rate, state.device?.bitDepth == nil ? nil : has.bits) }
        /// What there is to see of the device without a tap, once it has stood for its time.
        var seen: DeviceWatch.Shown? {
            let clock = HandClock(), watch = DeviceWatch(clock: clock) {}
            watch.inSight = true
            watch.state(state)
            clock.pass(DeviceWatch.waits)
            return watch.shown
        }

        var description: String {
            "\(name): \(state.format.text ?? "no format"), \(state.device?.matchText ?? "nothing of the device"). Heard is \(inWords), "
                + "with the device at \(FormatWords.format(has.rate, has.bits))"
        }
    }

    private let cases: [Case]

    init() throws {
        cases = try Fixtures.lines("replay/ratecue-states.jsonl").map { line in
            let isSo = try #require(line.part("isSo"))
            return Case(
                name: try #require(line.text("name")), state: try #require(line.part("event").flatMap(RemoteState.init)),
                heard: (try #require(isSo.whole("rateHz")), isSo.whole("bitDepth")),
                has: (try #require(isSo.whole("deviceRateHz")), try #require(isSo.whole("deviceBitDepth")))
            )
        }
    }

    /// Fails with the cases in which it does not hold. With none to hold it for, it says nothing.
    private func holds(_ of: [Case], _ what: (Case) -> Bool, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(!of.isEmpty, sourceLocation: sourceLocation)
        #expect(of.filter { !what($0) }.map(\.description) == [], sourceLocation: sourceLocation)
    }

    @Test func aFormatInGreenIsTheOneThatIsHeard() {
        holds(cases.filter(\.state.format.confirmed)) {
            $0.state.format.text == $0.inWords && $0.state.format.rateHz == $0.heard.rate && $0.state.format.bitDepth == $0.heard.bits
        }
        // One that RateCue is not sure of says so itself, and is never in green.
        holds(cases.filter { !$0.state.format.confirmed }) { $0.state.format.text?.hasPrefix("≈") == true }
    }

    @Test func theDeviceHasTheFormatThatIsGivenForIt() {
        let given = cases.filter { $0.state.device != nil }
        holds(given) { $0.state.device.map(FormatWords.device) == $0.deviceInWords }
        // It stands behind the tap on a line of its own, or in RateCue's words on the two.
        holds(given) { one in
            DeviceWatch.behindTheTap(one.state, noticed: false).map { $0.format == one.deviceInWords || $0.match?.contains(one.deviceInWords) == true } == true
        }
        // Where what plays is shown alone, as on an Apple TV that is let be, its format stands, or RateCue's words do.
        holds(given) { one in
            DeviceWatch.standingAlone(one.state, seen: one.seen).map { $0.format == one.deviceInWords || $0.format == nil && $0.match == one.state.device?.matchText } == true
        }
        let without = cases.filter { $0.state.device == nil }
        holds(without) { DeviceWatch.behindTheTap($0.state, noticed: false) == nil && DeviceWatch.standingAlone($0.state, seen: $0.seen) == nil }
    }

    @Test func whatIsSaidOfTheTwoIsSo() {
        holds(cases.filter { $0.match == .differs }) { !$0.deviceHasIt }
        let matching = cases.filter { $0.match == .matches }
        holds(matching) { $0.has.rate == $0.heard.rate }
        // These words are for a device that is known to have the bits as well, where the stream has any. The others say what is with those.
        holds(matching.filter { $0.state.device?.matchText == "Device matches the track format" }) {
            $0.deviceHasIt && ($0.heard.bits == nil || $0.state.device?.bitDepth != nil)
        }
        // Where the words end in the track's format, it is the one that is heard.
        func named(_ one: Case) -> String? {
            guard let words = one.state.device?.matchText else { return nil }
            return ["track is ", "track to "].compactMap { words.range(of: $0) }.first.map { String(words[$0.upperBound...]) }
        }
        holds(cases.filter { named($0) != nil }) { named($0) == $0.inWords }
    }

    @Test func theFormatIsMarkedWhereTheDeviceDiffersAndNowhereElse() {
        func isMarked(_ one: Case) -> Bool { one.state.device?.switching == true && one.match != nil && one.match != .matches }
        // Only the one that RateCue does not mean to differ has a notice, in RateCue's words.
        holds(cases.filter(isMarked)) {
            $0.seen == .init(mark: $0.match!, notice: $0.match == .differs ? $0.state.device?.matchText : nil)
        }
        holds(cases.filter { !isMarked($0) }) { $0.seen == nil }
    }
}
