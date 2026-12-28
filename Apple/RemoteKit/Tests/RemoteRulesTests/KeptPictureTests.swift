// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Testing
@testable import RemoteRules

/// The playing track's picture as it is kept on the device. The bytes here are no picture: the file
/// does not look into them.
@Suite struct KeptPictureTests {
    private let helper = "0123456789abcdef"
    private let picture = Data((0..<2_000).map { UInt8(truncatingIfNeeded: $0 * 7) })
    private var mark: Int { KeptPicture.mark(of: picture) }
    private var kept: KeptPicture { KeptPicture(helper: helper, ref: "track-1", words: 1_234, mark: mark, picture: picture) }

    @Test func whatWasWrittenIsReadBackAsItWas() throws {
        let read = try #require(KeptPicture(reading: kept.written(), helper: helper))
        #expect(read.ref == "track-1")
        #expect(read.words == 1_234)
        #expect(read.mark == mark)
        #expect(read.picture == picture)
        #expect(read.isOf(helper: helper, ref: "track-1", words: 1_234, mark: mark))
        #expect(!read.isOf(helper: helper, ref: "track-2", words: 1_234, mark: mark))
        #expect(!read.isOf(helper: helper, ref: "track-1", words: 1_235, mark: mark))
        #expect(!read.isOf(helper: helper, ref: "track-1", words: 1_234, mark: mark &+ 1))
        #expect(!read.isOf(helper: "fedcba9876543210", ref: "track-1", words: 1_234, mark: mark))
    }

    @Test func aFileOfAnotherHelperIsNotRead() {
        #expect(KeptPicture(reading: kept.written(), helper: "fedcba9876543210") == nil)
    }

    @Test func aFileThatIsCutShortOrHasMoreInItIsNotRead() {
        let written = kept.written()
        #expect(KeptPicture(reading: written.dropLast(), helper: helper) == nil)
        // Wherever the cut falls, in a number, in a text or in the picture.
        for length in 0..<200 { #expect(KeptPicture(reading: written.prefix(length), helper: helper) == nil, "\(length)") }
        #expect(KeptPicture(reading: written + [0], helper: helper) == nil)
        #expect(KeptPicture(reading: Data(), helper: helper) == nil)
        #expect(KeptPicture(reading: Data("not one of these".utf8), helper: helper) == nil)
    }

    @Test func aPictureThatIsNotTheOneItsMarkTellsOfIsNotRead() {
        var written = kept.written()
        written[written.count - 5] &+= 1
        #expect(KeptPicture(reading: written, helper: helper) == nil)
        // Nor one with no picture in it.
        let none = KeptPicture(helper: helper, ref: "track-1", words: 1_234, mark: KeptPicture.mark(of: Data()), picture: Data())
        #expect(KeptPicture(reading: none.written(), helper: helper) == nil)
    }

    @Test func aFileOfAnotherFormOrLargerThanAnyCoverIsNotRead() {
        var later = kept.written()
        later[7] += 1
        #expect(KeptPicture(reading: later, helper: helper) == nil)
        let large = Data(count: KeptPicture.most)
        let file = KeptPicture(helper: helper, ref: "track-1", words: 1_234, mark: KeptPicture.mark(of: large), picture: large).written()
        #expect(KeptPicture(reading: file, helper: helper) == nil)
    }

    @Test func aPicturesMarkIsTheSameInEveryRun() {
        // The two are published examples of the hash. The mark is in a file that a later run of the app reads.
        #expect(KeptPicture.mark(of: Data("a".utf8)) == Int(truncatingIfNeeded: 0xAF63_DC4C_8601_EC8C as UInt64))
        #expect(KeptPicture.mark(of: Data("foobar".utf8)) == Int(truncatingIfNeeded: 0x8594_4171_F739_67E8 as UInt64))
    }
}
