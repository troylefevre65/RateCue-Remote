// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// What comes after the playing track, and in its place, while Music does not know the helper, the passcode that
/// mends it. It is shown and not changed: a tap on a line does nothing.
struct UpNextView: View {
    @EnvironmentObject private var controller: Controller

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let instead = controller.upNextInstead { Instead(instead: instead) } else { rows }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { controller.upNextOpened() }
        .onDisappear { controller.upNextPutAway() }
    }

    private var rows: some View {
        ForEach(Array(controller.upNextRows.enumerated()), id: \.offset) { _, row in
            switch row {
            case let .note(words), let .last(words): Text(words).font(.footnote).foregroundColor(Look.dim).padding(.horizontal, 16).padding(.vertical, 8)
            case let .title(title, reason):
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundColor(Look.text)
                    if let reason { Text(reason).font(.footnote).foregroundColor(Look.dim) }
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            case let .line(line): Line(line: line)
            }
        }
    }

    private struct Line: View {
        let line: UpNextLine
        @EnvironmentObject private var controller: Controller

        var body: some View {
            HStack(spacing: 12) {
                CoverView(name: controller.cover(of: line))
                VStack(alignment: .leading, spacing: 2) {
                    Text(Says.named(line)).foregroundColor(Look.text).lineLimit(1)
                    Text(Says.under(line)).font(.subheadline).foregroundColor(Look.dim).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let duration = line.duration { Text(FormatWords.time(duration)).font(.subheadline.monospacedDigit()).foregroundColor(Look.dim) }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            #if os(tvOS)
            .focusable()
            #endif
        }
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
                        .accessibilityLabel(digits.map(String.init).joined(separator: " "))
                }
                if let after = instead.after { Text(after).font(.callout).foregroundColor(Look.dim).fixedSize(horizontal: false, vertical: true) }
                if let offer = instead.offer { Button(offer) { controller.showPasscode() }.buttonStyle(RemoteButton(main: true)) }
            }
            .padding(16)
        }
    }
}
