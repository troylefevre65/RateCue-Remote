// SPDX-License-Identifier: GPL-3.0-only
#if os(tvOS)
import RemoteModel
import SwiftUI

extension UIWindow {
    /// Has the second of two clicks do nothing where the first has given the focus to something else. Which that is, is for `SecondTap` to
    /// say.
    ///
    /// A window has one that listens for this. The demo has a controller of its own, and after it the remote's is heeded again: with the one
    /// from before still there each click was told twice.
    func heeds(_ controller: Controller) {
        gestureRecognizers?.filter { $0 is Clicks }.forEach(removeGestureRecognizer)
        addGestureRecognizer(Clicks(controller.secondTap))
    }
}

extension SecondTap {
    /// What has the focus is something else now, and nobody has clicked for it.
    func changedInFocus() { changed(across: 0...0, down: 0...0, at: MainClock().tick()) }
}

/// Sees every click of the remote, and has the second half of one for itself. That is a gesture of its own from the moment the button goes
/// down, so that what has the focus does not get it. All other clicks go to what they are meant for.
///
/// Where the focus goes by itself after a click, there is something else for the next one. Where the listener moves it, or has pressed
/// another button since, the next click is for what they have gone to, however soon it is.
private final class Clicks: UIGestureRecognizer {
    private let second: SecondTap
    private let clock = MainClock()
    private var watching: NSObjectProtocol?
    /// The buttons that are down.
    private var down: Set<UIPress> = []

    init(_ second: SecondTap) {
        self.second = second
        super.init(target: nil, action: nil)
        allowedTouchTypes = []
        let presses: [UIPress.PressType] = [.select, .menu, .playPause, .upArrow, .downArrow, .leftArrow, .rightArrow]
        allowedPressTypes = presses.map { NSNumber(value: $0.rawValue) }
        watching = NotificationCenter.default.addObserver(forName: UIFocusSystem.didUpdateNotification, object: nil, queue: nil) { [weak self] in
            guard let self, let went = $0.userInfo?[UIFocusSystem.focusUpdateContextUserInfoKey] as? UIFocusUpdateContext else { return }
            if went.focusHeading.isEmpty { second.did(at: clock.tick()) } else { second.forget() }
        }
    }

    deinit { if let watching { NotificationCenter.default.removeObserver(watching) } }

    override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }

    override func reset() { down = [] }

    override func pressesBegan(_ presses: Set<UIPress>, with _: UIPressesEvent) {
        down.formUnion(presses)
        for press in presses {
            let tick = clock.tick(of: press.timestamp)
            guard let place = Self.place(of: press) else {
                second.forget()
                continue
            }
            if second.isSecond(x: 0, y: place, at: tick) {
                state = .began
            } else {
                second.tapped(x: 0, y: place, at: tick)
            }
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with _: UIPressesEvent) {
        for press in presses {
            guard let place = Self.place(of: press) else { continue }
            let tick = clock.tick(of: press.timestamp)
            if isHalf { second.kept(at: tick) } else { second.lifted(x: 0, y: place, at: tick) }
        }
        released(presses)
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with _: UIPressesEvent) {
        if presses.contains(where: { Self.place(of: $0) != nil }) { second.forget() }
        released(presses)
    }

    /// The click is for what has the focus, and Play/Pause for Music whatever has it. So the two are at places of their own, far apart.
    /// Nil for a button that leads on to something else.
    private static func place(of press: UIPress) -> Double? { press.type == .select ? 0 : press.type == .playPause ? 1_000 : nil }

    private var isHalf: Bool { state == .began || state == .changed }

    /// Told that it is no gesture, it hears nothing more until every button is up. So it is told so only then.
    private func released(_ presses: Set<UIPress>) {
        down.subtract(presses)
        if down.isEmpty { state = isHalf ? .ended : .failed }
    }
}
#endif
