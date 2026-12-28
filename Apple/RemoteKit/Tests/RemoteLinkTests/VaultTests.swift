// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteRules
import Testing
@testable import RemoteLink

/// What is kept of a pairing, and when it is passed over. The keychain itself is not in it: it gives nothing to a program
/// without an app's signature.
struct VaultTests {
    /// A place that can be locked, as a device that was not unlocked yet is.
    private final class Drawer: Place {
        var data: Data?
        var locked = false
        func read() -> Data? { locked ? nil : data }
        func write(_ data: Data) -> Bool {
            guard !locked else { return false }
            self.data = data
            return true
        }
        func remove() { data = nil }
    }

    private let pairing = Pairing(
        helper: "A Mac", certificate: Fingerprint(of: Data("a certificate".utf8)), host: "192.168.1.20", port: 47_826, token: "a token",
        handsetName: "A remote", handsetID: "0a1b2c3d"
    )

    @Test func aPairingIsThereAtTheNextStart() {
        let (item, word) = (Drawer(), Drawer())
        #expect(Vault(item: item, word: word).read() == nil)
        #expect(Vault(item: item, word: word).keep(pairing))
        #expect(Vault(item: item, word: word).read() == pairing)

        // Another takes its place, and the word stays.
        let before = word.data
        var moved = pairing
        moved.host = "192.168.1.21"
        #expect(Vault(item: item, word: word).keep(moved))
        #expect(Vault(item: item, word: word).read() == moved)
        #expect(word.data == before)
    }

    @Test func whatARemovedAppLeftBehindIsPassedOverAndNotDeleted() {
        let (item, word) = (Drawer(), Drawer())
        #expect(Vault(item: item, word: word).keep(pairing))
        // The word went with the app, and the keychain's item did not.
        let next = Vault(item: item, word: Drawer())
        #expect(next.read() == nil)
        #expect(item.data != nil)
        // The app that is installed next makes a word of its own.
        #expect(next.keep(pairing))
        #expect(next.read() == pairing)
        #expect(Vault(item: item, word: word).read() == nil)
    }

    @Test func aStartBeforeTheFirstUnlockLosesNothing() {
        let (item, word) = (Drawer(), Drawer())
        #expect(Vault(item: item, word: word).keep(pairing))
        for (one, other) in [(true, true), (true, false), (false, true)] {
            (item.locked, word.locked) = (one, other)
            #expect(Vault(item: item, word: word).read() == nil)
        }
        (item.locked, word.locked) = (false, false)
        #expect(Vault(item: item, word: word).read() == pairing)
    }

    @Test func forgettingTakesThePairingAway() {
        let (item, word) = (Drawer(), Drawer())
        let vault = Vault(item: item, word: word)
        #expect(vault.keep(pairing))
        vault.forget()
        #expect(vault.read() == nil)
        #expect(item.data == nil)
    }

    @Test func whatCannotBeReadIsNoPairing() {
        let (item, word) = (Drawer(), Drawer())
        let vault = Vault(item: item, word: word)
        #expect(vault.keep(pairing))
        for text in ["", "{}", "no pairing", String(decoding: item.data!, as: UTF8.self).replacingOccurrences(of: "47826", with: "0")] {
            item.data = Data(text.utf8)
            #expect(vault.read() == nil, "\(text)")
        }
    }
}
