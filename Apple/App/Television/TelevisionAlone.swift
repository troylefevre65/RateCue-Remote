// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

extension View {
    /// What plays, alone, over this.
    func shownAlone(_ stage: Stage) -> some View { modifier(ShownAlone(stage: stage)) }
}

/// It lies over the app as a page of its own, which the remote's buttons go to.
private struct ShownAlone: ViewModifier {
    @ObservedObject var stage: Stage

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: Binding(get: { stage.isAlone }, set: { if !$0 { stage.watch.touched() } })) {
            TelevisionAlone { stage.watch.touched() }.inTheChosenLook(marked: false)
        }
    }
}

extension UIWindow {
    /// Has the stage told of each touch and each press of the remote.
    func tells(_ stage: Stage) { addGestureRecognizer(Notices(stage)) }
}

/// Notices each touch and each press of the remote, and takes none of them from what it is meant for.
///
/// What plays goes on being shown alone until a press has ended, or a finger has moved or been lifted. A finger lies on the remote before
/// it clicks: had the controls come back with it, its click would be for the one that has the focus, which is Pause as a rule. And Play/Pause
/// is for whatever was there as it was pressed.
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
                TrackPicture(alone: true).frame(width: 740, height: 740)
                VStack(alignment: .leading, spacing: 40) {
                    if controller.isDemo { DemoMark().font(.system(size: 34)) }
                    if let track = controller.state?.track {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(Says.named(track)).font(.system(size: 72, weight: .bold)).foregroundColor(Look.text).lineLimit(3).minimumScaleFactor(0.6)
                            Text(Says.under(track)).font(.system(size: 38)).foregroundColor(Look.dim).lineLimit(3)
                        }
                    }
                    FormatPill(opened: .constant(true), voice: $voice, size: 38)
                        // The room under it is there with every track, so that nothing moves when this comes, a moment after the names.
                        .overlay(alignment: .bottomLeading) {
                            ZStack { if let state = controller.state { CallOut(state: state, size: 34).fixedSize() } }.alignmentGuide(.bottom) { $0[.top] - 10 }
                        }
                    PositionLine.television.padding(.top, 36)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // Under all of it, which stays where it is when a notice comes or goes.
                .overlay(alignment: .bottomLeading) {
                    NoticeList(alone: true, side: .leading, questions: .constant(Questions()), voice: $voice).alignmentGuide(.bottom) { $0[.top] - 44 }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // At its furthest it is still where every television shows it.
            .modifier(Drifts(far: CGSize(width: 40, height: 24)))
        }
        .buttonStyle(Unseen())
        .background(Ground())
        .onPlayPauseCommand { controller.transport(controller.isPlaying ? .pause : .play) }
        .onAppear {
            controller.nowPlaying(inSight: true, by: id)
            controller.formatOpened(true, by: id)
        }
        .onDisappear {
            controller.nowPlaying(inSight: false, by: id)
            controller.formatOpened(false, by: id)
        }
    }

    private struct Unseen: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label }
    }
}
#endif
