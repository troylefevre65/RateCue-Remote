// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Which devices have a page with the words of the track that plays: an Apple TV, and an iPad, as an Android tablet has one. An iPhone
/// has none, as an Android phone has none. Where there is no page, there is no way to it and no switch for it in Settings.
enum LyricsPage {
    static var isHere: Bool {
        #if os(tvOS)
        true
        #else
        UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }
}

/// Words that are not seen for the first moments. What they say has passed by then as a rule.
struct ComesLate: ViewModifier {
    let late: Bool
    @State private var isThere = false

    func body(content: Content) -> some View {
        content.opacity(late && !isThere ? 0 : 1).onAppear { withAnimation(.easeIn(duration: 0.4).delay(2)) { isThere = true } }
    }
}

/// When a page with words that go by with the music looks where that is: `LyricsLooks`, by the device's clock.
struct WordsSchedule: TimelineSchedule {
    /// When the rows come that are still to come, the next one first. Nil while the music stands still.
    private let rows: [Date]?

    /// `position` is where the music is now, in seconds. Nil where that is not known, and while it stands still.
    init(_ sheet: LyricsSheet, at position: Double?) {
        // A look that comes a moment too soon finds the row before, and leaves the row to the next look.
        rows = position.map { sheet.comes(after: $0).map { Date(timeIntervalSinceNow: $0 + 0.002) } }
    }

    func entries(from start: Date, mode _: Mode) -> AnySequence<Date> {
        guard let rows else { return AnySequence([start]) }
        return AnySequence(LyricsLooks(rows: rows.map { $0.timeIntervalSince(start) }.filter { $0 >= 0 }).lazy.map { start.addingTimeInterval($0) })
    }
}

/// How long a row takes to become bright once it is sung, in seconds. With 0.3 it was white a tenth of a second after its time.
let brightensIn = 0.2
