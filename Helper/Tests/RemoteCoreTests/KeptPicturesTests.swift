// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import Testing

/// Which pictures the helper keeps, and which of them answers for a size.
@Suite struct KeptPicturesTests {
    private func picture(_ bytes: Int) -> Data { Data(repeating: 1, count: bytes) }

    @Test func aLargerPictureDoesForASmallerOneAndNotTheOtherWayAbout() {
        var kept = KeptPictures(most: 10, mostBytes: 1_000)
        kept.keep(picture(30), key: "a", side: 300, at: 1)
        #expect(kept.picture("a", side: 300)?.data.count == 30)
        #expect(kept.picture("a", side: 32)?.data.count == 30)
        #expect(kept.picture("a", side: 600) == nil)
        #expect(kept.picture("b", side: 300) == nil)
        // The larger one takes its place, and does for both.
        kept.keep(picture(120), key: "a", side: 1_200, at: 2)
        #expect(kept.pictures.count == 1)
        #expect(kept.picture("a", side: 300)?.side == 1_200)
        #expect(kept.picture("a", side: 1_200)?.at == 2)
        // One that is asked for afresh at a smaller size is kept beside it, and is the nearer one.
        kept.keep(picture(31), key: "a", side: 300, at: 3)
        #expect(kept.pictures.count == 2)
        #expect(kept.picture("a", side: 300)?.at == 3)
        #expect(kept.picture("a", side: 301)?.at == 2)
    }

    @Test func thereAreSoManyAtMostAndTheFirstGoesFirst() {
        var kept = KeptPictures(most: 3, mostBytes: 1_000)
        for (at, key) in ["a", "b", "c", "d"].enumerated() { kept.keep(picture(10), key: key, side: 300, at: Double(at)) }
        #expect(kept.pictures.map(\.key) == ["b", "c", "d"])
        // One that is kept again is the newest.
        kept.keep(picture(10), key: "b", side: 300, at: 9)
        kept.keep(picture(10), key: "e", side: 300, at: 10)
        #expect(kept.pictures.map(\.key) == ["d", "b", "e"])
    }

    @Test func theyWeighSoMuchAtMostTogetherAndTheNewestStays() {
        var kept = KeptPictures(most: 100, mostBytes: 100)
        for key in ["a", "b", "c"] { kept.keep(picture(40), key: key, side: 300, at: 0) }
        #expect(kept.pictures.map(\.key) == ["b", "c"])
        #expect(kept.bytes == 80)
        // One that is heavier than all of them may be together is kept alone, for whoever asks next.
        kept.keep(picture(500), key: "large", side: 1_200, at: 1)
        #expect(kept.pictures.map(\.key) == ["large"])
        kept.keep(picture(40), key: "d", side: 300, at: 2)
        #expect(kept.pictures.map(\.key) == ["d"])
    }
}
