// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// Does pieces of work that wait, as for the network, a few at a time. They are begun in the order
/// they came, each as soon as one of the few is free, so that a slow one holds up no other as long
/// as there is another free.
///
/// Each of the few is a serial queue of its own. One concurrent queue with a semaphore did the same
/// until Dec 25, 2026, and had two faults. It held a thread for every piece that only waited for its
/// turn. And it borrows its threads from a pool that gives none while other work of the program
/// blocks as many as the Mac has cores. The helper itself has no such work and its tests do: five
/// tests that ask for covers waited there until most others were done, and once for longer than a
/// request has. The Hi-Fi Mac's session found it. A serial queue is given a thread of its own.
final class FewAtATime: @unchecked Sendable {
    private let lock = NSLock()
    private var free: [DispatchQueue]
    private var waiting: [() -> Void] = []

    init(label: String, most: Int) {
        free = (1...most).map { DispatchQueue(label: "\(label).\($0)") }
    }

    /// Has `work` done as soon as it is its turn. It may be asked for from any queue.
    func run(_ work: @escaping () -> Void) {
        lock.lock()
        guard let queue = free.popLast() else {
            waiting.append(work)
            return lock.unlock()
        }
        lock.unlock()
        queue.async { self.goOn(with: work, on: queue) }
    }

    /// Does `first` and then whatever waits, and is free again when nothing does.
    private func goOn(with first: @escaping () -> Void, on queue: DispatchQueue) {
        var next: (() -> Void)? = first
        while let work = next {
            autoreleasepool { work() }
            lock.lock()
            next = waiting.isEmpty ? nil : waiting.removeFirst()
            if next == nil { free.append(queue) }
            lock.unlock()
        }
    }
}
