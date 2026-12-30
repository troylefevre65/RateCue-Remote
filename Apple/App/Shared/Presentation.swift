// SPDX-License-Identifier: GPL-3.0-only
import Combine
import RemoteModel
import SwiftUI

/// What the app's screen says of itself for Presentation Mode.
struct OnStage: Equatable {
    /// Somebody may be reading: a list is open, or Settings.
    var reads = false
    /// The words of the track are open, and somebody reads along.
    var follows = false
    /// The part of the window that has a list beside Now Playing, while nothing lies over it. Whoever touched that last may be reading.
    var list: CGRect?
    /// Something of the screen's own waits for the listener, as a pairing does.
    var waits = false
    /// How many pages lie over the screen over which what plays may be shown.
    var pages = 0
}

extension View {
    /// Presentation Mode, over all of the app.
    func presents(_ screen: OnStage) -> some View { modifier(Presents(screen: screen)) }
}

/// Keeps the screen on, and shows what plays alone. When it does either is for `PresentationWatch` to say, and whether at all is for the
/// listener.
private struct Presents: ViewModifier {
    let screen: OnStage
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @Environment(\.scenePhase) private var phase
    @StateObject private var stage = Stage()

    private static let needsTheControls = NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)
        .merge(with: NotificationCenter.default.publisher(for: UIAccessibility.switchControlStatusDidChangeNotification))

    private var music: [Bool] { [controller.isPlaying, controller.state?.track != nil] }
    /// The digits for Music are to be typed at the Mac, or Music does not play the track it came to, and a tap gets it past that.
    private var waits: Bool { screen.waits || controller.passcodeUnderWay || controller.state?.standstill?.over == false }
    /// The digits of a passcode are to be read while somebody types them at the Mac, with Presentation Mode or without.
    private var keepsOn: Bool { stage.keepsOn || options.keepScreenOn || controller.passcodeUnderWay }

    func body(content: Content) -> some View {
        content
            .background(Touches(stage: stage, controller: controller))
            .shownAlone(stage)
            .onAppear {
                stage.screen = screen
                stage.watch.isOn = options.presentation
                stage.watch.isHeld = waits
                stage.watch.music(plays: music[0], hasTrack: music[1])
                keepOn(keepsOn)
            }
            .onChange(of: screen) { stage.screen = $0 }
            .onChange(of: options.presentation) { stage.watch.isOn = $0 }
            .onChange(of: music) { stage.watch.music(plays: $0[0], hasTrack: $0[1]) }
            // Words can be typed where nobody touches this screen: with the keyboard, or for an Apple TV at an iPhone.
            .onChange(of: controller.sought) { _ in stage.watch.touched() }
            .onChange(of: waits) { stage.watch.isHeld = $0 }
            // Turned on while what plays is shown alone. Whoever goes by what is read out needs the controls.
            .onReceive(Self.needsTheControls) { _ in stage.watch.touched() }
            .onChange(of: keepsOn) { keepOn($0) }
            .onChange(of: phase) {
                if $0 == .active { keepOn(keepsOn) }
                // The screen went out, or gave way to another app: it is come back to with everything on it. Or what lay over it has gone,
                // such as a call, and somebody is there.
                if $0 != .inactive { stage.watch.touched() }
            }
    }

    private func keepOn(_ on: Bool) { UIApplication.shared.isIdleTimerDisabled = on }
}

/// Has the app's window tell of every touch, and heed the second of two taps. What lies over the app's screen is in that window too.
private struct Touches: UIViewRepresentable {
    let stage: Stage
    let controller: Controller

    func makeUIView(context _: Context) -> UIView { Place(stage, controller) }
    func updateUIView(_: UIView, context _: Context) {}

    private final class Place: UIView {
        private let stage: Stage
        private let controller: Controller

        init(_ stage: Stage, _ controller: Controller) {
            self.stage = stage
            self.controller = controller
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, window !== stage.window else { return }
            stage.window = window
            window.tells(stage)
            window.heeds(controller)
        }
    }
}

extension MainClock {
    /// When a finger or a button was where it is told of. Where the app has been at something else, it is told of that late.
    func tick(of event: TimeInterval) -> Int { tick() - Int((ProcessInfo.processInfo.systemUptime - event) * 1_000) }
}

/// What the watch says, for the screen to show, and what the screen tells it.
final class Stage: ObservableObject {
    @Published private(set) var isAlone = false
    @Published private(set) var keepsOn = false
    /// The app's own window.
    weak var window: UIWindow?
    /// True while a finger lies on that window.
    var isHeld = false
    var screen = OnStage() {
        didSet {
            watch.follows = screen.follows
            tellReads()
        }
    }
    /// True where the list beside Now Playing was touched last.
    private var inList = false
    /// Where a pointer was last.
    private var pointer: CGPoint?

    private(set) lazy var watch: PresentationWatch = .init(clock: MainClock(), mayBegin: { [weak self] in self?.isFree ?? false }) { [weak self] in
        guard let self else { return }
        if isAlone != watch.isAlone { isAlone = watch.isAlone }
        if keepsOn != watch.keepsOn { keepsOn = watch.keepsOn }
    }

    func touched(at point: CGPoint) {
        inList = screen.list?.contains(point) ?? false
        watch.touched()
        tellReads()
    }

    /// True for a pointer that has moved to this place. One that lies still is told of as well, whenever something else comes under it.
    func pointer(at point: CGPoint?) -> Bool {
        guard let point else { return false }
        defer { pointer = point }
        return pointer != nil && pointer != point
    }

    private func tellReads() { watch.reads = screen.reads || screen.list != nil && inList }

    /// Nothing lies over the app's screen that waits for somebody, neither of its own nor of the system's, and nobody has a finger on it.
    /// Whoever goes by what is read out needs the controls.
    private var isFree: Bool {
        guard let window, let root = window.rootViewController, window.windowScene?.activationState == .foregroundActive, !isHeld,
              !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning else { return false }
        return root.pagesOver.count <= screen.pages
    }
}

extension UIViewController {
    /// The alerts, menus and pages that lie over this one, one over the other. What a tab has that is not in front does not count, nor does
    /// a search field: the system has one lie over its own page.
    var pagesOver: [UIViewController] {
        var found: [UIViewController] = []
        lookOver(&found)
        return found.filter { !($0 is UISearchController) }
    }

    /// What is in a page answers with what lies over the page as well, so each is counted once.
    private func lookOver(_ found: inout [UIViewController]) {
        guard viewIfLoaded?.window != nil else { return }
        if let over = presentedViewController, !found.contains(over) {
            found.append(over)
            over.lookOver(&found)
        }
        for child in children { child.lookOver(&found) }
    }
}

/// Moves what is shown about, by a little and so slowly that nobody sees it move. A screen that shows the same for hours can keep a faint
/// image of it.
struct Drifts: ViewModifier {
    /// How far to each side.
    let far: CGSize
    @Environment(\.displayScale) private var scale

    func body(content: Content) -> some View {
        // At its furthest it is still in its room.
        let content = content.padding(.horizontal, far.width).padding(.vertical, far.height)
        TimelineView(.periodic(from: .now, by: 1)) { time in
            let at = time.date.timeIntervalSinceReferenceDate
            content.offset(x: pixels(far.width * sin(at / 97)), y: pixels(far.height * sin(at / 61)))
        }
    }

    /// Letters between two pixels would be blurred.
    private func pixels(_ points: Double) -> Double { (points * scale).rounded() / scale }
}
