// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI

extension View {
    /// What plays, alone, over this and over whatever page is open there.
    func shownAlone(_ stage: Stage) -> some View { modifier(ShownAlone(stage: stage)) }
}

private struct ShownAlone: ViewModifier {
    @ObservedObject var stage: Stage
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @Environment(\.scenePhase) private var phase
    @State private var window: AloneWindow?
    @State private var id = UUID()

    func body(content: Content) -> some View { content.onChange(of: stage.isAlone) { $0 ? come() : go() } }

    private func come() {
        guard let scene = stage.window?.windowScene else { return }
        Keyboard.hide()
        window = AloneWindow(over: scene, stage: stage, second: controller.secondTap, light: options.light) {
            PocketAlone()
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .environmentObject(controller)
                // For whoever goes through the screen in another way than by touch.
                .accessibilityElement()
                .accessibilityLabel("What plays, shown alone")
                .accessibilityHint("Brings the rest back.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { stage.watch.touched() }
        }
        window?.come()
        controller.nowPlaying(inSight: true, by: id)
        controller.formatOpened(true, by: id)
    }

    private func go() {
        // With the app out of sight at once: iOS keeps a picture of it as it is then.
        window?.go(atOnce: phase == .background)
        controller.nowPlaying(inSight: false, by: id)
        controller.formatOpened(false, by: id)
    }
}

/// A window over the app's own, for what plays alone.
///
/// Any touch brings the rest back, and so does a key or a pointer that moves. It does nothing else: nobody has seen yet what lies under the
/// finger, and what plays may not be paused by it. So everything comes to this window and goes no further. It stays, with nothing of it seen,
/// until that finger is lifted and for a moment after that. Whoever taps twice can take longer, so `SecondTap` is told of the touch too.
///
/// One more touch at that place has it stay no longer, even a finger that lies there at the end. Whoever hits the place of Pause again and again,
/// since the music is too loud, is to get through.
private final class AloneWindow: UIWindow {
    private let stage: Stage
    private let second: SecondTap
    private let clock = MainClock()
    private let page: Page
    private var goes = false
    /// The finger that brought the rest back, or came at another place right after that, while it lies.
    private var brought: UITouch?
    private var leaving: DispatchWorkItem?
    /// When the moment is over in which it takes what comes.
    private var end: DispatchTime?

    init(over scene: UIWindowScene, stage: Stage, second: SecondTap, light: Bool, @ViewBuilder _ content: () -> some View) {
        self.stage = stage
        self.second = second
        page = Page(rootView: AnyView(content()))
        super.init(windowScene: scene)
        windowLevel = .normal + 1
        overrideUserInterfaceStyle = light ? .light : .dark
        rootViewController = page
        page.view.backgroundColor = .clear
        page.view.alpha = 0
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    func come() {
        stage.window?.accessibilityElementsHidden = true
        makeKeyAndVisible()
        // The system's bars go once nothing of the rest is seen any more. It is laid out anew without them.
        UIView.animate(withDuration: 0.5) { self.page.view.alpha = 1 } completion: { _ in if !self.goes { self.page.isBare = true } }
    }

    func go(atOnce: Bool) {
        goes = true
        // It can go by itself, as when the music ends. A finger that was to bring the rest back would be on that then.
        let now = clock.tick()
        if !second.isDoing(at: now) { second.uncovered(at: now) }
        stage.window?.accessibilityElementsHidden = false
        page.isBare = false
        if atOnce { return leave() }
        UIView.animate(withDuration: 0.18, delay: 0, options: .beginFromCurrentState) { self.page.view.alpha = 0 }
        leaveSoon()
    }

    override func sendEvent(_ event: UIEvent) {
        switch event.type {
        case .touches:
            let fingers = event.touches(for: self) ?? []
            stage.isHeld = fingers.contains { $0.phase != .ended && $0.phase != .cancelled }
            fingers.forEach(tell)
        case .hover:
            guard stage.pointer(at: event.allTouches?.first?.location(in: self)) else { return }
        case .presses, .scroll, .transform:
            break
        default:
            // A key is a press too, and of a kind that has no name.
            guard event is UIPressesEvent else { return super.sendEvent(event) }
        }
        stage.watch.touched()
        leaveSoon()
    }

    /// The rest is brought back as the finger comes down, and what lies under it then is something else. One that comes there right after it is
    /// a second half. One at another place has seen as little, and is a first of its own.
    private func tell(_ finger: UITouch) {
        let (at, tick) = (finger.location(in: nil), clock.tick(of: finger.timestamp))
        switch finger.phase {
        case .began where !goes || !second.isSecond(x: at.x, y: at.y, at: tick):
            (brought, end) = (finger, nil)
            second.tapped(x: at.x, y: at.y, at: tick)
            second.did(at: tick)
        case .ended where finger == brought:
            brought = nil
            second.lifted(x: at.x, y: at.y, at: tick)
        case .ended: second.kept(at: tick)
        case .cancelled where finger == brought: brought = nil
        default: break
        }
    }

    private func leaveSoon() {
        leaving?.cancel()
        guard goes, brought == nil else { return }
        let next = DispatchWorkItem { [weak self] in self?.leave() }, end = self.end ?? .now() + 0.3
        (leaving, self.end) = (next, end)
        DispatchQueue.main.asyncAfter(deadline: end, execute: next)
    }

    private func leave() {
        leaving?.cancel()
        stage.isHeld = false
        isHidden = true
        rootViewController = nil
        stage.window?.makeKey()
        windowScene = nil
    }

    private final class Page: UIHostingController<AnyView> {
        /// The system's bars are gone too. They would stand in one place all evening.
        var isBare = false {
            didSet {
                setNeedsStatusBarAppearanceUpdate()
                setNeedsUpdateOfHomeIndicatorAutoHidden()
            }
        }

        override var prefersStatusBarHidden: Bool { isBare }
        override var prefersHomeIndicatorAutoHidden: Bool { isBare }
        override var childForHomeIndicatorAutoHidden: UIViewController? { nil }
    }
}

extension UIWindow {
    /// Has the stage told of each touch, and of a pointer that moves or scrolls.
    func tells(_ stage: Stage) {
        addGestureRecognizer(Fingers(stage))
        addGestureRecognizer(Pointer(stage))
        addGestureRecognizer(Wheel(stage))
    }
}

/// Notices each finger on the window, from its coming down to its being lifted, and takes none of it from what it is meant for.
private final class Fingers: UIGestureRecognizer {
    private weak var stage: Stage?
    private var lie: Set<UITouch> = []

    init(_ stage: Stage) {
        self.stage = stage
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesEnded = false
    }

    override func canPrevent(_: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }

    override func reset() {
        lie = []
        stage?.isHeld = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
        lie.formUnion(touches)
        tell(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches) }

    /// Told that it is no gesture, it hears nothing more until all fingers are lifted. So it is told so only then.
    private func lifted(_ touches: Set<UITouch>) {
        lie.subtract(touches)
        tell(touches)
        if lie.isEmpty { state = .failed }
    }

    private func tell(_ touches: Set<UITouch>) {
        stage?.isHeld = !lie.isEmpty
        if let at = touches.first?.location(in: view) { stage?.touched(at: at) }
    }
}

/// Notices a pointer that moves, as an iPad has one with a mouse or a trackpad.
private final class Pointer: UIHoverGestureRecognizer {
    private weak var stage: Stage?

    init(_ stage: Stage) {
        self.stage = stage
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        addTarget(self, action: #selector(moved))
    }

    override func canPrevent(_: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }

    @objc private func moved() {
        let at = location(in: view)
        if state == .began || state == .changed, stage?.pointer(at: at) == true { stage?.touched(at: at) }
    }
}

/// Notices what is scrolled with a wheel or a trackpad, where the pointer lies still.
private final class Wheel: UIPanGestureRecognizer {
    private weak var stage: Stage?

    init(_ stage: Stage) {
        self.stage = stage
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        allowedTouchTypes = []
        allowedScrollTypesMask = .all
        addTarget(self, action: #selector(scrolled))
    }

    override func canPrevent(_: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }

    /// Its place moves with what is scrolled, as a finger would. The pointer lies where it lay.
    @objc private func scrolled() {
        let at = location(in: view), by = translation(in: view)
        stage?.touched(at: CGPoint(x: at.x - by.x, y: at.y - by.y))
    }
}

/// What plays, alone on the screen: the picture, the names, the format and how far the track is, in letters to be read from where the device
/// stands. The words are under the picture, or beside it in a window that is wider than high. Nothing here is to be tapped.
private struct PocketAlone: View {
    @EnvironmentObject private var controller: Controller
    /// The listener's own size of letters, in hundredths of the usual one.
    @ScaledMetric private var letters: CGFloat = 100
    @AccessibilityFocusState private var voice: OnDevice?

    /// How large everything is, by the shorter side of the window.
    private struct Sizes {
        let title, names, note, time, bar, gap, margin: CGFloat

        init(_ window: CGSize, letters: CGFloat) {
            let side = min(window.width, window.height)
            func size(_ least: CGFloat, _ part: CGFloat) -> CGFloat { max(least, side * part) }
            title = size(28, 0.066) * letters
            names = size(20, 0.035) * letters
            note = size(16, 0.031) * letters
            time = size(14, 0.027) * letters
            bar = size(5, 0.0074)
            gap = size(14, 0.036)
            margin = size(24, 0.05)
        }
    }

    /// The parts of their size that the letters are tried in where there is too little room for all of the words.
    private static let parts: [CGFloat] = [1, 0.92, 0.84, 0.76, 0.68, 0.6]
    /// How far all of it moves about, as a part of the window.
    private static let drifts: CGFloat = 0.02

    var body: some View {
        GeometryReader { window in
            let sizes = Sizes(window.size, letters: letters / 100)
            let far = CGSize(width: window.size.width * Self.drifts, height: window.size.height * Self.drifts)
            Group {
                if window.size.width > window.size.height {
                    let room = window.size.width - window.safeAreaInsets.leading - window.safeAreaInsets.trailing - (sizes.margin + far.width) * 2
                    HStack(spacing: sizes.gap * 1.6) {
                        TrackPicture(alone: true).aspectRatio(1, contentMode: .fit).frame(maxWidth: room / 2)
                        words(sizes, .leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    // The picture gives way to the words, down to three tenths of the height: whoever has large letters wants to read them.
                    VStack(spacing: sizes.gap) {
                        TrackPicture(alone: true).aspectRatio(1, contentMode: .fit).frame(minHeight: window.size.height * 0.3)
                        words(sizes, .center).layoutPriority(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(sizes.margin)
            .modifier(Drifts(far: far))
            .padding(clear(window.safeAreaInsets))
        }
        .ignoresSafeArea()
        // The sizes are all said here, by the window and by the listener's letters together.
        .dynamicTypeSize(.large)
        .background(Ground())
    }

    /// Where the screen has a camera in it, that is kept clear of. The room of the system's bars is not: they go a moment after this has
    /// come, and nothing is to move then.
    private func clear(_ insets: EdgeInsets) -> EdgeInsets {
        EdgeInsets(top: insets.top > 40 ? insets.top : 0, leading: insets.leading, bottom: 0, trailing: insets.trailing)
    }

    /// The words, and under them what is said of the device and what is to be noted, which comes and goes. That has the room it needs, and
    /// they have what is left.
    private func words(_ sizes: Sizes, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: sizes.gap) {
            if #available(iOS 16, *) {
                ViewThatFits(in: .vertical) { ForEach(Self.parts, id: \.self) { track(sizes, side, $0) } }
            } else {
                track(sizes, side, 1)
            }
            NoticeList(alone: true, side: side, font: .system(size: sizes.note), questions: .constant(Questions()), voice: $voice)
        }
    }

    private func track(_ sizes: Sizes, _ side: HorizontalAlignment, _ part: CGFloat) -> some View {
        VStack(alignment: side, spacing: sizes.gap * part) {
            if controller.isDemo { DemoMark().font(.system(size: sizes.note * part)) }
            if let track = controller.state?.track {
                VStack(alignment: side, spacing: sizes.gap * part * 0.35) {
                    Text(Says.named(track)).font(.system(size: sizes.title * part, weight: .bold)).foregroundColor(Look.text).lineLimit(3).minimumScaleFactor(0.6)
                    if !Says.under(track).isEmpty { Text(Says.under(track)).font(.system(size: sizes.names * part)).foregroundColor(Look.dim).lineLimit(3) }
                }
            }
            VStack(alignment: side, spacing: sizes.gap * part * 0.35) {
                FormatPill(opened: .constant(true), voice: $voice, size: sizes.names * part)
                // Its room is there with every track, so that nothing moves when it comes, a moment after the names.
                Text(" ").font(.system(size: sizes.note * part)).hidden().frame(maxWidth: .infinity)
                    .overlay(alignment: side == .center ? .center : .leading) {
                        if let state = controller.state { CallOut(state: state, size: sizes.note * part).lineLimit(1).minimumScaleFactor(0.6) }
                    }
            }
            PositionLine(bar: sizes.bar, font: .system(size: sizes.time * part))
        }
        .multilineTextAlignment(side == .center ? .center : .leading)
    }
}
#endif
