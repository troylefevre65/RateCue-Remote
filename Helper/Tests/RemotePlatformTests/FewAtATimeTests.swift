// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemotePlatform

/// What fetches the covers for a list's lines, a few at a time.
@Suite struct FewAtATimeTests {
    /// What the pieces of work say of themselves, from whatever queue they are on.
    private final class Said: @unchecked Sendable {
        private let lock = NSLock()
        private var underWay = 0
        private var most = 0
        private var done: [Int] = []

        func begins() {
            lock.lock()
            underWay += 1
            most = max(most, underWay)
            lock.unlock()
        }

        func ends(_ number: Int) {
            lock.lock()
            underWay -= 1
            done.append(number)
            lock.unlock()
        }

        var now: (underWay: Int, most: Int, done: [Int]) {
            lock.lock()
            defer { lock.unlock() }
            return (underWay, most, done)
        }

        /// Waits for `isSo`, for as long as a busy Mac may take. False when it did not come.
        func comesTo(_ isSo: ((underWay: Int, most: Int, done: [Int])) -> Bool) -> Bool {
            for _ in 0..<2_000 {
                if isSo(now) { return true }
                Thread.sleep(forTimeInterval: 0.01)
            }
            return false
        }
    }

    @Test func soManyAreUnderWayAtOnceAndNoMoreAndAllAreDone() {
        let work = FewAtATime(label: "test.few", most: 4)
        let said = Said()
        let gate = DispatchSemaphore(value: 0)
        for number in 1...12 {
            work.run {
                said.begins()
                gate.wait()
                said.ends(number)
            }
        }
        #expect(said.comesTo { $0.underWay == 4 })
        // The other eight have their turn only once one of the four is done.
        Thread.sleep(forTimeInterval: 0.1)
        #expect(said.now.underWay == 4)
        #expect(said.now.done.isEmpty)
        for _ in 1...12 { gate.signal() }
        #expect(said.comesTo { $0.done.count == 12 })
        #expect(said.now.done.sorted() == Array(1...12))
        #expect(said.now.most == 4)
    }

    @Test func theyAreBegunInTheOrderTheyCameAndOneIsTakenAfterAllWereDone() {
        let work = FewAtATime(label: "test.few", most: 1)
        let said = Said()
        for number in 1...20 {
            work.run {
                said.begins()
                said.ends(number)
            }
        }
        #expect(said.comesTo { $0.done.count == 20 })
        #expect(said.now.done == Array(1...20))
        #expect(said.now.most == 1)
        work.run {
            said.begins()
            said.ends(21)
        }
        #expect(said.comesTo { $0.done.last == 21 })
    }

    /// A cover that is slow to come is no reason for the others to wait, as they would if each had
    /// its queue given to it beforehand.
    @Test func aSlowOneHoldsUpNoOtherWhileAnotherIsFree() {
        let work = FewAtATime(label: "test.few", most: 2)
        let said = Said()
        let gate = DispatchSemaphore(value: 0)
        work.run {
            said.begins()
            gate.wait()
            said.ends(0)
        }
        for number in 1...10 {
            work.run {
                said.begins()
                said.ends(number)
            }
        }
        #expect(said.comesTo { $0.done.count == 10 })
        #expect(said.now.done == Array(1...10))
        #expect(said.now.underWay == 1)
        gate.signal()
        #expect(said.comesTo { $0.done.last == 0 })
    }
}
