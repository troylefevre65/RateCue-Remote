// SPDX-License-Identifier: GPL-3.0-only
import RemoteTestSupport
import Testing
@testable import RemoteRules

/// Which states are shown as they come, and which one waits.
@MainActor @Suite struct StateWatchTests {
    private let clock = HandClock()

    /// The states as they were shown: a track by its title, a state without one by its notices, and no state as a dash.
    private final class Shown { var all: [String] = [] }

    private func begin() -> (StateWatch, Shown) {
        let shown = Shown()
        let watch = StateWatch(clock: clock) { state in
            shown.all.append(state.map { $0.track?.title ?? "none " + $0.notices.joined(separator: ",") } ?? "-")
        }
        return (watch, shown)
    }

    private func state(_ title: String?, notices: [String] = [], running: Bool = true) -> RemoteState {
        var state = RemoteState(music: .init(running: running, allowed: true, player: title == nil ? .stopped : .playing, volume: nil), format: .init(available: false))
        state.track = title.map { RemoteState.Track(title: $0, artist: "", album: "", fromCatalog: false) }
        state.notices = notices
        return state
    }

    private var unanswered: RemoteState { state(nil, notices: [Notices.musicNotAnswering]) }

    @Test func whatHasATrackIsShownAsItComes() {
        let (watch, shown) = begin()
        watch.came(state("One"))
        watch.came(state("Two"))
        #expect(shown.all == ["One", "Two"])
    }

    @Test func oneLookThatFailedIsNotShown() {
        let (watch, shown) = begin()
        watch.came(state("One"))
        watch.came(unanswered)
        clock.pass(250)
        watch.came(state("One"))
        clock.pass(60_000)
        #expect(shown.all == ["One", "One"])
    }

    @Test func aMusicThatGoesOnNotAnsweringIsShownAfterAWhile() {
        let (watch, shown) = begin()
        watch.came(state("One"))
        watch.came(unanswered)
        clock.pass(StateWatch.waits - 1)
        #expect(shown.all == ["One"])
        // Another such look has it wait no longer, and the newest is the one that is shown.
        watch.came(state(nil, notices: [Notices.musicNotAnswering, Notices.rateCueNotRunning]))
        clock.pass(1)
        #expect(shown.all == ["One", "none musicNotAnswering,ratecueNotRunning"])
        watch.came(unanswered)
        #expect(shown.all.last == "none musicNotAnswering", "With no track on show there is nothing to keep.")
        clock.pass(60_000)
        #expect(shown.all.count == 3)
    }

    @Test func aMusicThatDoesNotAnswerFromTheStartIsSaidAtOnce() {
        let (watch, shown) = begin()
        watch.came(unanswered)
        #expect(shown.all == ["none musicNotAnswering"])
    }

    @Test func thatMusicWasClosedOrStoppedIsShownAtOnce() {
        let (watch, shown) = begin()
        watch.came(state("One"))
        watch.came(state(nil, running: false))
        watch.came(state("Two"))
        watch.came(state(nil))
        #expect(shown.all == ["One", "none ", "Two", "none "])
    }

    @Test func aConnectionThatGoesTakesWhatWaitsAlong() {
        let (watch, shown) = begin()
        watch.came(state("One"))
        watch.came(unanswered)
        watch.came(nil)
        clock.pass(60_000)
        #expect(shown.all == ["One", "-"])
    }
}
