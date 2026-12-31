// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI
#if os(tvOS)
import CoreImage.CIFilterBuiltins
#endif

/// What stands in Now Playing's place while there is no helper: which of the two it is, and what to do.
///
/// It is the first screen there is. Whoever comes from an app store has the app alone, so it says what the Mac needs and where that is,
/// and then pairs.
struct NoHelper: View {
    let pair: () -> Void
    @EnvironmentObject private var controller: Controller

    #if os(iOS)
    private static let column: CGFloat = 500
    /// In a room smaller than this either way the way to the pairing stays at its foot, always in sight, and the rest is moved over it.
    private static let ample: CGFloat = 640
    #endif

    private static let pairs = "Pair with the helper"

    private var removed: Bool { controller.link == .removed }

    var body: some View {
        #if os(tvOS)
        VStack(spacing: Measure.margin) {
            what
            if removed {
                button.frame(maxWidth: 560)
            } else {
                HStack(alignment: .top, spacing: Measure.margin) {
                    MacsHalf().frame(width: 1080)
                    VStack(spacing: Measure.margin) {
                        Part(2, Says.firstPair) { button }
                        demo
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #else
        GeometryReader { room in
            let atTheFoot = !removed && min(room.size.width, room.size.height) < Self.ample
            VStack(spacing: 0) {
                GeometryReader { left in
                    ScrollView {
                        VStack(spacing: Measure.margin) {
                            what
                            if !removed { MacsHalf() }
                            if !atTheFoot { if removed { button } else { Part(2, Says.firstPair) { button } } }
                            if !removed { demo }
                        }
                        .frame(maxWidth: Self.column)
                        .padding(Measure.margin)
                        .frame(maxWidth: .infinity, minHeight: left.size.height)
                    }
                }
                // What is moved goes out of sight softly over the button.
                .overlay(alignment: .bottom) {
                    if atTheFoot { LinearGradient(colors: [Look.background.opacity(0), Look.background], startPoint: .top, endPoint: .bottom).frame(height: Measure.margin).allowsHitTesting(false) }
                }
                if atTheFoot {
                    Button(action: pair) { Label(Self.pairs, systemImage: "2.circle.fill") }
                        .buttonStyle(RemoteButton(main: true))
                        .accessibilityLabel(Self.pairs)
                        .barSize()
                        .frame(maxWidth: Self.column)
                        .padding(.horizontal, Measure.margin).padding(.vertical, 12)
                }
            }
        }
        #endif
    }

    private var what: some View {
        VStack(spacing: Measure.margin * 0.5) {
            Text(removed ? "This remote was removed" : "This remote is not paired")
                .font(.title2.bold()).foregroundColor(Look.text).accessibilityAddTraits(.isHeader)
            Text(removed ? Says.link(.removed, helper: controller.pairing?.helper) : Says.firstWhat).foregroundColor(Look.dim)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// For whoever has no Mac at hand, such as somebody who has the app from a store and wants to see first what it does.
    private var demo: some View {
        VStack(spacing: Measure.margin * 0.5) {
            TriesDemo()
            Text(Demo.beginSaid).font(.subheadline).foregroundColor(Look.dim).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var button: some View {
        Button(removed ? "Pair again" : Self.pairs, action: pair).buttonStyle(RemoteButton(main: true))
    }
}

/// One of the two steps, on a ground of its own.
private struct Part<Content: View>: View {
    let number: Int
    let title: String
    let content: Content

    init(_ number: Int, _ title: String, @ViewBuilder content: () -> Content) {
        self.number = number
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Measure.margin * 0.75) {
            HStack(alignment: .firstTextBaseline, spacing: Measure.margin * 0.5) {
                Image(systemName: "\(number).circle.fill").foregroundColor(Look.accent).accessibilityLabel("Step \(number)")
                Text(title).foregroundColor(Look.text)
            }
            .font(.headline)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Measure.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Measure.corner * 1.5, style: .continuous).fill(Look.quiet))
    }
}

/// What the Mac needs, and the page that has it.
private struct MacsHalf: View {
    @Environment(\.openURL) private var open

    private static let link = URL(string: Says.projectLink), pageSaid = "The page of both, \(Says.projectPage)"

    var body: some View {
        Part(1, Says.firstInstall) {
            app("RateCue Remote Helper", Says.firstHelper)
            app("RateCue", Says.firstRateCue)
            #if os(tvOS)
            HStack(spacing: Measure.margin * 0.75) {
                if let code = Code(Says.projectLink) { code.frame(width: 226, height: 226) }
                VStack(alignment: .leading, spacing: 14) {
                    small(Text(Says.firstWhere))
                    Text(Says.projectPage).font(.headline).foregroundColor(Look.text).lineLimit(1).minimumScaleFactor(0.6).accessibilityLabel(Self.pageSaid)
                    small(Text("Type it at the Mac, or point a phone at the code and send the page on from there."))
                }
            }
            #else
            if let link = Self.link {
                VStack(alignment: .leading, spacing: 2) {
                    small(Text(Says.firstWhere))
                    // A button, and not the system's own link, whose place to tap is no higher than its letters.
                    Button { open(link) } label: { Text(address).font(.callout.weight(.semibold)).foregroundColor(Look.accent).multilineTextAlignment(.leading).wideOfTheFinger() }
                        .lineStyle()
                        .accessibilityLabel(Self.pageSaid)
                        .accessibilityAddTraits(.isLink)
                        .accessibilityRemoveTraits(.isButton)
                }
                SendsPage(link: link)
            }
            #endif
            small(Text(Says.firstWhichMac))
        }
    }

    /// Where it is longer than its line it goes on after a stroke, and not in the middle of a word.
    private var address: String { Says.projectPage.replacingOccurrences(of: "/", with: "/\u{200B}") }

    /// What an app of the Mac's is for, with its name at the beginning of the sentence.
    private func app(_ name: String, _ sentence: String) -> some View {
        small(Text(name).foregroundColor(Look.text).bold() + Text(sentence.dropFirst(name.count)))
    }

    private func small(_ words: Text) -> some View { words.font(.subheadline).foregroundColor(Look.dim) }
}

#if os(iOS)
/// Hands the page on. Sent to the Mac by AirDrop it opens in the browser there.
private struct SendsPage: View {
    let link: URL
    @State private var copied = false

    var body: some View {
        if #available(iOS 16, *) {
            // It has its name from here, so that the system asks no page for one.
            ShareLink(item: link, preview: SharePreview("RateCue Remote, for the Mac", icon: Image(systemName: "desktopcomputer"))) { Label(Says.firstSend, systemImage: "square.and.arrow.up") }
                .buttonStyle(RemoteButton(ground: Look.background))
        } else {
            // What is copied here can be pasted at a Mac of the same Apple Account.
            Button {
                UIPasteboard.general.url = link
                copied = true
            } label: {
                Label(copied ? "The address is copied" : "Copy the address", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(RemoteButton(ground: Look.background))
        }
    }
}
#else
/// An address as a QR code, dark on white with the white around it that a camera needs.
private struct Code: View {
    private let picture: UIImage

    init?(_ address: String) {
        let maker = CIFilter.qrCodeGenerator()
        maker.message = Data(address.utf8)
        maker.correctionLevel = "M"
        guard let drawn = maker.outputImage, let picture = CIContext().createCGImage(drawn, from: drawn.extent) else { return nil }
        self.picture = UIImage(cgImage: picture)
    }

    var body: some View {
        Image(uiImage: picture).interpolation(.none).resizable().scaledToFit()
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .accessibilityHidden(true)
    }
}
#endif
