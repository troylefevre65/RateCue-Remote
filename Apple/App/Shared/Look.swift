// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// What the listener chose in Settings. None of it is secret.
final class Options: ObservableObject {
    /// Off unless chosen: a screen left on for hours can keep a faint image of what it showed.
    @AppStorage("keepScreenOn") var keepScreenOn = false { willSet { objectWillChange.send() } }
    /// Dark unless chosen: the remote is used in a dark room.
    @AppStorage("light") var light = false { willSet { objectWillChange.send() } }
}

/// The colors of the app, the same as on Android. Green is a format RateCue confirms, and amber one it
/// estimates.
enum Look {
    static let background = color(light: 0xF6F7F9, dark: 0x07090C)
    static let surface = color(light: 0xFFFFFF, dark: 0x171B21)
    static let text = color(light: 0x14181D, dark: 0xF2F4F7)
    static let dim = color(light: 0x525C68, dark: 0xA3ACB8)
    static let accent = color(light: 0x0B5CBF, dark: 0x6CB8FF)
    static let onAccent = color(light: 0xFFFFFF, dark: 0x06121F)
    static let confirmed = color(light: 0x136C33, dark: 0x4ADE80)
    static let estimate = color(light: 0x8A4B00, dark: 0xFFB84D)
    static let warning = color(light: 0xB3261E, dark: 0xFF9E80)

    static func color(_ rgb: Int) -> Color { Color(ui(rgb)) }

    private static func color(light: Int, dark: Int) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .light ? ui(light) : ui(dark) })
    }

    private static func ui(_ rgb: Int) -> UIColor {
        UIColor(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    static func format(_ format: RemoteState.Format) -> Color { format.confirmed ? confirmed : estimate }
}

/// Words that say why there is nothing to show. A tap on them asks again, where asking may help.
struct Reason: View {
    let words: String
    var failed = false
    var again: (() -> Void)?

    var body: some View {
        if let again {
            Button(action: again) { text }.buttonStyle(.plain).accessibilityHint("Asks again.")
        } else {
            text
        }
    }

    private var text: some View {
        Text(words)
            .font(.callout)
            .foregroundColor(failed ? Look.warning : Look.dim)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A plain button in the look of the app: filled for the one that leads on, quiet for the others.
struct RemoteButton: ButtonStyle {
    var main = false
    var grave = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, main: main, grave: grave) }

    private struct Face: View {
        let configuration: Configuration
        let main: Bool
        let grave: Bool
        @Environment(\.isEnabled) private var enabled
        #if os(tvOS)
        @Environment(\.isFocused) private var focused
        #else
        private let focused = false
        #endif

        var body: some View {
            configuration.label
                .font(.headline)
                .foregroundColor(focused || main ? Look.onAccent : grave ? Look.warning : Look.accent)
                .padding(.horizontal, 20)
                .frame(minHeight: Measure.touch)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(focused || main ? Look.accent : Look.surface))
                .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
                .scaleEffect(focused ? 1.04 : 1)
                .animation(.easeOut(duration: 0.12), value: focused)
        }
    }
}

/// Sizes that differ between a screen in the hand and one across the room.
enum Measure {
    #if os(tvOS)
    static let touch: CGFloat = 76
    static let corner: CGFloat = 16
    static let cover: CGFloat = 92
    static let margin: CGFloat = 48
    #else
    static let touch: CGFloat = 50
    static let corner: CGFloat = 12
    static let cover: CGFloat = 48
    static let margin: CGFloat = 16
    #endif
}
