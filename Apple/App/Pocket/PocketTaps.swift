// SPDX-License-Identifier: GPL-3.0-only
#if os(iOS)
import Combine
import RemoteModel
import SwiftUI
import UIKit.UIGestureRecognizerSubclass

extension UIWindow {
    /// Has the second of two taps do nothing where the first has put something else under the finger, and any tap where something else has come
    /// there by itself. Which that is, is for `SecondTap` to say.
    ///
    /// A window has one that listens for this. The demo has a controller of its own, and after it the remote's is heeded again: with the one
    /// from before still there each tap was told twice, so that it was its own second half and did nothing.
    func heeds(_ controller: Controller) {
        gestureRecognizers?.filter { $0 is Taps }.forEach(removeGestureRecognizer)
        addGestureRecognizer(Taps(controller))
    }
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
    /// What there was to tap in the last moments, on which page, and what tells that something may change.
    private var stood = WhatStood<AnyHashable>()
    private var stoodOn: [ObjectIdentifier] = []
    private var changing: AnyCancellable?

    init(_ controller: Controller) {
        second = controller.secondTap
        super.init(target: nil, action: nil)
        delaysTouchesEnded = false
        changing = controller.objectWillChange.sink { [weak self] in self?.changes() }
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
            _ = isGone(at: at, tick)
            lie[touch] = (at, tick)
            if half == nil, second.isSecond(x: at.x, y: at.y, at: tick) {
                half = touch
                state = .began
            } else {
                over = now
                stood.forget()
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
                // Somebody has moved what there is, and knows where it is now.
                stood.forget()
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

    /// Something of the screen may change now. What comes of a tap is meant to come. A finger that lies there has done nothing yet.
    private func changes() {
        let now = clock.tick()
        guard !lie.isEmpty || !second.isDoing(at: now) else { return }
        let things = toTap()
        stood.changes(things, at: now)
        // By then it has changed. Were the finger lifted, what came under it would be done.
        if !lie.isEmpty, half == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.looksUnderTheFinger() } }
    }

    private func looksUnderTheFinger() {
        guard half == nil, let (touch, began) = lie.first, isGone(at: began.at, clock.tick()) else { return }
        half = touch
        state = .began
    }

    /// True where something else than now stood under this place a moment ago, and nobody has tapped it away.
    private func isGone(at place: CGPoint, _ now: Int) -> Bool {
        let things = toTap()
        guard let gone = stood.gone(x: place.x, y: place.y, now: things, at: now) else { return false }
        second.changed(across: gone.thing.across, down: gone.thing.down, at: gone.at)
        return true
    }

    /// What there is to tap on the page that lies over the others, as the lyrics do on an iPad. Nothing under an alert or a menu can be tapped.
    /// Where a page has come or gone, what stood there before was on another.
    private func toTap() -> [WhatStood<AnyHashable>.Thing] {
        guard let root = (view as? UIWindow)?.rootViewController else { return [] }
        let pages = self.pages, on = pages.map(ObjectIdentifier.init)
        if on != stoodOn {
            stood.forget()
            stoodOn = on
        }
        return (pages.last ?? root).viewIfLoaded.map(ToTap.all) ?? []
    }

    /// The alerts, menus and pages that lie over the app's screen, the last over the others. One that is on its way out is gone.
    private var pages: [UIViewController] { (view as? UIWindow)?.rootViewController?.pagesOver.filter { !$0.isBeingDismissed } ?? [] }
    private var liesOver: [ObjectIdentifier] { pages.map(ObjectIdentifier.init) }
}

/// Lies behind something that a tap is for, so that it is known where that is.
final class ToTap: UIView {
    /// What it is for. Nil while it cannot be tapped.
    var what: AnyHashable?
    private let room: TapRoom
    private static let all = NSHashTable<ToTap>.weakObjects()

    init(_ room: TapRoom) {
        self.room = room
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        Self.all.add(self)
    }

    @available(*, unavailable) required init?(coder _: NSCoder) { nil }

    /// All that can be tapped on a page, each where it is now.
    static func all(on page: UIView) -> [WhatStood<AnyHashable>.Thing] { all.allObjects.compactMap { $0.isDescendant(of: page) ? $0.stands : nil } }

    /// Nil for what is out of sight, and for what moves: the listener moves it, or its page comes or goes.
    private var stands: WhatStood<AnyHashable>.Thing? {
        guard let what else { return nil }
        let above = sequence(first: self as UIResponder) { $0.next }
        var place = convert(bounds, to: nil)
        if let list = above.first(where: { $0 is UIScrollView }) as? UIScrollView {
            guard !list.isDragging, !list.isDecelerating else { return nil }
            if let line = above.first(where: { $0 is UICollectionViewCell || $0 is UITableViewCell }) as? UIView {
                guard !line.isHidden else { return nil }
                if room == .line { place = line.convert(line.bounds, to: nil) }
            }
            place = place.intersection(list.convert(list.bounds.inset(by: list.adjustedContentInset), to: nil))
        }
        guard !place.isEmpty, (above.first { $0 is UIViewController } as? UIViewController)?.transitionCoordinator == nil else { return nil }
        return .init(what, across: place.minX...place.maxX, down: place.minY...place.maxY, isOver: room == .bar)
    }
}
#endif
