// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// Which of the two the app shows: the remote of the Mac, or the demo. The demo is a controller of its own. While it is there the
/// remote's own is put away as when the app is out of sight, and it goes on where it was once the demo is left.
final class Stand: ObservableObject {
    let remote: Controller
    @Published private(set) var demo: Controller?
    /// A pairing link that was opened in the demo. It is for the remote, which takes it once it is there again.
    private var link: String?

    init() { remote = Controller(.device(app: About.version, screen: Self.screen)) }

    var shown: Controller { demo ?? remote }
    private static var screen: Int { Int(min(UIScreen.main.nativeBounds.width, UIScreen.main.nativeBounds.height)) }

    func begin(_ ways: DeviceWays) {
        guard demo == nil else { return }
        remote.hidden()
        let demo = Controller(.demo(app: About.version, screen: Self.screen) { name in
            Bundle.main.url(forResource: name, withExtension: "jpg").flatMap { try? Data(contentsOf: $0) }
        })
        demo.showDevice(ways)
        self.demo = demo
        demo.shown()
    }

    /// `link` is a pairing link that is why the demo is left.
    func leave(for link: String? = nil) {
        guard let demo else { return }
        self.link = link
        demo.hidden()
        self.demo = nil
        remote.shown()
    }

    func takesLink() -> String? {
        defer { link = nil }
        return link
    }
}

/// The button on the first screen that begins the demo.
struct TriesDemo: View {
    @EnvironmentObject private var stand: Stand
    @EnvironmentObject private var options: Options

    var body: some View {
        Button(Demo.begin) { stand.begin(options.deviceWays) }.buttonStyle(RemoteButton()).accessibilityHint(Demo.beginSaid)
    }
}

/// The way out of the demo, as a line of Settings.
struct LeavesDemo: View {
    @EnvironmentObject private var stand: Stand

    var body: some View { Button(Demo.leave) { stand.leave() }.foregroundColor(Look.accent) }
}

extension View {
    /// The demo's mark over a page, on every one that it has. Nothing with a Mac.
    func demoMarked(leaves: Bool = false) -> some View { modifier(DemoMarked(leaves: leaves)) }
}

/// The mark by itself. Where what plays is shown alone it stands with the names, and moves about with them.
struct DemoMark: View {
    /// False where the words about it stand beside it.
    var alone = true

    var body: some View {
        Text(Demo.mark).fontWeight(.bold).foregroundColor(Look.onAccent).padding(.horizontal, 12).padding(.vertical, 3).background(Capsule().fill(Look.accent))
            .accessibilityLabel(alone ? "\(Demo.mark). \(Demo.said)" : Demo.mark)
    }
}

private struct DemoMarked: ViewModifier {
    /// True where the way out stands beside it.
    let leaves: Bool
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var stand: Stand

    @ViewBuilder func body(content: Content) -> some View {
        if controller.isDemo {
            #if os(tvOS)
            // In the corner, where neither the tabs nor a page has anything, and nothing the focus comes to.
            content.overlay(alignment: .topTrailing) { DemoMark().font(.headline).padding(.top, 8) }
            #else
            // Above the page and not inset into it: the title bar of a sheet takes no notice of an inset, and lay under it with its buttons.
            VStack(spacing: 0) {
                bar
                content
            }
            #endif
        } else {
            content
        }
    }

    #if os(iOS)
    private var bar: some View {
        HStack(spacing: 10) {
            DemoMark(alone: false).accessibilityAddTraits(.isHeader)
            Text(Demo.said).foregroundColor(Look.dim).lineLimit(2).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if leaves {
                Button { stand.leave() } label: { Text("Leave").fontWeight(.semibold).foregroundColor(Look.accent).padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle()) }
                    .lineStyle()
                    .accessibilityLabel(Demo.leave)
            }
        }
        .font(.footnote)
        .padding(.horizontal, 16)
        .frame(minHeight: leaves ? 44 : 34)
        .barSize()
        .background(Look.background.ignoresSafeArea(edges: [.top, .horizontal]))
        .accessibilityElement(children: .contain)
    }
    #endif
}
