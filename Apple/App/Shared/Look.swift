// SPDX-License-Identifier: GPL-3.0-only
import RemoteModel
import SwiftUI

/// What the listener chose in Settings. None of it is secret.
final class Options: ObservableObject {
    /// Off unless chosen: a screen left on for hours can keep a faint image of what it showed.
    @AppStorage("keepScreenOn") var keepScreenOn = false { willSet { objectWillChange.send() } }
    /// Keeps it on while Music plays, and shows what plays alone after a while. `PresentationWatch` has when.
    @AppStorage("presentation") var presentation = false { willSet { objectWillChange.send() } }
    /// Whether the Mac may ask LRCLIB, a service on the web, for the lyrics of what plays, and so tell it what plays. Off until the
    /// listener says yes on this device: the page with the lyrics asks once, and Settings has it from then on.
    @AppStorage("lyricsFromLRCLIB") var lyricsFromLRCLIB = false { willSet { objectWillChange.send() } }
    /// Dark unless chosen: the remote is used in a dark room.
    @AppStorage("light") var light = false { willSet { objectWillChange.send() } }
    /// What is seen on Now Playing of a device that does not have the track's format.
    @AppStorage("deviceDiffers") var deviceDiffers = DeviceWays().differs { willSet { objectWillChange.send() } }
    @AppStorage("deviceOnPurpose") var deviceOnPurpose = DeviceWays().onPurpose { willSet { objectWillChange.send() } }
    var deviceWays: DeviceWays { .init(differs: deviceDiffers, onPurpose: deviceOnPurpose) }
}

/// The colors of the app, the same as on Android. Green is a format RateCue confirms, and amber one it
/// estimates. One of the demo is neither, and has the color of the names.
enum Look {
    static let background = color(light: 0xF6F7F9, dark: 0x07090C)
    /// What the library is on in an iPad's window. The ground's color comes through it.
    static let panel = background.opacity(0.65)
    static let text = color(light: 0x14181D, dark: 0xF2F4F7)
    static let dim = color(light: 0x525C68, dark: 0xA3ACB8)
    /// The ground of a button that does not lead on. It is seen on whatever it lies on, a list or an iPad's panel.
    static let quiet = dim.opacity(0.14)
    static let accent = color(light: 0x0B5CBF, dark: 0x6CB8FF)
    static let onAccent = color(light: 0xFFFFFF, dark: 0x06121F)
    static let confirmed = color(light: 0x136C33, dark: 0x4ADE80)
    static let estimate = color(light: 0x8A4B00, dark: 0xFFB84D)
    static let warning = color(light: 0xB3261E, dark: 0xFF9E80)
    /// What Music turns a track to by itself, and the mark before what the helper notes. They are RateCue's own two, so that each
    /// means the same in the Mac's menu bar and here: there is nothing to put right about the first, and there is about the other.
    static let level = color(light: 0x6B3FC9, dark: 0xC4A7FF)
    static let alert = color(light: 0xD70015, dark: 0xFF453A)
    /// The mark itself, before words of something that is amiss.
    static let amiss = Text(Image(systemName: "exclamationmark.triangle")).foregroundColor(alert)

    static func color(_ rgb: Int) -> Color { Color(ui(rgb)) }

    private static func color(light: Int, dark: Int) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .light ? ui(light) : ui(dark) })
    }

    private static func ui(_ rgb: Int) -> UIColor {
        UIColor(red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }

    static func format(_ format: RemoteState.Format) -> Color { format.isOfTheDemo ? text : format.confirmed ? confirmed : estimate }
}

extension View {
    /// For each page that lies over another: the look that the listener chose. It is not enough that the page below has it, since it counts
    /// for that one alone. An Apple TV takes a page that says nothing of its look as one in the system's, and that is dark as a rule.
    ///
    /// A page that a finger opened also says when it is in its place, for the second of two taps. On an Apple TV the focus says so.
    ///
    /// `marked` is false for a page that has the demo's mark within it.
    func inTheChosenLook(marked: Bool = true) -> some View { modifier(ChosenLook(marked: marked)) }
}

private struct ChosenLook: ViewModifier {
    let marked: Bool
    @EnvironmentObject private var options: Options
    @EnvironmentObject private var controller: Controller

    func body(content: Content) -> some View {
        let page = Group { if marked { content.demoMarked() } else { content } }.preferredColorScheme(options.light ? .light : .dark)
        #if os(iOS)
        page.background(Coming(controller: controller).frame(width: 0, height: 0))
        #else
        page
        #endif
    }
}

#if os(iOS)
/// Tells when the page that this is on sets out, and when it has come to rest. One that comes up from below takes more than half a second.
private struct Coming: UIViewControllerRepresentable {
    let controller: Controller

    func makeUIViewController(context _: Context) -> Page { Page(controller) }
    func updateUIViewController(_: Page, context _: Context) {}

    final class Page: UIViewController {
        private let controller: Controller

        init(_ controller: Controller) {
            self.controller = controller
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder _: NSCoder) { nil }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            controller.pageComes()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            controller.pageCame()
        }
    }
}
#endif

/// The way out of a question, and the first of its buttons. On the TV it is the one in focus when the question comes, so that a second
/// click that was meant for what asked it does nothing. The Menu button does what it does, and so does Return on a keyboard.
struct WayBack: View {
    var words = "Cancel"

    var body: some View {
        #if os(tvOS)
        Button(words, role: .cancel) {}
        #else
        Button(words, role: .cancel) {}.keyboardShortcut(.defaultAction)
        #endif
    }
}

extension View {
    /// For the view that a question hangs on. The button that is ready is filled, white on the TV and blue on the others, and words in the
    /// app's own blue can hardly be read on either. With no color of the app's the system writes them in one that can.
    func asksInSystemColors() -> some View { tint(nil) }
}

/// Words that say why there is nothing to show. A tap on them asks again, where asking may help, and a mark at their end says so.
struct Reason: View {
    let words: String
    var failed = false
    var again: (() -> Void)?

    var body: some View {
        if let again {
            Button(action: again) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    text
                    Image(systemName: "arrow.clockwise").font(.callout.weight(.semibold)).foregroundColor(Look.accent).barSize().accessibilityHidden(true)
                }
                .wideOfTheFinger()
            }
            .buttonStyle(.plain)
            .isFor("again", .line)
            .accessibilityLabel(words)
            .accessibilityHint("Asks again.")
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

/// What a list's lines stand under, and what is to be said of them.
struct Heading: View {
    let title: String
    var reason: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline).foregroundColor(Look.text)
            if let reason { Text(reason).font(.footnote).foregroundColor(Look.dim) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.top, 14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A line that is tapped dims under the finger.
struct LineStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.45 : 1) }
}

/// A plain button in the look of the app: filled for the one that leads on, quiet for the others. While what it does is `underWay` it
/// takes no other tap, and it is as readable as ever, for its words then say what is being done.
struct RemoteButton: ButtonStyle {
    var main = false
    var grave = false
    var underWay = false
    /// Of a button that does not lead on. On a ground that is itself quiet its words would be hard to read with a second one.
    var ground = Look.quiet

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, main: main && !underWay, grave: grave, underWay: underWay, ground: ground)
    }

    private struct Face: View {
        let configuration: Configuration
        let main: Bool
        let grave: Bool
        let underWay: Bool
        let ground: Color
        @Environment(\.isEnabled) private var enabled
        @Environment(\.dynamicTypeSize) private var letters
        #if os(tvOS)
        @Environment(\.isFocused) private var focused
        #else
        private let focused = false
        #endif

        var body: some View {
            Group { if letters.isAccessibilitySize { configuration.label.labelStyle(Beside()) } else { configuration.label } }
                .font(.headline)
                .foregroundColor(focused ? Look.background : underWay ? Look.dim : main ? Look.onAccent : grave ? Look.warning : Look.accent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 6)
                .frame(minHeight: Measure.touch)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: Measure.corner, style: .continuous).fill(focused ? Look.text : main ? Look.accent : ground))
                .opacity(underWay ? 1 : !enabled ? 0.45 : configuration.isPressed ? 0.7 : 1)
                .scaleEffect(focused ? 1.02 : 1)
                .animation(.easeOut(duration: 0.12), value: focused)
        }
    }

    /// The mark, and the words beside it. With very large letters the system has the words run around the mark, and cuts off the
    /// end of a line.
    private struct Beside: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 12) {
                configuration.icon
                configuration.title
            }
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
    static let mark: CGFloat? = 56
    /// The room that the system's mark for "this opens" takes at the end of a line.
    static let opens: CGFloat = 78
    /// True where no bar over a list has its name.
    static let namesEveryList = true
    /// Where what the helper answered begins: at the left on the TV, as all that is beside the picture there, and in the
    /// middle under a phone's picture.
    static let side = HorizontalAlignment.leading
    static let words = TextAlignment.leading
    #else
    static let touch: CGFloat = 50
    static let corner: CGFloat = 12
    static let cover: CGFloat = 48
    static let margin: CGFloat = 16
    static let mark: CGFloat? = nil
    static let opens: CGFloat = 22
    static let namesEveryList = false
    static let side = HorizontalAlignment.center
    static let words = TextAlignment.center
    /// The room about a row of a list, which has this much above and below.
    static func row(_ high: CGFloat) -> EdgeInsets { EdgeInsets(top: high, leading: margin, bottom: high, trailing: margin) }
    #endif
}

extension View {
    /// Small words that are tapped: the finger has more room than they take on the screen.
    @ViewBuilder func wideOfTheFinger() -> some View {
        #if os(tvOS)
        self
        #else
        padding(14).contentShape(Rectangle()).padding(-14)
        #endif
    }

    /// The room a line of a list takes. All of it is the place to tap, and the list adds none of its own, so that no tap falls
    /// between two lines.
    @ViewBuilder func lineRoom() -> some View {
        #if os(tvOS)
        self
        #else
        padding(.vertical, 8).frame(minHeight: 56).contentShape(Rectangle())
        #endif
    }
}

/// What VoiceOver is told besides the words on the screen.
enum Aloud {
    static var isHeard: Bool { UIAccessibility.isVoiceOverRunning }

    /// Has it say words once it is done with what it is saying. They are for what the screen shows without any, or shows in another
    /// place than under the finger. With `atOnce` they cut off what is being said, as what came of one step does with the one before.
    static func say(_ words: String?, atOnce: Bool = false) {
        guard let words, !words.isEmpty, isHeard else { return }
        let said = NSAttributedString(string: words, attributes: [.accessibilitySpeechQueueAnnouncement: !atOnce])
        UIAccessibility.post(notification: .announcement, argument: said)
    }

    /// Has it say words that have stood for a moment. A choice is asked for, starts and plays within half a second, and each step
    /// would be read out to its end before the next. So of steps that come at once only the last is said, and one that takes its time
    /// is said as before. The words of one thing do not take the place of another's.
    static func settle(_ words: String?, of thing: Thing) {
        settling.removeValue(forKey: thing)?.cancel()
        guard let words, isHeard else { return }
        let next = DispatchWorkItem {
            settling[thing] = nil
            say(words)
        }
        settling[thing] = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: next)
    }

    enum Thing { case choice, link }

    /// Has it begin at the top of what has come, and then say what that is. What it was on has gone from under it. The words wait a
    /// moment, since going to the top cuts off what is being said, and they are left out once something else has come.
    static func begin(_ words: String? = nil) {
        waiting?.cancel()
        waiting = nil
        UIAccessibility.post(notification: .screenChanged, argument: nil)
        guard let words, isHeard else { return }
        let next = DispatchWorkItem { say(words) }
        waiting = next
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: next)
    }

    private static var waiting: DispatchWorkItem?
    private static var settling: [Thing: DispatchWorkItem] = [:]
}

extension View {
    /// Has VoiceOver say words that came by themselves. Whoever cannot see them would come upon them by chance.
    func saysAloud(_ words: String?) -> some View { onChange(of: words) { Aloud.say($0) } }

    /// VoiceOver goes past the whole of a screen while another lies over it. Each is a container of its own for that:
    /// `accessibilityHidden(false)` on what is none brings out again everything that is hidden inside.
    func heard(_ seen: Bool) -> some View { accessibilityElement(children: .contain).accessibilityHidden(!seen) }

    /// What the app says on any of its screens: what the helper would not do or has done, what is becoming of a choice, what a search
    /// found, the track that begins, that Music does not play one, RateCue's words on the device where they come as a notice, and the
    /// connection where something is amiss with it.
    func saysWhatCame(_ controller: Controller) -> some View { modifier(WhatCame(controller: controller)) }
}

private struct WhatCame: ViewModifier {
    @ObservedObject var controller: Controller
    @State private var news = News()

    func body(content: Content) -> some View {
        content
            .saysAloud(controller.said)
            .onChange(of: controller.progress.map { "\($0.title): \($0.words)" }) { Aloud.settle($0, of: .choice) }
            .saysAloud(controller.finding.said)
            // It may go again by itself.
            .saysAloud(controller.deviceShown?.notice)
            .saysAloud(controller.state?.standstill?.text)
            .onChange(of: controller.finding.brought) { if $0 != nil { Aloud.say(controller.foundSaid) } }
            .onChange(of: controller.playingSaid) { _ in
                Aloud.say(news.plays(controller.state, sinceClosed: controller.sinceClosed, chosen: controller.progress?.title))
            }
            .onChange(of: controller.linkSaid) { Aloud.settle(news.link(controller.link, $0), of: .link) }
    }
}

/// How high something is, for what has to leave room for it.
struct High: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The parts of Now Playing that are brought in sight where it is longer than its room, and that room itself.
enum PagePart: Hashable { case room, page, format, notice, standstill }

/// Where each of them is, seen from the room.
struct Places: PreferenceKey {
    static let defaultValue: [PagePart: CGRect] = [:]
    static func reduce(value: inout [PagePart: CGRect], nextValue: () -> [PagePart: CGRect]) { value.merge(nextValue()) { $1 } }
}

extension View {
    func place(_ part: PagePart) -> some View {
        background(GeometryReader { Color.clear.preference(key: Places.self, value: [part: $0.frame(in: .named(PagePart.room))]) })
    }
}

extension View {
    func tellsItsHeight() -> some View { background(GeometryReader { Color.clear.preference(key: High.self, value: $0.size.height) }) }

    /// A bar's letters grow with the size chosen for the device, and stop where its marks would no longer fit beside them, as
    /// the system's own bars do.
    func barSize() -> some View { dynamicTypeSize(...DynamicTypeSize.accessibility1) }
}

extension DynamicTypeSize {
    /// Words with formats in them, as they are put on the screen: each format is held together. With the largest letters there is no
    /// room for one in a line, and it goes on in the next after its stroke. What is read out has the words as they came.
    func holding(_ words: String) -> String { isAccessibilitySize ? FormatWords.parted(words) : FormatWords.unbroken(words) }
}

/// The ground a list is on: the look's own, or that of the panel the library is on in an iPad's window.
private struct ListGround: EnvironmentKey { static let defaultValue = Look.background }

/// How high the bar with what plays is, which lies over the foot of a list.
private struct FootRoom: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    var listGround: Color {
        get { self[ListGround.self] }
        set { self[ListGround.self] = newValue }
    }

    var footRoom: CGFloat {
        get { self[FootRoom.self] }
        set { self[FootRoom.self] = newValue }
    }
}

extension View {
    /// A list on the app's own ground and as wide as its room. The keyboard goes when the list is moved.
    func remoteList() -> some View { modifier(RemoteList()) }

    /// A page of settings or of fields to fill in, in groups on the app's own ground.
    func remoteForm() -> some View { modifier(RemoteList(grouped: true)) }

    /// What is written in a list and is no line of it.
    func besideTheLines() -> some View {
        #if os(tvOS)
        listRowBackground(Color.clear)
        #else
        listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(Measure.row(8))
        #endif
    }

    /// The lines of a list, on the list's ground. Each has its room from `lineRoom`.
    func lines() -> some View {
        #if os(tvOS)
        self
        #else
        listRowBackground(Color.clear).listRowSeparatorTint(Look.dim.opacity(0.22)).listRowInsets(Measure.row(0))
        #endif
    }

    /// What a place of the library is called. On a television the bar at the top has the name already.
    @ViewBuilder func placeTitle(_ title: String) -> some View {
        #if os(tvOS)
        self
        #else
        navigationTitle(title)
        #endif
    }

    @ViewBuilder func smallTitle() -> some View {
        #if os(tvOS)
        self
        #else
        navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Keeps a row at the top of a window clear of the marks that close it and make it larger, which iPadOS has in its corner while
    /// the app does not have the whole screen.
    @ViewBuilder func clearOfTheCorner() -> some View {
        #if os(iOS)
        if #available(iOS 26, *), UIDevice.current.userInterfaceIdiom == .pad { containerCornerOffset(.leading, sizeToFit: true) } else { self }
        #else
        self
        #endif
    }

    /// The button for a line of a list.
    @ViewBuilder func lineStyle() -> some View {
        #if os(tvOS)
        self
        #else
        buttonStyle(LineStyle())
        #endif
    }
}

private struct RemoteList: ViewModifier {
    var grouped = false
    @Environment(\.listGround) private var ground
    @Environment(\.footRoom) private var foot

    func body(content: Content) -> some View {
        #if os(tvOS)
        content.listStyle(.grouped)
        #else
        styled(content)
            // The last line comes out from under the bar. What is said of the bar outside the navigation does not reach in here.
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: foot) }
            .background(ground.ignoresSafeArea())
        #endif
    }

    #if os(iOS)
    @ViewBuilder private func styled(_ content: Content) -> some View {
        if grouped {
            clear(content.listStyle(.insetGrouped))
        } else {
            clear(content.listStyle(.plain))
        }
    }

    @ViewBuilder private func clear(_ list: some View) -> some View {
        if #available(iOS 16, *) {
            list.scrollContentBackground(.hidden).scrollDismissesKeyboard(.immediately)
        } else {
            list
        }
    }
    #endif
}

#if os(iOS)
/// The keyboard lies over the foot of a list. It goes when something in the list is chosen.
enum Keyboard {
    static func hide() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }

    static func prepare() {
        // What is typed in this app is a name, a code or an address, and seldom in a dictionary. A tap on such a word would mark it, and
        // offer others in its place. SwiftUI has no word for that, and UIKit takes none for every field at once.
        NotificationCenter.default.addObserver(forName: UITextField.textDidBeginEditingNotification, object: nil, queue: nil) { began in
            (began.object as? UITextField)?.spellCheckingType = .no
        }
        // Before iOS 16 a list is a table, which has a ground of its own and is told of the keyboard here.
        if #unavailable(iOS 16) {
            UITableView.appearance().backgroundColor = .clear
            UITableView.appearance().keyboardDismissMode = .onDrag
        }
    }
}
#endif
