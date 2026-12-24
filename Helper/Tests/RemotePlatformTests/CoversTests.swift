// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import Testing

/// Which addresses the helper fetches a cover from, and which covers it knows.
@Suite struct CoversTests {
    static let cover = "https://is1-ssl.mzstatic.com/image/thumb/Music/7f/9f/d6/mzi.vtnaewef.jpg/100x100bb.jpg"

    @Test func aCoversAddressIsTakenAtTheSizeAsked() {
        #expect(CoverAddress.sized(Self.cover, side: 600)?.absoluteString == "https://is1-ssl.mzstatic.com/image/thumb/Music/7f/9f/d6/mzi.vtnaewef.jpg/600x600bb.jpg")
        #expect(CoverAddress.sized(Self.cover, side: 64)?.absoluteString.hasSuffix("/300x300bb.jpg") == true)
        #expect(CoverAddress.sized(Self.cover, side: 301)?.absoluteString.hasSuffix("/600x600bb.jpg") == true)
    }

    @Test func nothingButACoverOnApplesImageHostIsFetched() {
        // What a search answer holds cannot send the helper to another host, or to another kind of address.
        for address in [
            "https://example.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "https://mzstatic.com.example.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "http://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "https://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg?to=elsewhere",
            "https://is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg",
            "https://user@is1-ssl.mzstatic.com/image/thumb/Music/a/b/c/x.jpg/100x100bb.jpg",
            "file:///etc/hosts", "", "not an address"
        ] {
            #expect(CoverAddress.sized(address, side: 600) == nil, "\(address)")
        }
        #expect(throws: CoverAddress.Failure.notApples) { try AppleCoverFetcher().cover(at: "https://example.com/a/100x100bb.jpg", side: 600) }
    }

    @Test func aTrackIsKnownByItsTitleAndItsAlbumsWhateverTheirCase() {
        var known = KnownCovers()
        known.remember(CatalogAlbum(albumID: 268443092, title: "Kind of Blue", artist: "Miles Davis", tracks: [
            CatalogTrack(trackID: 1, albumID: 268443092, title: "So What", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 1, artworkURL: Self.cover),
            // A track with an address that is not Apple's is not remembered, and one with none neither.
            CatalogTrack(trackID: 2, albumID: 268443092, title: "Freddie Freeloader", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 2, artworkURL: "https://example.com/x/100x100bb.jpg"),
            CatalogTrack(trackID: 3, albumID: 268443092, title: "Blue in Green", artist: "Miles Davis", album: "Kind of Blue", trackNumber: 3)
        ]))
        #expect(known.address(title: "So What", album: "Kind of Blue") == Self.cover)
        #expect(known.address(title: "SO WHAT", album: "kind  of blue") == Self.cover)
        // The same title on another album is another track.
        #expect(known.address(title: "So What", album: "Greatest Hits") == nil)
        #expect(known.address(title: "Freddie Freeloader", album: "Kind of Blue") == nil)
        #expect(known.address(title: "Blue in Green", album: "Kind of Blue") == nil)
    }
}
