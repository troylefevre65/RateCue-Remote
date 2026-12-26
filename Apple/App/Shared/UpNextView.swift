// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// What comes after the playing track, and in its place, while Music does not know the helper, the passcode that
/// mends it. It is shown and not changed: a tap on a line does nothing.
struct UpNextView: View {
    @EnvironmentObject private var controller: Controller
    @Environment(\.dynamicTypeSize) private var letters

    /// True from when there are digits to type at the Mac until the list has come, or something is asked of the listener again.
    @State private var typing = false

    static let opened = "Up Next is open.", closed = "Up Next is closed."

    var body: some View {
        GeometryReader { room in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let instead = controller.upNextInstead { Instead(instead: instead) } else { rows(room.size.width) }
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .saysAloud(controller.upNextInstead.map { Spoken.parts($0.words, $0.digits.map(Spoken.digits), $0.after) })
        // Once the digits are typed at the Mac the list comes in their place, and there are no words for that.
        .onChange(of: controller.upNextInstead?.digits) { if $0 != nil { typing = true } }
        .onChange(of: controller.upNextInstead?.offer) { if $0 != nil { typing = false } }
        .onChange(of: controller.upNextInstead == nil) { listed in
            if listed, typing { Aloud.say(Self.opened) }
            if listed { typing = false }
        }
        .onAppear { controller.upNextOpened() }
        .onDisappear { controller.upNextPutAway() }
    }

    private func rows(_ width: CGFloat) -> some View {
        let rows = controller.upNextRows
        // Every line keeps the place of a cover where some line has one.
        let covers = rows.contains { if case let .line(line) = $0 { controller.cover(of: line) != nil } else { false } }
        return ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
            switch row {
            case let .note(words), let .last(words): Text(words).font(.footnote).foregroundColor(Look.dim).padding(.horizontal, 16).padding(.vertical, 8)
            case let .title(title, reason): Heading(title: title, reason: reason).padding(.horizontal, 16).padding(.bottom, 4)
            case let .line(line): Line(line: line, covers: covers, lengths: width >= 360 && !letters.isAccessibilitySize)
            }
        }
    }

    private struct Line: View {
        let line: UpNextLine
        let covers: Bool
        /// False in a list too narrow for the lengths beside the names, and with very large letters.
        let lengths: Bool
        @EnvironmentObject private var controller: Controller
        @Environment(\.dynamicTypeSize) private var letters

        var body: some View {
            let length = line.duration.map(FormatWords.time) ?? ""
            HStack(spacing: 12) {
                if covers { CoverView(name: controller.cover(of: line)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(Says.named(line)).foregroundColor(Look.text).lineLimit(letters.isAccessibilitySize ? 2 : 1)
                    if !Says.under(line).isEmpty { Text(Says.under(line)).font(.subheadline).foregroundColor(Look.dim).lineLimit(1) }
                }
                Spacer(minLength: 8)
                if lengths { Text(length).font(.subheadline.monospacedDigit()).foregroundColor(Look.dim) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Spoken.parts(Says.named(line), Says.under(line), line.duration.map(FormatWords.timeSaid)))
            #if os(tvOS)
            .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(Look.text.opacity(focused ? 0.16 : 0)))
            .focusable()
            .focused($focused)
            #endif
        }

        #if os(tvOS)
        /// The lines are gone through with the arrows, and a click does nothing.
        @FocusState private var focused: Bool
        #endif
    }

    private struct Instead: View {
        let instead: UpNextInstead
        @EnvironmentObject private var controller: Controller

        var body: some View {
            VStack(alignment: .leading, spacing: 16) {
                Text(instead.words).foregroundColor(Look.text).fixedSize(horizontal: false, vertical: true)
                if let digits = instead.digits {
                    Text(digits.map(String.init).joined(separator: " "))
                        .font(.system(size: 56, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundColor(Look.accent)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Spoken.digits(digits))
                }
                if let after = instead.after { Text(after).font(.callout).foregroundColor(Look.dim).fixedSize(horizontal: false, vertical: true) }
                if let offer = instead.offer { Button(offer) { controller.showPasscode() }.buttonStyle(RemoteButton(main: true)) }
            }
            .padding(16)
        }
    }
}
