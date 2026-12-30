// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct WordsTests {
    @Test func capitalsAndSpacesOfAnyKindDoNotCount() {
        #expect("Take Five".plain == "take five")
        #expect("  TAKE \t five\n".plain == "take five")
        // The space that no line is broken at, and the narrow one.
        #expect("\u{a0}Take\u{a0}\u{202f}Five\u{a0}".plain == "take five")
        #expect(" \u{a0} ".plain == "")
        #expect("".plain == "")
    }

    @Test func anAccentIsTheSameWrittenAsOneCharacterOrAsTwo() {
        #expect("Caf\u{e9}".plain == "Cafe\u{301}".plain)
        #expect("\u{c5}sa".plain == "a\u{30a}sa".plain)
        // Without its accent it is another word.
        #expect("Caf\u{e9}".plain != "Cafe".plain)
    }
}
