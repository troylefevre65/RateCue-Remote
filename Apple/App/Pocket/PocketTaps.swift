// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import RemoteModel
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

extension UIWindow {
    /// Has the second of two taps do nothing where the first has put something else under the finger. Which that is, is for `SecondTap` to
    /// say.
    func heeds(_ second: SecondTap) { addGestureRecognizer(Taps(second)) }
}

/// Sees every finger on the window, and has the second half of a tap for itself. That is a gesture of its own from the moment the finger
/// comes down, so that nothing under the finger gets it, neither of the app's nor of the system's. All other fingers go to what they are
/// meant for.
///
/// A finger that moves is at something else: a list that has just come can be moved at once. So what moves a list goes on beside it.
private final class Taps: UIGestureRecognizer {
    private let second: SecondTap
    private let clock = MainClock()
    /// The fingers that lie on the window, each with where it came down and when.
    private var lie: [UITouch: (at: CGPoint, tick: Int)] = [:]
    /// The one that is a second half.
    private var half: UITouch?
    /// What lay over the screen at the last tap.
    private var over: [ObjectIdentifier] = []
    /// When the last finger was lifted, whatever it did.
    private var lifted: Int?
    private var watching: NSObjectProtocol?

    init(_ second: SecondTap) {
        self.second = second
        super.init(target: nil, action: nil)
        delaysTouchesEnded = false
        watching = NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: nil) { [weak self] in
            self?.keyboardMoves($0)
        }
    }

    deinit { if let watching { NotificationCenter.default.removeObserver(watching) } }

    /// A list is moved by the system's own gesture, which this leaves alone.
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { !(other is UIPanGestureRecognizer) }
    override func canBePrevented(by _: UIGestureRecognizer) -> Bool { false }

    override func reset() { (lie, half) = ([:], nil) }

    override func touchesBegan(_ touches: Set<UITouch>, with _: UIEvent) {
        for touch in touches {
            let (at, tick) = (touch.location(in: nil), clock.tick(of: touch.timestamp))
            let now = liesOver
            if now != over { second.differs() }
            lie[touch] = (at, tick)
            if half == nil, second.isSecond(x: at.x, y: at.y, at: tick) {
                half = touch
                state = .began
            } else {
                over = now
                second.tapped(x: at.x, y: at.y, at: tick)
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches, isTap: true) }
    override func touchesCancelled(_ touches: Set<UITouch>, with _: UIEvent) { lifted(touches, isTap: false) }

    private func lifted(_ touches: Set<UITouch>, isTap: Bool) {
        for touch in touches {
            guard let began = lie.removeValue(forKey: touch) else { continue }
            let (at, tick) = (touch.location(in: nil), clock.tick(of: touch.timestamp))
            if !isTap || hypot(at.x - began.at.x, at.y - began.at.y) > SecondTap.near {
                second.forget()
            } else if touch == half {
                second.kept(at: tick)
            } else {
                second.lifted(x: at.x, y: at.y, at: tick)
                // What came while the finger lay there, as the menu of a long press does, was seen by whoever held it there.
                if tick - began.tick > SecondTap.seen { over = liesOver }
            }
            lifted = tick
        }
        // Told that it is no gesture, it hears nothing more until all fingers are lifted. So it is told so only then.
        if lie.isEmpty { state = half == nil ? .failed : .ended }
    }

    /// The keyboard has a window of its own, so a finger on it is not told here. Where it goes and nobody has just had a finger on the app,
    /// it was a key that had it go: the one that searches, the last digit of a code, or the one that puts it away. That one leaves a bar of
    /// it on an iPad, and no word that it hides.
    private func keyboardMoves(_ told: Notification) {
        let now = clock.tick()
        guard lie.isEmpty, lifted.map({ now - $0 > SecondTap.again }) ?? true, let window = view as? UIWindow,
              let had = told.userInfo?[UIResponder.keyboardFrameBeginUserInfoKey] as? CGRect,
              let has = told.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect, had.height > 0, has.minY > had.minY else { return }
        second.uncovered(from: window.convert(had, from: window.screen.coordinateSpace).minY, at: now)
    }

    /// The alerts, menus and pages that lie over the app's screen. One that is on its way out is gone.
    private var liesOver: [ObjectIdentifier] {
        (view as? UIWindow)?.rootViewController?.pagesOver.filter { !$0.isBeingDismissed }.map(ObjectIdentifier.init) ?? []
    }
}

#endif
