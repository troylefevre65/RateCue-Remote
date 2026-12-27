// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

extension View {
    /// Presentation Mode, over all of the app. `reads` is true where somebody may be reading.
    func presents(reads: Bool) -> some View { modifier(Presents(reads: reads)) }
}

/// Holds the screen saver off and shows what plays alone. When it does either is for `PresentationWatch` to say, and whether at all is
/// for the listener.
private struct Presents: ViewModifier {
    let reads: Bool
    @EnvironmentObject private var controller: Controller
    @EnvironmentObject private var options: Options
    @Environment(\.scenePhase) private var phase
    @StateObject private var stage = Stage()

    private var music: [Bool] { [controller.isPlaying, controller.state?.track != nil] }
    /// The digits for Music are to be typed at the Mac, or Music does not play the track it came to, and a click gets it past that.
    private var waits: Bool { controller.passcodeUnderWay || controller.state?.standstill?.over == false }

    func body(content: Content) -> some View {
        content
            .background(Touches(stage: stage))
            .fullScreenCover(isPresented: Binding(get: { stage.isAlone }, set: { if !$0 { stage.watch.touched() } })) {
                TelevisionAlone { stage.watch.touched() }
            }
            .onAppear {
                stage.watch.isOn = options.presentation
                stage.watch.reads = reads
                stage.watch.isHeld = waits
                stage.watch.music(plays: music[0], hasTrack: music[1])
                keepOn()
            }
            .onChange(of: options.presentation) { stage.watch.isOn = $0 }
            .onChange(of: reads) { stage.watch.reads = $0 }
            .onChange(of: music) { stage.watch.music(plays: $0[0], hasTrack: $0[1]) }
            // Words can be typed at an iPhone as well, and then nobody touches this remote.
            .onChange(of: controller.sought) { _ in stage.watch.touched() }
            .onChange(of: waits) { stage.watch.isHeld = $0 }
            .onChange(of: controller.passcodeUnderWay) { _ in keepOn() }
            .onChange(of: stage.keepsOn) { _ in keepOn() }
            .onChange(of: phase) { if $0 == .active { keepOn() } }
    }

    /// The digits of a passcode are to be read while somebody types them at the Mac, with Presentation Mode or without.
    private func keepOn() { UIApplication.shared.isIdleTimerDisabled = stage.keepsOn || controller.passcodeUnderWay }
}

/// What the watch says, for the screen to show.
private final class Stage: ObservableObject {
    @Published private(set) var isAlone = false
    @Published private(set) var keepsOn = false
    weak var window: UIWindow?

    private(set) lazy var watch: PresentationWatch = .init(clock: MainClock(), mayBegin: { [weak self] in self?.isFree ?? false }) { [weak self] in
        guard let self else { return }
        isAlone = watch.isAlone
        keepsOn = watch.keepsOn
    }

    /// Nothing lies over the app's screen, neither of its own nor of the system's. Whoever goes by what is read out needs the controls.
    private var isFree: Bool {
        guard let root = window?.rootViewController, !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning else { return false }
        return !root.presentsSomething
    }
}

private extension UIViewController {
    /// An alert, a menu, or a page over this one. What a tab has that is not in front does not count, nor does a search field: the system
    /// has one lie over its own page.
    var presentsSomething: Bool {
        guard viewIfLoaded?.window != nil else { return false }
        if let over = presentedViewController, !(over is UISearchController) || over.presentsSomething { return true }
        return children.contains(where: \.presentsSomething)
    }
}

/// Notices each touch and each press of the remote, and takes none of them from what it is meant for.
///
/// What plays goes on being shown alone until a press has ended, or a finger has moved or been lifted. A finger lies on the remote before
/// it clicks: had the controls come back with it, its click would be for the one that has the focus, which is Pause as a rule. And Play/Pause
/// is for whatever was there as it was pressed.
private struct Touches: UIViewRepresentable {
    let stage: Stage

    func makeUIView(context _: Context) -> UIView { Place(stage) }
    func updateUIView(_: UIView, context _: Context) {}

    private final class Place: UIView {
        private let stage: Stage

        init(_ stage: Stage) {
            self.stage = stage
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        /// What lies over the app's screen is in its window too.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, window !== stage.window else { return }
            stage.window = window
            window.addGestureRecognizer(Notices(stage))
        }
    }

    private final class Notices: UIGestureRecognizer {
        private weak var stage: Stage?

        init(_ stage: Stage) {
            self.stage = stage
            super.init(target: nil, action: nil)
            let touches: [UITouch.TouchType] = [.indirect]
            let presses: [UIPress.PressType] = [.upArrow, .downArrow, .leftArrow, .rightArrow, .select, .menu, .playPause, .pageUp, .pageDown]
            allowedTouchTypes = touches.map { NSNumber(value: $0.rawValue) }
            allowedPressTypes = presses.map { NSNumber(value: $0.rawValue) }
            cancelsTouchesInView = false
            delaysTouchesEnded = false
        }

        /// Where the finger came down, as the remote has it. Nil while none lies there.
        private var began: CGPoint?
        private var pressed = 0
        /// How far a finger that means to click may slip: some two millimeters.
        private static let slips = 120.0

        override func reset() { (began, pressed) = (nil, 0) }

        override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
            began = touches.first?.location(in: view)
            begins()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with _: UIEvent) {
            guard stage?.isAlone == true, let began, let now = touches.first?.location(in: view) else { return }
            if hypot(now.x - began.x, now.y - began.y) > Self.slips { stage?.watch.touched() }
        }

        override func touchesEnded(_: Set<UITouch>, with _: UIEvent) { lifted() }
        override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) { lifted() }

        override func pressesBegan(_ presses: Set<UIPress>, with _: UIPressesEvent) {
            pressed += presses.count
            begins()
        }

        override func pressesEnded(_ presses: Set<UIPress>, with _: UIPressesEvent) { released(presses.count) }
        override func pressesCancelled(_ presses: Set<UIPress>, with _: UIPressesEvent) { released(presses.count) }

        private func begins() { if stage?.isAlone == false { stage?.watch.touched() } }

        private func lifted() {
            began = nil
            ends()
        }

        private func released(_ count: Int) {
            pressed = max(0, pressed - count)
            ends()
        }

        /// Told that it is no gesture, it hears nothing more until all is let go. So it is told so only then: a finger can stay where it is
        /// for several clicks.
        private func ends() {
            stage?.watch.touched()
            if began == nil, pressed == 0 { state = .failed }
        }
    }
}

/// What plays, alone on the screen: the picture, the names, the format and how far the track is. Nothing here is to be clicked, and any
/// touch of the remote brings back what there is.
private struct TelevisionAlone: View {
    let back: () -> Void
    @EnvironmentObject private var controller: Controller
    @State private var id = UUID()
    @AccessibilityFocusState private var voice: OnDevice?

    var body: some View {
        // The remote's buttons go to what has the focus, so there is one thing that has it. Nobody sees that it does.
        Button(action: back) {
            HStack(alignment: .center, spacing: 90) {
                TrackPicture().frame(width: 740, height: 740)
                VStack(alignment: .leading, spacing: 40) {
                    if let track = controller.state?.track {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(Says.named(track)).font(.system(size: 72, weight: .bold)).foregroundColor(Look.text).lineLimit(3).minimumScaleFactor(0.6)
                            Text(Says.under(track)).font(.system(size: 38)).foregroundColor(Look.dim).lineLimit(3)
                        }
                    }
                    FormatPill(opened: .constant(true), voice: $voice, large: true)
                        // The room under it is there with every track, so that nothing moves when this comes, a moment after the names.
                        .overlay(alignment: .bottomLeading) {
                            ZStack { if let state = controller.state { CallOut(state: state, large: true).fixedSize() } }.alignmentGuide(.bottom) { $0[.top] - 10 }
                        }
                    TelevisionPosition().padding(.top, 36)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Under all of it, which stays where it is when a notice comes or goes.
                .overlay(alignment: .bottomLeading) {
                    NoticeList(acts: false, questions: .constant(Questions()), voice: $voice).alignmentGuide(.bottom) { $0[.top] - 44 }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(Drifts())
        }
        .buttonStyle(Unseen())
        .background(Ground())
        .onPlayPauseCommand { controller.transport(controller.isPlaying ? .pause : .play) }
        .onAppear { controller.nowPlaying(inSight: true, by: id) }
        .onDisappear { controller.nowPlaying(inSight: false, by: id) }
    }

    private struct Unseen: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }
}

/// Moves what is shown about, by a few points and so slowly that nobody sees it move. A screen that shows the same for hours can keep a
/// faint image of it.
private struct Drifts: ViewModifier {
    @Environment(\.displayScale) private var scale
    private static let far = CGSize(width: 40, height: 24)

    func body(content: Content) -> some View {
        // At its furthest it is still where every television shows it.
        let content = content.padding(.horizontal, Self.far.width).padding(.vertical, Self.far.height)
        TimelineView(.periodic(from: .now, by: 1)) { time in
            let at = time.date.timeIntervalSinceReferenceDate
            content.offset(x: pixels(Self.far.width * sin(at / 97)), y: pixels(Self.far.height * sin(at / 61)))
        }
    }

    /// Letters between two pixels would be blurred.
    private func pixels(_ points: Double) -> Double { (points * scale).rounded() / scale }
}
#endif
