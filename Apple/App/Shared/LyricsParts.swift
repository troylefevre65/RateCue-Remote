// SPDX-License-Identifier: GPL-3.0-only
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
