// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemoteTestSupport
import Testing
@testable import RemotePlatform

/// The cover of a playing track that streams from the listener's cloud library, by the number its
/// album has in Apple's store. Asked for the picture of such a track, Music has stopped answering
/// everybody for a minute.
@Suite struct CloudCoverTests {
    private static let cloudID = "D1713CFD2CF13A31"

    /// A helper whose Music has a track of the cloud library, and all that is asked for its cover.
    private final class Stage {
        let covers = FakeCovers()
        let shelf: Shelf
        let library: FakeLibrary
        let upNext = FakeUpNext()
        let rig: Rig
        let album: FakeMusic.Album
        let client: RemoteClient
        private var written: [String] = []

        /// `albumID` is the number the library's list has for the track's album, and nil for none.
        /// `sold` are the albums Apple's store has.
        init(
            albumID: UInt32? = 11, sold: [Int] = [11], after: Double = 15, goodFor: Double? = nil, numbersWaitedFor: Double? = nil,
            held: DispatchSemaphore? = nil
        ) throws {
            shelf = Shelf(sold.map { Shelf.album($0, "Time Out", "The Dave Brubeck Quartet") })
            let music = FakeMusic()
            music.tracksFromTheCloud = [CloudCoverTests.cloudID]
            library = FakeLibrary()
            if let held { library.hold(until: held) }
            rig = try Rig(
                music: music, pictureGoodFor: goodFor, pictureAfterFromTheCloud: after, covers: covers, upNext: upNext, search: shelf,
                libraryNumbers: library, libraryNumbersWaitedFor: numbersWaitedFor, libraryNumbersNotAskedAgainFor: 0
            )
            album = try #require(music.albums.values.first)
            library.set(.success([(101, album.tracks[0], album.artist, album.title, albumID)]))
            music.begin(album, at: 0.2, length: 300, libraryID: CloudCoverTests.cloudID)
            client = try rig.client()
            rig.serverQueue.sync { rig.server.log = { self.written.append($0) } }
        }

        func stop() {
            client.close()
            rig.stop()
        }

        /// The playing track's place and state, from here on.
        func begin(_ track: Int = 0, at position: Double, state: PlayerState = .playing, libraryID: String = CloudCoverTests.cloudID) throws {
            rig.musicQueue.sync { rig.music.begin(album, track: track, at: position, length: 300, state: state, libraryID: libraryID) }
            // The state goes on to it.
            _ = try client.request(["type": "transport", "action": "seek", "position": position])
        }

        func ref() throws -> String {
            let state = try #require(try client.request(["type": "state"])["state"] as? [String: Any])
            return try #require((state["track"] as? [String: Any])?["artwork"] as? String)
        }

        /// The picture a handset is given for the playing track, or what it is refused with.
        func picture(size: Int = 64) throws -> String {
            do {
                return try client.request(["type": "artwork", "ref": try ref(), "size": size])["data"] as? String ?? "none"
            } catch let error as RemoteError {
                return "\(error.code.rawValue)"
            }
        }

        /// How often the rig's Music was asked for a picture.
        var musicAsked: Int { rig.musicQueue.sync { rig.music.picturesAskedAt.count } }

        /// What the log has of covers by an album's number, once Music's queue is through.
        var log: [String] {
            rig.musicQueue.sync {}
            return rig.serverQueue.sync { written.filter { $0.hasPrefix("The cover of track-") } }
                .map { $0.replacingOccurrences(of: "track-[0-9]+", with: "it", options: .regularExpression) }
        }
    }

    private func isJPEG(_ data: String) -> Bool { Data(base64Encoded: data)?.starts(with: [0xFF, 0xD8]) == true }

    @Test func itComesFromAppleAtOnceAndMusicIsNotAskedForThePicture() throws {
        let stage = try Stage()
        defer { stage.stop() }
        let began = Date()
        #expect(isJPEG(try stage.picture()))
        #expect(Date().timeIntervalSince(began) < 5)
        #expect(stage.musicAsked == 0)
        // The album's number is all that went to Apple.
        #expect(stage.shelf.asked == ["albums numbered [11]"])
        #expect(stage.covers.asked == ["64|\(Shelf.cover(11))"])
        // Asked again, as a handset does, nobody is asked anything, and the log says it once.
        #expect(isJPEG(try stage.picture()))
        #expect(stage.shelf.asked.count == 1)
        #expect(stage.library.asked == 1)
        #expect(stage.log == ["The cover of it came from Apple, by the number of its album. Music was not asked for its picture."])
        // Another track of the same album needs no question either.
        stage.library.set(.success([(101, stage.album.tracks[0], "", "Time Out", 11), (102, stage.album.tracks[1], "", "Time Out", 11)]))
        try stage.begin(1, at: 0.2)
        #expect(isJPEG(try stage.picture()))
        #expect(stage.shelf.asked.count == 1)
        #expect(stage.musicAsked == 0)
    }

    /// Music is asked about such a track only while it plays, so a paused one had no picture.
    @Test func aTrackThatStandsPausedHasItToo() throws {
        let stage = try Stage()
        defer { stage.stop() }
        try stage.begin(at: 100, state: .paused)
        #expect(isJPEG(try stage.picture()))
        #expect(stage.musicAsked == 0)
    }

    enum Trouble: CaseIterable { case noNumber, notSold, noAnswer, noPicture, noList }

    @Test(arguments: Trouble.allCases)
    func whereAppleHasNoCoverForItMusicIsAskedAsBefore(_ trouble: Trouble) throws {
        // Whether Apple is asked once more depends on the request being there before Music's turn has come.
        let after = trouble == .noAnswer ? 3 : 0.6
        let stage = try Stage(albumID: trouble == .noNumber ? nil : 11, sold: trouble == .notSold ? [12] : [11], after: after)
        defer { stage.stop() }
        try stage.begin(at: 0.2)
        if trouble == .noAnswer { stage.shelf.leaveUnanswered("albums numbered [11]") }
        if trouble == .noPicture { stage.covers.fails = true }
        if trouble == .noList { stage.library.set(.failure(.noAnswer("Music answered 500 when asked for the library's tracks"))) }
        #expect(isJPEG(try stage.picture()))
        // It was asked when it is asked of such a track, and not before.
        let asked = stage.rig.musicQueue.sync { stage.rig.music.picturesAskedAt }
        if trouble == .noAnswer {
            // By the time that Music would have been asked, Apple was asked once more, and answered.
            #expect(asked.isEmpty)
            #expect(stage.shelf.asked.count == 2)
        } else {
            #expect(asked.count == 1)
            #expect(asked.first ?? 0 >= 0.6)
        }
        #expect(stage.log.first == [
            .noNumber: "The cover of it has no number to ask Apple for it by. Music is asked for its picture.",
            .notSold: "The cover of it was not named by Apple's search service, asked by the number of its album. Music is asked for its picture.",
            .noAnswer: "The cover of it was not named by Apple's search service, asked by the number of its album. Music is asked for its picture.",
            .noPicture: "The cover of it did not come from Apple's image host: it answered 503. Music is asked for its picture.",
            .noList: "The cover of it has no number to ask Apple for it by. Music is asked for its picture."
        ][trouble])
    }

    /// A large library takes Music long, and the handset's request waits in the track's first seconds.
    @Test func aNumberThatComesWhileTheRequestWaitsIsUsed() throws {
        let gate = DispatchSemaphore(value: 0)
        let stage = try Stage(after: 3, numbersWaitedFor: 0.05, held: gate)
        defer { stage.stop() }
        try stage.begin(at: 0.2)
        Thread.detachNewThread {
            // Music's list is there once the request has found no number in it, and waits.
            let end = Date() + 10
            while stage.log.isEmpty, Date() < end { Thread.sleep(forTimeInterval: 0.02) }
            gate.signal()
        }
        #expect(isJPEG(try stage.picture()))
        #expect(stage.musicAsked == 0)
        #expect(stage.library.asked == 1)
        #expect(stage.shelf.asked == ["albums numbered [11]"])
        #expect(stage.log.count == 2)
    }

    @Test func aPictureOfMusicsThatIsGoodStaysTheAnswer() throws {
        let stage = try Stage(albumID: nil, after: 0, goodFor: 600)
        defer { stage.stop() }
        try stage.begin(at: 60)
        let given = try stage.picture()
        #expect(isJPEG(given))
        #expect(stage.musicAsked == 1)
        // The number is there now, and a cover that changes in the middle of a track helps nobody.
        stage.library.set(.success([(101, stage.album.tracks[0], "", "Time Out", 11)]))
        #expect(try stage.picture() == given)
        #expect(stage.musicAsked == 1)
        #expect(stage.shelf.asked.isEmpty)
    }

    /// The listener may have given a file of their own a picture of their own, and Music gives that.
    @Test func aTrackWithItsFileAtTheMacIsAskedOfMusicAndNothingOfItGoesOut() throws {
        let stage = try Stage()
        defer { stage.stop() }
        try stage.begin(at: 60, libraryID: "00000000000000A1")
        #expect(isJPEG(try stage.picture()))
        #expect(stage.musicAsked == 1)
        #expect(stage.library.asked == 0)
        #expect(stage.shelf.asked.isEmpty)
        #expect(stage.covers.asked.isEmpty)
        #expect(stage.log.isEmpty)
    }

    @Test func twoHandsetsAtOnceAreOneQuestion() throws {
        let stage = try Stage()
        defer { stage.stop() }
        let other = try stage.rig.client()
        defer { other.close() }
        let ref = try stage.ref()
        let gate = DispatchSemaphore(value: 0), done = DispatchSemaphore(value: 0)
        stage.shelf.hold(until: gate)
        for client in [stage.client, other] {
            Thread.detachNewThread {
                if let data = try? client.request(["type": "artwork", "ref": ref, "size": 64])["data"] as? String, !data.isEmpty { done.signal() }
            }
        }
        Thread.sleep(forTimeInterval: 0.4)
        gate.signal()
        #expect(done.wait(timeout: .now() + 5) == .success)
        #expect(done.wait(timeout: .now() + 5) == .success)
        #expect(stage.shelf.asked == ["albums numbered [11]"])
        #expect(stage.musicAsked == 0)
    }

    /// Music lists some tracks nowhere. The one that plays and the ones lined up are asked for by
    /// turns, and neither is a reason to have the whole library again.
    @Test func whatMusicDoesNotListIsAskedForOnce() throws {
        let stage = try Stage(after: 0, goodFor: 0)
        defer { stage.stop() }
        stage.library.set(.success([(101, "Say It Plain", "Somebody", "Plain Spoken", 11)]))
        stage.upNext.set(.success(UpNext(lines: [
            UpNext.Line(title: "A Video", artist: "Somebody", album: "Since", duration: 200, origin: .library(database: 61, item: 105))
        ])))
        try stage.begin(at: 60)
        for _ in 0..<3 {
            #expect(isJPEG(try stage.picture()))
            _ = try stage.client.request(["type": "upNext"])
        }
        #expect(stage.library.asked == 2)
    }
}
