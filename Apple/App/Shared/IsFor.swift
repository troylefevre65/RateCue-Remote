// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// The room that a tap finds something in: a line of a list has the list's whole width, a mark has its own, and a mark of the bar lies over a
/// list.
enum TapRoom { case line, mark, bar }

extension View {
    /// Says what a tap here is for, or nil while it is for nothing. A line can go, or move, and something else be in its place while a finger is
    /// on its way to it: that finger does nothing then.
    func isFor(_ what: (some Hashable)?, _ room: TapRoom = .mark) -> some View { modifier(IsFor(what: what.map(AnyHashable.init), room: room)) }
}

#if os(tvOS)
/// The focus stays on a line while another song or station comes into it, and a click that was meant for the one before plays the other.
private struct IsFor: ViewModifier {
    let what: AnyHashable?
    let room: TapRoom
    @EnvironmentObject private var controller: Controller
    @Environment(\.isFocused) private var isFocused

    func body(content: Content) -> some View { content.onChange(of: what) { _ in if isFocused { controller.secondTap.changedInFocus() } } }
}
#else
private struct IsFor: ViewModifier {
    let what: AnyHashable?
    let room: TapRoom
    @Environment(\.isEnabled) private var isOn
    @Environment(\.isCovered) private var isCovered

    func body(content: Content) -> some View { content.background(Marks(what: isOn && !isCovered ? what : nil, room: room)) }

    private struct Marks: UIViewRepresentable {
        let what: AnyHashable?
        let room: TapRoom

        func makeUIView(context _: Context) -> ToTap { ToTap(room) }
        func updateUIView(_ mark: ToTap, context _: Context) { mark.what = what }
    }
}

private struct IsCovered: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// Something else lies over this, and nothing of it can be tapped.
    var isCovered: Bool {
        get { self[IsCovered.self] }
        set { self[IsCovered.self] = newValue }
    }
}
#endif
