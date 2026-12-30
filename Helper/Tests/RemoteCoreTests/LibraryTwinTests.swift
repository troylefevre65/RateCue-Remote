// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteCore

/// Which track of the library is the one that plays from outside it, by nothing but how long each is.
@Suite struct LibraryTwinTests {
    private static let clean = LibraryTwin(persistentID: "00000000000000C1", duration: 216.839)
    private static let explicit = LibraryTwin(persistentID: "00000000000000E1", duration: 216.887)

    /// The order the library lists them in is Music's, and says nothing.
    @Test(arguments: [[clean, explicit], [explicit, clean]]) func theOneOfItsLengthIsFoundInEitherOrder(twins: [LibraryTwin]) {
        #expect(LibraryTwin.match(for: 216.8875, among: twins) == .one(persistentID: Self.explicit.persistentID))
        #expect(LibraryTwin.match(for: 216.838, among: twins) == .one(persistentID: Self.clean.persistentID))
        // Another edition than both.
        #expect(LibraryTwin.match(for: 216.935, among: twins) == .none)
    }

    /// Two exact lengths that are apart show two editions. A length in whole seconds, or none, shows nothing.
    @Test func onlyTwoExactLengthsThatAreApartShowTwoEditions() {
        #expect(LibraryTwin.showTwoEditions(216.839, 216.887))
        #expect(LibraryTwin.showTwoEditions(216.887, 216.898))
        #expect(!LibraryTwin.showTwoEditions(216.887, 216.896))
        #expect(!LibraryTwin.showTwoEditions(216.887, 216.8875))
        #expect(!LibraryTwin.showTwoEditions(216, 216.887))
        #expect(!LibraryTwin.showTwoEditions(216.887, 217))
        #expect(!LibraryTwin.showTwoEditions(0, 216.887))
        #expect(!LibraryTwin.showTwoEditions(216.887, 0))
    }

    @Test func anotherEditionByItselfIsNotTakenForIt() {
        #expect(LibraryTwin.match(for: 216.887, among: [Self.clean]) == .none)
        #expect(LibraryTwin.match(for: 216.887, among: []) == .none)
    }

    @Test func twoOfItsLengthAreNotToldApart() {
        let again = LibraryTwin(persistentID: "00000000000000E2", duration: 216.8875)
        #expect(LibraryTwin.match(for: 216.887, among: [Self.explicit, again, Self.clean]) == .unclear(2))
    }

    /// Music gives some lengths cut to whole seconds, and then each edition within that second could be the one.
    @Test func aLengthInWholeSecondsProvesNothing() {
        #expect(LibraryTwin.match(for: 216, among: [Self.explicit]) == .unclear(1))
        #expect(LibraryTwin.match(for: 216, among: [Self.clean, Self.explicit]) == .unclear(2))
        #expect(LibraryTwin.match(for: 217, among: [Self.clean, Self.explicit]) == .none)
        #expect(LibraryTwin.match(for: 215.999_9, among: [Self.clean]) == .unclear(1))
        let cut = LibraryTwin(persistentID: "00000000000000C2", duration: 216)
        #expect(LibraryTwin.match(for: 216, among: [cut]) == .unclear(1))
        #expect(LibraryTwin.match(for: 216.887, among: [cut]) == .unclear(1))
        #expect(LibraryTwin.match(for: 217.2, among: [cut]) == .none)
        // Beside one that is exactly as long it is not asked about.
        #expect(LibraryTwin.match(for: 216.887, among: [cut, Self.explicit]) == .one(persistentID: Self.explicit.persistentID))
    }

    @Test func aLengthThatIsNotKnownCouldBeAny() {
        #expect(LibraryTwin.match(for: 0, among: [Self.explicit]) == .unclear(1))
        #expect(LibraryTwin.match(for: 0, among: []) == .none)
        #expect(LibraryTwin.match(for: 216.935, among: [Self.clean, LibraryTwin(persistentID: "00000000000000F1", duration: 0)]) == .unclear(1))
    }
}
