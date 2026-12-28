// SPDX-License-Identifier: GPL-3.0-only
import Darwin
import dnssd
import Foundation
import RemoteCore
import RemoteTestSupport
import Testing
@testable import RemotePlatform

/// A program on this Mac that listens on a port of the loopback and answers each connection once,
/// with the bytes `answer` gives for the path asked for. It writes them in pieces, `pause` apart.
///
/// It has threads of its own. Those of the global queue can all be held while the other tests run,
/// and a program on them has answered nobody for 14 seconds.
final class LoopbackProgram: @unchecked Sendable {
    let port: UInt16
    fileprivate let descriptor: Int32

    init(pause: Double = 0, answer: @escaping (String) -> [Data]) throws {
        descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let descriptor = self.descriptor
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, length) == 0 && listen(descriptor, 8) == 0 && getsockname(descriptor, $0, &length) == 0 }
        }
        try #require(bound)
        port = UInt16(bigEndian: address.sin_port)
        Thread.detachNewThread {
            while true {
                let connection = accept(descriptor, nil, nil)
                guard connection >= 0 else { return }
                Thread.detachNewThread {
                    defer { close(connection) }
                    var yes: Int32 = 1
                    setsockopt(connection, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
                    var request = Data()
                    var buffer = [UInt8](repeating: 0, count: 4_096)
                    while request.range(of: Data("\r\n\r\n".utf8)) == nil {
                        let count = read(connection, &buffer, buffer.count)
                        guard count > 0 else { return }
                        request.append(contentsOf: buffer[..<count])
                    }
                    let path = String(decoding: request, as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? ""
                    for piece in answer(path) {
                        piece.withUnsafeBytes { _ = write(connection, $0.baseAddress, $0.count) }
                        if pause > 0 { Thread.sleep(forTimeInterval: pause) }
                    }
                }
            }
        }
    }

    /// From now on nothing takes a connection at its port. The number of the socket stays taken, by a file that is nothing. Were it
    /// closed, the next socket would get it, and this program's own thread may come to `accept` only then: it would take the
    /// connections of another test's program, and give them its own answers.
    func stop() {
        let nothing = open("/dev/null", O_RDONLY | O_CLOEXEC)
        dup2(nothing, descriptor)
        close(nothing)
    }

    static func http(_ status: Int, _ body: Data, length: Int? = nil) -> Data {
        Data("HTTP/1.1 \(status) Whatever\r\nContent-Type: application/x-dmap-tagged\r\nContent-Length: \(length ?? body.count)\r\n\r\n".utf8) + body
    }
}

@Suite struct LoopbackTests {
    /// Asks the program, with time enough for a busy Mac: these tests are about what comes, and not about when.
    private func get(_ program: LoopbackProgram, _ path: String, most: Int = Loopback.mostBytes) throws -> Loopback.Answer {
        try Loopback.get(port: program.port, path: path, within: 60, most: most)
    }

    @Test func anAnswerIsReadWholeHoweverItComes() throws {
        let body = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0) })
        let whole = LoopbackProgram.http(200, body)
        let program = try LoopbackProgram(pause: 0.02) { path in
            path == "/in-pieces" ? [whole.prefix(20), whole.dropFirst(20).prefix(90_000), whole.dropFirst(90_020)] : [LoopbackProgram.http(403, Data())]
        }
        defer { program.stop() }
        #expect(try get(program, "/in-pieces") == Loopback.Answer(status: 200, body: body))
        #expect(try get(program, "/another") == Loopback.Answer(status: 403, body: Data()))
    }

    @Test func whatIsNoWholeAnswerIsAFailureAndIsNotWaitedForWithoutEnd() throws {
        let program = try LoopbackProgram(pause: 0.6) { path in
            switch path {
            case "/cut-off": [LoopbackProgram.http(200, Data("half".utf8), length: 8)]
            case "/no-http": [Data("SSH-2.0-Something\r\n\r\n".utf8)]
            case "/too-long": [LoopbackProgram.http(200, Data(), length: 1 << 30)]
            case "/no-length": [Data("HTTP/1.1 200 OK\r\n\r\nall of it".utf8)]
            default: Self.inTwoPieces
            }
        }
        defer { program.stop() }
        #expect(throws: Loopback.Failure.noAnswer) { try get(program, "/cut-off") }
        #expect(throws: Loopback.Failure.unreadable) { try get(program, "/no-http") }
        #expect(throws: Loopback.Failure.unreadable) { try get(program, "/too-long") }
        // With no length given, the answer ends with the connection.
        #expect(try get(program, "/no-length").body == Data("all of it".utf8))
        #expect(try get(program, "/slow").body == Data("ok".utf8))
        program.stop()
        #expect(throws: Loopback.Failure.noConnection) { try get(program, "/slow") }
    }

    /// Else its thread could take the connections of the program that has the number next.
    @Test func aProgramThatWasStoppedKeepsItsNumberFromTheNextSocket() throws {
        let program = try LoopbackProgram { _ in [] }
        program.stop()
        // The file under it is the one that takes nothing in and gives nothing out.
        var file = stat()
        #expect(fstat(program.descriptor, &file) == 0 && file.st_mode & S_IFMT == S_IFCHR)
        #expect(throws: Loopback.Failure.noConnection) { try get(program, "/any") }
        // Once more does no harm, and takes nothing from anybody.
        program.stop()
        #expect(fstat(program.descriptor, &file) == 0 && file.st_mode & S_IFMT == S_IFCHR)
    }

    private static let inTwoPieces = [Data("HTTP/1.1 200 OK\r\n".utf8), Data("Content-Length: 2\r\n\r\nok".utf8)]

    @Test func anAnswerIsWaitedForAsLongAsWasSaidAndNoLonger() throws {
        // The second piece comes a minute after the first.
        let program = try LoopbackProgram(pause: 60) { _ in Self.inTwoPieces }
        defer { program.stop() }
        let began = ProcessInfo.processInfo.systemUptime
        #expect(throws: Loopback.Failure.noAnswer) { try Loopback.get(port: program.port, path: "/any", within: 0.2) }
        let took = ProcessInfo.processInfo.systemUptime - began
        #expect(took >= 0.2 && took < 30)
    }

    /// The answer with a library's tracks is long, and Music gives it in one piece.
    @Test func aLongAnswerIsReadForTheLibrarysTracksAlone() throws {
        let size = Loopback.mostBytes + 1_000_000
        let long = LoopbackProgram.http(200, Data(count: size))
        let program = try LoopbackProgram { _ in [long] }
        defer { program.stop() }
        #expect(throws: Loopback.Failure.unreadable) { try get(program, "/any") }
        #expect(try get(program, "/any", most: size).body.count == size)
        #expect(throws: Loopback.Failure.unreadable) { try get(program, "/any", most: size - 1) }
        #expect(MusicsRemoteService.bounds(of: "/ctrl-int/1/playqueue-contents?span=50") == (3, Loopback.mostBytes))
        #expect(MusicsRemoteService.bounds(of: "/databases/61/items?type=music") == (30, MusicsRemoteService.mostOfALibrary))
        #expect(try MusicsRemoteService.ask(port: program.port, path: "/databases/61/items?type=music").body.count == size)
    }

    @Test func theKernelSaysWhichPortsAProcessListensOn() throws {
        let program = try LoopbackProgram { _ in [] }
        defer { program.stop() }
        #expect(Loopback.portsListenedOn(by: getpid()).contains(program.port))
        // A process that is not there, and one of another account.
        #expect(Loopback.portsListenedOn(by: 0x7FFF_FFF0).isEmpty)
        #expect(Loopback.portsListenedOn(by: 1).isEmpty)
    }
}

@Suite struct MusicsRemoteServiceTests {
    static let key = MusicRemoteKey(pairingGuid: "00000000DECAFBAD")!

    /// The helper's end of the service, against a stand-in for Music's.
    final class Ends {
        let music = FakeRemoteService()
        var process: pid_t? = 400
        var key: MusicRemoteKey? = MusicsRemoteServiceTests.key
        /// The ports Music listens on, and the one of them its service is at.
        var ports: [UInt16] = [5_000, 49_202]
        var place: UInt16 = 49_202
        var silent = false
        private(set) var asked: [UInt16] = []
        lazy var service = MusicsRemoteService(ways: .init(
            process: { [unowned self] in self.process }, key: { [unowned self] in self.key }, ports: { [unowned self] _ in self.ports },
            get: { [unowned self] port, path in
                self.asked.append(port)
                if self.silent { throw Loopback.Failure.noAnswer }
                guard port == self.place else { return Loopback.Answer(status: 404, body: Data("Not Found".utf8)) }
                let (status, body) = self.music.answer(path)
                return Loopback.Answer(status: status, body: body)
            }
        ))

        init() {
            music.set { $0.knows = ["0x00000000DECAFBAD"] }
        }

        func failure() -> UpNextFailure? {
            do {
                _ = try service.upNext()
                return nil
            } catch {
                return error as? UpNextFailure
            }
        }
    }

    @Test func theServiceIsFoundOnceAndOneSessionServesEveryAsking() throws {
        let ends = Ends()
        ends.music.set {
            $0.parts = [("curr", 0, 1), ("manu", 1, 1)]
            $0.tracks.append((1, "So What", "Miles Davis", "Kind of Blue"))
        }
        #expect(try ends.service.upNext().lines.map(\.title) == ["So What"])
        #expect(ends.music.paths == [
            "/server-info", "/login?pairing-guid=0x00000000DECAFBAD", "/ctrl-int/1/playqueue-contents?span=50&session-id=1000"
        ])
        _ = try ends.service.upNext()
        #expect(ends.music.paths.count == 4)
        #expect(ends.music.paths.last == "/ctrl-int/1/playqueue-contents?span=50&session-id=1000")
    }

    @Test func theNumbersOfTheLibrarysAlbumsComeInTheSameSession() throws {
        let ends = Ends()
        ends.music.set { $0.library = [(101, "Say It Plain", "The Tin Lanterns", "Plain Spoken", 11), (103, "A Recording", "Somebody", "At Home", nil)] }
        let numbers = try ends.service.libraryNumbers()
        #expect((numbers.database, numbers.tracks, numbers.numbered) == (61, 2, 1))
        #expect(numbers.albumID(of: UpNext.Line(title: "Say It Plain", origin: .library(database: 61, item: 101))) == 11)
        #expect(ends.music.paths == [
            "/server-info", "/login?pairing-guid=0x00000000DECAFBAD", "/databases?session-id=1000",
            "/databases/61/items?type=music&meta=dmap.itemid,dmap.itemname,daap.songartist,daap.songalbum,com.apple.itunes.itms-playlistid&session-id=1000"
        ])
        // A session that ended is opened again for it as for the list.
        ends.music.endSessions()
        #expect(try ends.service.libraryNumbers() == numbers)

        func failure() -> UpNextFailure? {
            do {
                _ = try ends.service.libraryNumbers()
                return nil
            } catch {
                return error as? UpNextFailure
            }
        }
        ends.music.set { $0.libraryAnswersWith = (500, Data()) }
        #expect(failure() == .noAnswer("Music answered 500 when asked for the library's tracks"))
        ends.music.set { $0.libraryAnswersWith = (200, Data("Not Found".utf8)) }
        #expect(failure() == .noAnswer("Music's answer of 9 bytes could not be read"))
        ends.music.set { $0.knows = [] }
        ends.music.endSessions()
        #expect(failure() == .notPaired)
        ends.process = nil
        #expect(failure() == .musicNotOpen)
    }

    /// A large library can take Music long, and what Music has lined up is asked for meanwhile.
    @Test func anotherQuestionIsAnsweredWhileTheLibrarysIsUnderWayAndInTheSameSession() throws {
        let music = FakeRemoteService()
        music.set {
            $0.knows = ["0x00000000DECAFBAD"]
            $0.library = [(101, "Say It Plain", "The Tin Lanterns", "Plain Spoken", 11)]
        }
        let isAsked = DispatchSemaphore(value: 0), mayAnswer = DispatchSemaphore(value: 0), hasEnded = DispatchSemaphore(value: 0)
        let service = MusicsRemoteService(ways: .init(process: { 400 }, key: { Self.key }, ports: { _ in [49_202] }, get: { _, path in
            if path.hasPrefix("/databases/") {
                isAsked.signal()
                _ = mayAnswer.wait(timeout: .now() + 10)
            }
            let (status, body) = music.answer(path)
            return Loopback.Answer(status: status, body: body)
        }))
        nonisolated(unsafe) var numbered: Int?
        Thread.detachNewThread {
            numbered = try? service.libraryNumbers().numbered
            hasEnded.signal()
        }
        #expect(isAsked.wait(timeout: .now() + 10) == .success)
        #expect(try service.upNext().lines.isEmpty)
        mayAnswer.signal()
        #expect(hasEnded.wait(timeout: .now() + 10) == .success)
        #expect(numbered == 1)
        #expect(music.paths.filter { $0.hasPrefix("/login") }.count == 1)
    }

    /// Music has one session for each of its remotes, so a login too many would end the other question's.
    @Test func aSessionThatOneQuestionOpenedAgainServesTheOtherAsWell() throws {
        let music = FakeRemoteService()
        music.set {
            $0.knows = ["0x00000000DECAFBAD"]
            $0.library = [(101, "Say It Plain", "The Tin Lanterns", "Plain Spoken", 11)]
        }
        let isAnswered = DispatchSemaphore(value: 0), mayArrive = DispatchSemaphore(value: 0), hasEnded = DispatchSemaphore(value: 0)
        // Used by the library's question alone.
        nonisolated(unsafe) var isFirst = true
        let service = MusicsRemoteService(ways: .init(process: { 400 }, key: { Self.key }, ports: { _ in [49_202] }, get: { _, path in
            let (status, body) = music.answer(path)
            if path.hasPrefix("/databases"), isFirst {
                isFirst = false
                isAnswered.signal()
                _ = mayArrive.wait(timeout: .now() + 10)
            }
            return Loopback.Answer(status: status, body: body)
        }))
        _ = try service.upNext()
        music.endSessions()
        nonisolated(unsafe) var numbered: Int?
        Thread.detachNewThread {
            numbered = try? service.libraryNumbers().numbered
            hasEnded.signal()
        }
        // The library's question was refused for want of a session, and does not know it yet.
        #expect(isAnswered.wait(timeout: .now() + 10) == .success)
        #expect(try service.upNext().lines.isEmpty)
        mayArrive.signal()
        #expect(hasEnded.wait(timeout: .now() + 10) == .success)
        #expect(numbered == 1)
        #expect(music.paths.filter { $0.hasPrefix("/login") }.count == 2)
    }

    @Test func aSessionThatHasEndedIsOpenedAgainAndSoIsOneOfAMusicThatWasOpenedAgain() throws {
        let ends = Ends()
        _ = try ends.service.upNext()
        ends.music.endSessions()
        _ = try ends.service.upNext()
        #expect(ends.music.paths.suffix(3) == [
            "/ctrl-int/1/playqueue-contents?span=50&session-id=1000", "/login?pairing-guid=0x00000000DECAFBAD",
            "/ctrl-int/1/playqueue-contents?span=50&session-id=1001"
        ])
        // Quit and opened again, Music is another process, at another port.
        ends.process = nil
        #expect(ends.failure() == .musicNotOpen)
        ends.process = 512
        ends.ports = [50_100]
        ends.place = 50_100
        let before = ends.music.paths.count
        _ = try ends.service.upNext()
        #expect(ends.music.paths.dropFirst(before).map { $0.prefix(7) } == ["/server", "/login?", "/ctrl-i"])
        #expect(ends.asked.suffix(3) == [50_100, 50_100, 50_100])
    }

    /// What is at the port can go while Music stays open.
    @Test func aServiceThatIsGoneFromItsPortIsLookedForAgain() throws {
        let ends = Ends()
        _ = try ends.service.upNext()
        ends.silent = true
        #expect(ends.failure() == .noAnswer("Music's Remote service did not answer"))
        ends.silent = false
        ends.ports = [50_100]
        ends.place = 50_100
        _ = try ends.service.upNext()
        #expect(ends.asked.suffix(3) == [50_100, 50_100, 50_100])
    }

    @Test func aMusicThatDoesNotKnowTheHelperIsNotPairedAndIsAskedNoMore() {
        let ends = Ends()
        ends.music.set { $0.knows = [] }
        #expect(ends.failure() == .notPaired)
        #expect(ends.music.paths == ["/server-info", "/login?pairing-guid=0x00000000DECAFBAD"])
        // With no key kept, Music is not asked at all.
        ends.key = nil
        #expect(ends.failure() == .notPaired)
        #expect(ends.music.paths.count == 2)
        // Paired since, with nothing started again.
        ends.key = Self.key
        ends.music.set { $0.knows = ["0x00000000DECAFBAD"] }
        #expect(ends.failure() == nil)
    }

    @Test func whatMusicDoesNotAnswerIsSaidAndTheNextAskingBeginsAfresh() {
        let ends = Ends()
        ends.music.set { $0.answersWith = (404, Data()) }
        #expect(ends.failure() == .noAnswer("Music answered 404 when asked for its queue"))
        ends.music.set { $0.answersWith = (200, Data("something else".utf8)) }
        #expect(ends.failure() == .noAnswer("Music's answer of 14 bytes could not be read"))
        // One that refuses a session it has just opened is asked twice, and no more.
        ends.music.set { $0.answersWith = (403, Data()) }
        let before = ends.music.paths.count
        #expect(ends.failure() == .noAnswer("Music opened a session and did not answer in it"))
        #expect(ends.music.paths.count - before == 3)
        ends.music.set { $0.answersWith = nil }
        ends.silent = true
        #expect(ends.failure() == .noAnswer("Music's Remote service did not answer"))
        ends.silent = false
        #expect(ends.failure() == nil)
        ends.ports = []
        ends.process = 401
        #expect(ends.failure() == .noAnswer("Music's Remote service was not found at any port Music listens on"))
    }

    /// The track the stand-in plays, as Music's scripting has it, unless other words are given.
    private func playing(_ title: String = "Blue Rondo À la Turk", on album: String = "Time Out") -> TrackInfo {
        TrackInfo(title: title, artist: "The Dave Brubeck Quartet", album: album, duration: 404, databaseID: 1_000)
    }

    @Test func thePictureIsGivenForTheTrackMusicNamesBeforeItAndAfterIt() throws {
        let ends = Ends()
        ends.music.set { $0.picture = Rig.png }
        #expect(try ends.service.playingPicture(of: playing()) == .picture(Rig.png))
        #expect(ends.music.paths == [
            "/server-info", "/login?pairing-guid=0x00000000DECAFBAD", "/ctrl-int/1/playstatusupdate?revision-number=0&session-id=1000",
            "/ctrl-int/1/nowplayingartwork?mw=1200&mh=1200&session-id=1000", "/ctrl-int/1/playstatusupdate?revision-number=0&session-id=1000"
        ])
        // The words are held to each other as everywhere, and an album that one side does not have is
        // no other album.
        #expect(try ends.service.playingPicture(of: playing("blue rondo a la turk", on: "TIME OUT")) == .picture(Rig.png))
        #expect(try ends.service.playingPicture(of: playing(on: "")) == .picture(Rig.png))
        // For another track Music is not asked for a picture: by its title, by its album, or with none.
        let asked = { ends.music.paths.filter { $0.contains("nowplayingartwork") }.count }
        let before = asked()
        #expect(try ends.service.playingPicture(of: playing("Take Five")) == .otherTrack)
        #expect(try ends.service.playingPicture(of: playing(on: "Time Further Out")) == .otherTrack)
        #expect(try ends.service.playingPicture(of: playing("")) == .otherTrack)
        ends.music.set { $0.tracks = [] }
        #expect(try ends.service.playingPicture(of: playing()) == .otherTrack)
        #expect(asked() == before)
    }

    @Test func aPictureIsNotGivenWhereMusicWentOnAsItWasAsked() throws {
        let ends = Ends()
        ends.music.set {
            $0.picture = Rig.png
            $0.goesOnTo = (0, "Strange Meadow Lark", "The Dave Brubeck Quartet", "Time Out")
        }
        #expect(try ends.service.playingPicture(of: playing()) == .otherTrack)
        #expect(try ends.service.playingPicture(of: playing("Strange Meadow Lark")) == .picture(Rig.png))
    }

    @Test func aTrackWithNoPictureAndAServiceThatDoesNotSayAreToldApart() throws {
        let ends = Ends()
        #expect(try ends.service.playingPicture(of: playing()) == .none)
        ends.music.set { $0.picture = Data() }
        #expect(try ends.service.playingPicture(of: playing()) == .none)
        // A session that ended is opened again, as for the list, and by the same way in.
        ends.music.set { $0.picture = Rig.png }
        ends.music.endSessions()
        #expect(try ends.service.playingPicture(of: playing()) == .picture(Rig.png))
        #expect(throws: UpNextFailure.noAnswer("Music answered 500 when asked what it plays")) {
            ends.music.set { $0.playsAnswersWith = (500, Data()) }
            _ = try ends.service.playingPicture(of: playing())
        }
        #expect(throws: UpNextFailure.noAnswer("Music's answer of 14 bytes could not be read")) {
            ends.music.set { $0.playsAnswersWith = (200, Data("something else".utf8)) }
            _ = try ends.service.playingPicture(of: playing())
        }
        ends.key = nil
        #expect(throws: UpNextFailure.notPaired) { try ends.service.playingPicture(of: playing()) }
        ends.process = nil
        #expect(throws: UpNextFailure.musicNotOpen) { try ends.service.playingPicture(of: playing()) }
    }

    @Test func aTrackFurtherOnIsAskedForByHowManyPlacesOnItIs() throws {
        let ends = Ends()
        ends.music.set {
            $0.tracks += [(1, "So What", "Miles Davis", "Kind of Blue"), (2, "Naima", "John Coltrane", "Giant Steps"), (3, "Spain", "Chick Corea", "Light as a Feather")]
        }
        #expect(ends.service.canPlayFurtherOn())
        #expect(try ends.service.play(furtherOnBy: 2))
        #expect(ends.music.paths == [
            "/server-info", "/login?pairing-guid=0x00000000DECAFBAD", "/ctrl-int/1/playstatusupdate?revision-number=0&session-id=1000",
            "/ctrl-int/1/playqueue-edit?command=playnow&index=2&session-id=1000"
        ])
        #expect(try ends.service.playingPicture(of: playing("Naima", on: "Giant Steps")) == .none)
        // A session that ended is opened again, and Music is told once in the new one.
        ends.music.endSessions()
        #expect(try ends.service.play(furtherOnBy: 1))
        #expect(ends.music.paths.suffix(3) == [
            "/ctrl-int/1/playqueue-edit?command=playnow&index=1&session-id=1000", "/login?pairing-guid=0x00000000DECAFBAD",
            "/ctrl-int/1/playqueue-edit?command=playnow&index=1&session-id=1001"
        ])
        #expect(try ends.service.playingPicture(of: playing("Spain", on: "Light as a Feather")) == .none)
    }

    @Test func aServiceThatDoesNotGoOnAndOneThatDoesNotSayAreToldApart() throws {
        let ends = Ends()
        // It says that it does not do it, and nothing has changed.
        for status in [400, 404, 500] {
            ends.music.set { $0.refusesToGoOnWith = status }
            #expect(try !ends.service.play(furtherOnBy: 1))
        }
        ends.music.set { $0.refusesToGoOnWith = nil }
        // It says nothing, and may have done it.
        ends.silent = true
        #expect(throws: UpNextFailure.noAnswer("Music's Remote service did not answer")) { try ends.service.play(furtherOnBy: 1) }
        #expect(!ends.service.canPlayFurtherOn())
        ends.silent = false
        #expect(ends.service.canPlayFurtherOn())
        // It answers and does not say what it plays, does not know the helper, or is not there.
        ends.music.set { $0.playsAnswersWith = (500, Data()) }
        #expect(!ends.service.canPlayFurtherOn())
        ends.music.set {
            $0.playsAnswersWith = nil
            $0.knows = []
        }
        ends.music.endSessions()
        #expect(!ends.service.canPlayFurtherOn())
        #expect(throws: UpNextFailure.notPaired) { try ends.service.play(furtherOnBy: 1) }
        ends.process = nil
        #expect(!ends.service.canPlayFurtherOn())
        #expect(throws: UpNextFailure.musicNotOpen) { try ends.service.play(furtherOnBy: 1) }
    }

    @Test func theKeyIsSixteenDigitsAndIsKeptWhereOnlyThisAccountReadsIt() throws {
        #expect(MusicRemoteKey(pairingGuid: "00000000decafbad")?.pairingGuid == "00000000DECAFBAD")
        for text in ["", "0000000000000000", "0x000000DECAFBAD", "00000000DECAFBA", "00000000DECAFBAD0", "00000000DECAFBAG"] {
            #expect(MusicRemoteKey(pairingGuid: text) == nil)
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ratecue-remote-key-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("music-remote.json")
        #expect(MusicRemoteKey.read(from: url) == nil)
        try Self.key.write(to: url)
        #expect(MusicRemoteKey.read(from: url) == Self.key)
        #expect(try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int == 0o600)
        // The form a trial wrote it in by hand, and a file that holds no key.
        try Data(#"{"pairingGuid": "00000000decafbad"}"#.utf8).write(to: url)
        #expect(MusicRemoteKey.read(from: url) == Self.key)
        try Data(#"{"pairingGuid": "../../etc"}"#.utf8).write(to: url)
        #expect(MusicRemoteKey.read(from: url) == nil)
    }

    @Test func theWholeWayWorksOverThisMacsLoopback() throws {
        let music = FakeRemoteService()
        music.set {
            $0.knows = ["0x00000000DECAFBAD"]
            $0.parts = [("curr", 0, 1), ("main", 1, 1)]
            $0.tracks.append((1, "Strange Meadow Lark", "The Dave Brubeck Quartet", "Time Out"))
        }
        let program = try LoopbackProgram { path in
            let (status, body) = music.answer(path)
            return [LoopbackProgram.http(status, body)]
        }
        defer { program.stop() }
        // This process stands in for Music's: the kernel names its ports, and one of them is the service's.
        let service = MusicsRemoteService(ways: .init(
            process: { getpid() }, key: { Self.key }, ports: { Loopback.portsListenedOn(by: $0).filter { $0 == program.port } }
        ))
        #expect(try service.upNext().lines == [
            UpNext.Line(title: "Strange Meadow Lark", artist: "The Dave Brubeck Quartet", album: "Time Out", duration: 324.5, origin: .catalog)
        ])
        // A picture as large as a PNG of 1200 by 1200 pixels can be comes whole.
        let large = Data(repeating: 0x5A, count: 5_800_000)
        music.set { $0.picture = large }
        #expect(try service.playingPicture(of: playing()) == .picture(large))
        // And so do the tracks of the library.
        music.set { $0.library = (1...3_000).map { (Int32($0), "Track \($0)", "The Tin Lanterns", "Volume \($0 / 10)", UInt32(1_000_000 + $0 / 10)) } }
        let numbers = try service.libraryNumbers()
        #expect((numbers.tracks, numbers.numbered) == (3_000, 3_000))
        #expect(numbers.albumID(of: UpNext.Line(title: "Track 1237", origin: .library(database: 61, item: 1_237))) == 1_000_123)
    }
}

@Suite struct MusicRemotePairingTests {
    /// How a pairing ended, waited for from the test's thread.
    final class Outcome: @unchecked Sendable {
        private let lock = NSLock()
        private var told: [Bool] = []

        func took(_ added: Bool) {
            lock.lock()
            told.append(added)
            lock.unlock()
        }

        var all: [Bool] {
            lock.lock()
            defer { lock.unlock() }
            return told
        }

        /// What it ended with, once it did. Nil when it goes on for `seconds`.
        func end(within seconds: Double = 60) -> Bool? {
            let until = ProcessInfo.processInfo.systemUptime + seconds
            while all.isEmpty, ProcessInfo.processInfo.systemUptime < until { Thread.sleep(forTimeInterval: 0.01) }
            return all.first
        }
    }

    struct NotKept: Error {}

    /// Asks as Music does once somebody has typed `digits` for the remote it found.
    private func ask(_ pairing: MusicRemotePairing, at port: UInt16, digits: String) throws -> Loopback.Answer {
        try Self.ask(sign: pairing.sign, at: port, digits: digits)
    }

    /// With time enough for a busy Mac: these tests are about what is answered, and not about when.
    private static func ask(sign: String, at port: UInt16, digits: String) throws -> Loopback.Answer {
        try Loopback.get(port: port, path: "/pair?pairingcode=\(MusicRemotePairing.mark(sign: sign, digits: digits))&servicename=0123456789ABCDEF", within: 60)
    }

    private func another(than digits: String) -> String { digits == "0000" ? "0001" : "0000" }

    /// Whether it still listens. It is asked something else than Music's question, which does not hold it. An answer that is late, or
    /// that does not come, says nothing here: only where nothing takes the connection is it gone.
    private func isThere(_ port: UInt16) -> Bool {
        do { _ = try Loopback.get(port: port, path: "/") } catch { return error as? Loopback.Failure != .noConnection }
        return true
    }

    /// True once it listens no more, for which it has ten seconds.
    private func goes(_ port: UInt16) -> Bool {
        let until = ProcessInfo.processInfo.systemUptime + 10
        while isThere(port) {
            guard ProcessInfo.processInfo.systemUptime < until else { return false }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return true
    }

    /// A pairing at a Mac whose keyboard nobody has touched and whose Music shows no alert. Whoever
    /// runs the tests may be typing.
    private func made(keep: @escaping (MusicRemoteKey) throws -> Void = { _ in }) throws -> MusicRemotePairing {
        let pairing = try MusicRemotePairing(keep: keep)
        pairing.secondsSincePress = { 3_600 }
        pairing.musicShowsAnAlert = { false }
        return pairing
    }

    @Test func theMarkIsMadeAsMusicMakesIt() {
        // The example known in public: this sign, and 1234 typed.
        #expect(MusicRemotePairing.mark(sign: "0000000000000001", digits: "1234") == "690E6FF61E0D7C747654A42AED17047D")
    }

    @Test func theRightPasscodeGivesMusicTheKeyThatWasKeptAndAWrongOneDoesNot() throws {
        var kept: [MusicRemoteKey] = []
        let outcome = Outcome()
        let pairing = try made(keep: { kept.append($0) })
        #expect(pairing.passcode.count == 4 && Int(pairing.passcode) != nil)
        let port = try pairing.open(as: nil, ended: outcome.took)
        defer { pairing.close() }
        #expect(try ask(pairing, at: port, digits: another(than: pairing.passcode)).status == 404)
        #expect(try Loopback.get(port: port, path: "/something-else", within: 60).status == 404)
        #expect(outcome.end(within: 0.1) == nil)
        #expect(kept.isEmpty)

        let answer = try ask(pairing, at: port, digits: pairing.passcode)
        #expect(answer.status == 200)
        let given = try #require(DMAP.items(in: answer.body)?["cmpa"]?.items)
        #expect(given["cmpg"]?.body.map { String(format: "%02X", $0) }.joined() == pairing.key.pairingGuid)
        #expect(given["cmnm"]?.text == "RateCue Remote")
        #expect(outcome.end() == true)
        #expect(kept == [pairing.key])
        // It is over, and gives the key to nobody else.
        #expect(try ask(pairing, at: port, digits: pairing.passcode).status == 404)
        #expect(outcome.all == [true])
    }

    @Test func fiveWrongPasscodesEndIt() throws {
        var kept = 0
        let outcome = Outcome()
        let pairing = try made(keep: { _ in kept += 1 })
        let port = try pairing.open(as: nil, ended: outcome.took)
        defer { pairing.close() }
        for _ in 0..<MusicRemotePairing.mostTries { #expect(try ask(pairing, at: port, digits: another(than: pairing.passcode)).status == 404) }
        #expect(outcome.end() == false)
        // The right one comes too late.
        #expect(try ask(pairing, at: port, digits: pairing.passcode).status == 404)
        #expect(kept == 0)
        #expect(outcome.all == [false])
    }

    @Test func aKeyThatCannotBeKeptIsNotGivenToMusic() throws {
        let outcome = Outcome()
        let pairing = try made(keep: { _ in throw NotKept() })
        let port = try pairing.open(as: nil, ended: outcome.took)
        defer { pairing.close() }
        #expect(try ask(pairing, at: port, digits: pairing.passcode).status == 404)
        #expect(outcome.end() == false)
    }

    /// Music crashes when a remote goes while the key of the fourth digit is still down, and that is
    /// when it asks. So one that Music has just asked stays a while longer, and gives nothing any more.
    @Test func oneThatMusicHasJustAskedStaysForAWhileAfterItWasTakenBack() throws {
        let outcome = Outcome()
        var pairing: MusicRemotePairing? = try made()
        pairing?.leaving.afterAQuestion = 1.5
        let passcode = try #require(pairing?.passcode), sign = try #require(pairing?.sign)
        let port = try #require(try pairing?.open(as: nil, ended: outcome.took))
        func ask(_ digits: String) throws -> Loopback.Answer { try Self.ask(sign: sign, at: port, digits: digits) }
        #expect(try ask(another(than: passcode)).status == 404)
        // Nobody else keeps it, as in the helper.
        pairing?.close()
        pairing = nil
        #expect(try ask(passcode).status == 404)
        #expect(goes(port))
        #expect(throws: Loopback.Failure.self) { try ask(passcode) }
        #expect(outcome.all.isEmpty)
    }

    /// What there is at the Mac, which a test changes while the pairing looks at it.
    private final class AtTheMac<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value

        init(_ value: Value) { self.value = value }

        var now: Value {
            get { lock.lock(); defer { lock.unlock() }; return value }
            set { lock.lock(); value = newValue; lock.unlock() }
        }
    }

    /// A key or a mouse button that is held down at the Mac may be held down in Music.
    @Test func oneThatIsToGoWaitsForTheKeyboardAndTheMouseAndNotForEver() throws {
        let sincePress = AtTheMac(0.0)
        let pairing = try made()
        pairing.leaving = .init(afterAQuestion: 0, afterAPress: 0.2, within: 60)
        pairing.secondsSincePress = { sincePress.now }
        let port = try pairing.open(as: nil, ended: { _ in })
        pairing.close()
        Thread.sleep(forTimeInterval: 0.6)
        #expect(isThere(port))
        sincePress.now = 1
        #expect(goes(port))

        // Somebody who goes on writing does not hold it up for good.
        sincePress.now = 0
        let other = try made()
        other.leaving = .init(afterAQuestion: 0, afterAPress: 0.2, within: 0.5)
        other.secondsSincePress = { sincePress.now }
        let place = try other.open(as: nil, ended: { _ in })
        other.close()
        #expect(isThere(place))
        #expect(goes(place))
    }

    /// Music lists a remote for each announcement. So one that is opened again while the last one is
    /// still announced is the same, and the digits shown last are the ones that count.
    @Test func openedAgainWhileItStillStandsItIsTheSameOneWithOtherDigits() throws {
        var kept = 0
        let first = Outcome(), second = Outcome(), third = Outcome()
        let pairing = try made(keep: { _ in kept += 1 })
        pairing.leaving = .init(afterAQuestion: 0.4, afterAPress: 0, within: 60)
        let port = try pairing.open(as: nil, ended: first.took)
        let digits = pairing.passcode
        for _ in 0..<MusicRemotePairing.mostTries { #expect(try ask(pairing, at: port, digits: another(than: digits)).status == 404) }
        #expect(first.end() == false)
        pairing.close()
        #expect(try pairing.open(as: nil, ended: second.took) == port)
        // It was to go by now, and stands because it was opened again.
        Thread.sleep(forTimeInterval: 1)
        #expect(isThere(port))
        #expect(pairing.passcode != digits)
        #expect(try ask(pairing, at: port, digits: digits).status == 404)
        #expect(try ask(pairing, at: port, digits: pairing.passcode).status == 200)
        #expect(second.end() == true)
        #expect(kept == 1)

        // Once it is gone it can be opened too, and is another one for Music.
        pairing.close()
        #expect(goes(port))
        let place = try pairing.open(as: nil, ended: third.took)
        defer { pairing.close() }
        #expect(try ask(pairing, at: place, digits: pairing.passcode).status == 200)
        #expect(third.end() == true)
        #expect(first.all == [false])
        #expect(second.all == [true])
    }

    /// A Music that stands in an alert of its own crashes when a remote goes, however long it stands.
    @Test func oneThatIsToGoWaitsForAsLongAsMusicShowsAnAlert() throws {
        let alert = AtTheMac(true)
        let pairing = try made()
        pairing.leaving = .init(afterAQuestion: 0, afterAPress: 0.1, within: 0)
        pairing.musicShowsAnAlert = { alert.now }
        let port = try pairing.open(as: nil, ended: { _ in })
        pairing.close()
        Thread.sleep(forTimeInterval: 0.6)
        #expect(isThere(port))
        alert.now = false
        #expect(goes(port))
    }

    @Test func oneThatWasTakenBackListensNoMoreAndTellsNobody() throws {
        let outcome = Outcome()
        let pairing = try made()
        let port = try pairing.open(as: nil, ended: outcome.took)
        pairing.close()
        #expect(outcome.end(within: 0.2) == nil)
        #expect(throws: Loopback.Failure.self) { try ask(pairing, at: port, digits: pairing.passcode) }
        #expect(outcome.all.isEmpty)
    }

    /// The announcement itself, as a kind that Music does not look for. macOS may ask whether whatever
    /// runs the tests may find devices on the network, so it is run by hand:
    /// `RATECUE_REMOTE_TRY_BONJOUR=1 swift test --filter theAnnouncementIsFoundOnThisMacAlone`
    @Test(.enabled(if: ProcessInfo.processInfo.environment["RATECUE_REMOTE_TRY_BONJOUR"] == "1"))
    func theAnnouncementIsFoundOnThisMacAlone() throws {
        final class Found {
            let came = DispatchSemaphore(value: 0)
            var names: [String] = []
            var interfaces: Set<UInt32> = []
        }
        let kind = "_rcr-test._tcp"
        let found = Found()
        let queue = DispatchQueue(label: "test.browse")
        var browser: DNSServiceRef?
        let error = DNSServiceBrowse(&browser, 0, 0, kind, nil, { _, _, interface, error, name, _, _, context in
            guard error == kDNSServiceErr_NoError, let name, let context else { return }
            let found = Unmanaged<Found>.fromOpaque(context).takeUnretainedValue()
            found.names.append(String(cString: name))
            found.interfaces.insert(interface)
            found.came.signal()
        }, Unmanaged.passUnretained(found).toOpaque())
        try #require(error == kDNSServiceErr_NoError)
        let looking = try #require(browser)
        DNSServiceSetDispatchQueue(looking, queue)
        defer { queue.sync { DNSServiceRefDeallocate(looking) } }

        let pairing = try made()
        try pairing.open(as: kind, ended: { _ in })
        defer { pairing.close() }
        #expect(found.came.wait(timeout: .now() + 5) == .success)
        Thread.sleep(forTimeInterval: 1)
        queue.sync {
            #expect(found.names == [String((pairing.sign + pairing.sign + pairing.sign).prefix(40))])
            #expect(found.interfaces == [kDNSServiceInterfaceIndexLocalOnly])
        }
    }

    @Test func theAnnouncementHasTheNameAndTheSignAndNotThePasscode() throws {
        let record = MusicRemotePairing.record(sign: "0123456789ABCDEF", name: "RateCue Remote")
        var fields: [String] = []
        var rest = record
        while let length = rest.first {
            fields.append(String(decoding: rest.dropFirst().prefix(Int(length)), as: UTF8.self))
            rest = rest.dropFirst(1 + Int(length))
        }
        #expect(fields == ["DvNm=RateCue Remote", "RemV=10000", "DvTy=iPod", "RemN=Remote", "txtvers=1", "Pair=0123456789ABCDEF"])
        // Two pairings have nothing in common.
        let (one, other) = (try MusicRemotePairing(), try MusicRemotePairing())
        #expect(one.key != other.key)
        #expect(one.sign != other.sign)
        #expect(one.sign != one.key.pairingGuid)
    }
}

/// A stand-in for what reads Music's list, which gives what a test says.
final class FakeUpNext: UpNextReading, @unchecked Sendable {
    private let lock = NSLock()
    private var gives: Result<UpNext, UpNextFailure>
    private var askings = 0

    init(_ gives: Result<UpNext, UpNextFailure> = .success(UpNext(lines: []))) { self.gives = gives }

    func set(_ new: Result<UpNext, UpNextFailure>) {
        lock.lock()
        gives = new
        lock.unlock()
    }

    var asked: Int {
        lock.lock()
        defer { lock.unlock() }
        return askings
    }

    func upNext() throws -> UpNext {
        lock.lock()
        defer { lock.unlock() }
        askings += 1
        return try gives.get()
    }
}

/// Music's Remote service as a helper has it for the list and for going straight to a track, in one
/// object that is to be asked for one thing at a time. The list takes it a while.
final class OneAtATime: UpNextReading, LinedUpPlaying, @unchecked Sendable {
    private let music: FakeMusic
    private let lock = NSLock()
    private var inside = 0
    private var together = false

    init(_ music: FakeMusic) { self.music = music }

    /// Whether it is being asked for something now.
    var isBusy: Bool {
        lock.lock()
        defer { lock.unlock() }
        return inside > 0
    }

    /// Whether it was ever asked for a second thing before it was done with the first.
    var wasAskedForTwoAtOnce: Bool {
        lock.lock()
        defer { lock.unlock() }
        return together
    }

    private func alone<Value>(_ body: () throws -> Value) rethrows -> Value {
        lock.lock()
        inside += 1
        if inside > 1 { together = true }
        lock.unlock()
        defer {
            lock.lock()
            inside -= 1
            lock.unlock()
        }
        return try body()
    }

    func upNext() throws -> UpNext {
        alone {
            Thread.sleep(forTimeInterval: 0.4)
            return UpNext(lines: [UpNext.Line(title: "Take Five")])
        }
    }

    func canPlayFurtherOn() -> Bool { alone { music.canPlayFurtherOn() } }
    func play(furtherOnBy places: Int) throws -> Bool { try alone { try music.play(furtherOnBy: places) } }
}

/// A stand-in for what pairs the helper with Music, which announces nothing. A test types its
/// passcode, which is the next number each time it is opened.
final class FakeMusicPairing: MusicPairing, @unchecked Sendable {
    struct NotOpened: Error {}

    let name = "RateCue Remote"
    private let opens: Bool
    private let lock = NSLock()
    private var ended: ((Bool) -> Void)?
    private var openings = 0
    private var closings = 0

    init(opens: Bool = true) { self.opens = opens }

    var passcode: String {
        lock.lock()
        defer { lock.unlock() }
        return "\(4_820 + openings)"
    }

    func open(ended: @escaping (Bool) -> Void) throws {
        guard opens else { throw NotOpened() }
        lock.lock()
        openings += 1
        self.ended = ended
        lock.unlock()
    }

    func close() {
        lock.lock()
        if ended != nil { closings += 1 }
        ended = nil
        lock.unlock()
    }

    /// How often it was taken back while it was open.
    var timesClosed: Int {
        lock.lock()
        defer { lock.unlock() }
        return closings
    }

    /// Somebody at the Mac typed the passcode, or a wrong one too often.
    func end(_ added: Bool) {
        lock.lock()
        let tell = ended
        lock.unlock()
        tell?(added)
    }
}

@Suite struct UpNextHelperTests {
    /// What a helper's client is given, or what it is refused with.
    private func list(_ client: RemoteClient) throws -> [String: Any] {
        try #require(try client.request(["type": "upNext"])["upNext"] as? [String: Any])
    }

    private func titles(_ list: [String: Any]) -> [String] {
        (list["tracks"] as? [[String: Any]] ?? []).compactMap { $0["title"] as? String }
    }

    @Test func aHandsetIsGivenMusicsListAndMusicsScriptingIsAskedNothingForIt() throws {
        let reader = FakeUpNext()
        let rig = try Rig(covers: FakeCovers(), upNext: reader)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(titles(try list(client)) == [])

        // A track of an album the helper looked up has its cover's name, and another has none.
        _ = try client.request(["type": "album", "album": ["source": "catalog", "albumId": 193085545]])
        reader.set(.success(UpNext(lines: [
            UpNext.Line(title: "Take Five", artist: "The Dave Brubeck Quartet", album: "Time Out", putNext: true),
            UpNext.Line(title: "So What", artist: "Miles Davis", album: "Kind of Blue"),
            UpNext.Line(title: "Take Five")
        ], more: true)))
        let given = try list(client)
        #expect(given["from"] as? String == "music")
        #expect(given["more"] as? Bool == true)
        let tracks = try #require(given["tracks"] as? [[String: Any]])
        #expect(tracks.map { $0["artwork"] as? String } == ["cover-193085545", nil, nil])
        #expect(tracks.map { $0["putNext"] as? Bool } == [true, nil, nil])
        #expect(rig.sent.isEmpty)
        // It is asked each time, so that a track put next a moment ago is in it.
        #expect(reader.asked == 2)
    }

    @Test func theListComesWhileMusicsScriptingIsBusy() throws {
        let reader = FakeUpNext(.success(UpNext(lines: [UpNext.Line(title: "Take Five")])))
        let rig = try Rig(upNext: reader)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        let other = try rig.client()
        defer { other.close() }
        // The list of playlists holds the Music queue for a second.
        rig.musicQueue.sync { rig.music.playlistsHoldFor = 1 }
        let done = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            _ = try? other.request(["type": "playlists"])
            done.signal()
        }
        Thread.sleep(forTimeInterval: 0.2)
        let began = ProcessInfo.processInfo.systemUptime
        #expect(titles(try list(client)) == ["Take Five"])
        #expect(ProcessInfo.processInfo.systemUptime - began < 0.5)
        done.wait()
    }

    @Test func aTrackIsGoneStraightToOnlyOnceTheListIsRead() throws {
        let music = FakeMusic()
        let service = OneAtATime(music)
        let rig = try Rig(music: music, upNext: service, straight: service)
        defer { rig.stop() }
        let one = try rig.client()
        defer { one.close() }
        let other = try rig.client()
        defer { other.close() }
        let listed = DispatchSemaphore(value: 0)
        Thread.detachNewThread {
            _ = try? one.request(["type": "upNext"])
            listed.signal()
        }
        let until = Date().addingTimeInterval(5)
        while !service.isBusy, Date() < until { usleep(2_000) }
        #expect(service.isBusy)
        var stages: [String] = []
        let keep: ([String: Any]) -> Void = { if $0["type"] as? String == "play" { stages.append($0["stage"] as? String ?? "") } }
        try other.request(["type": "play", "item": ["source": "catalog", "albumId": 193085545, "trackId": 3]], onEvent: keep)
        while stages.last != "playing", stages.last != "failed", let event = other.nextEvent(timeout: 10) { keep(event) }
        #expect(stages == ["opening", "starting", "playing"])
        #expect(listed.wait(timeout: .now() + 5) == .success)
        #expect(!service.wasAskedForTwoAtOnce)
        #expect(rig.sent.last == "further on by 2")
    }

    @Test func aHelperThatCannotSayRefusesInWordsAndTheLogHasEachReasonOnce() throws {
        let reader = FakeUpNext()
        let rig = try Rig(upNext: reader)
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let client = try rig.client()
        defer { client.close() }
        func refusal() -> (code: String, message: String)? {
            do {
                _ = try client.request(["type": "upNext"])
                return nil
            } catch let RemoteClient.Failure.refused(code, message, _) {
                return (code, message)
            } catch {
                return ("\(error)", "")
            }
        }
        reader.set(.failure(.notPaired))
        #expect(refusal()?.code == "musicNotPaired")
        #expect(refusal()?.message.contains("does not know the helper as a remote yet") == true)
        reader.set(.failure(.musicNotOpen))
        #expect(refusal()?.code == "musicNotRunning")
        reader.set(.failure(.noAnswer("Music answered 404 when asked for its queue")))
        #expect(refusal()?.message == "Music did not say what plays next.")
        reader.set(.success(UpNext(lines: [UpNext.Line(title: "Take Five")])))
        #expect(refusal() == nil)
        #expect(rig.serverQueue.sync { lines.filter { $0.contains("plays next") } } == [
            "What Music plays next was not to be had: Music does not know the helper as one of its remotes.",
            "What Music plays next was not to be had: Music is not open.",
            "What Music plays next was not to be had: Music answered 404 when asked for its queue.",
            "Music says what it plays next."
        ])
    }

    @Test func aHelperWithNoWayToTheListSaysSo() throws {
        let rig = try Rig()
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect(code { try client.request(["type": "upNext"]) } == "upNextUnavailable")
        #expect(code { try client.request(["type": "musicPairing", "open": true]) } == "upNextUnavailable")
        // To ask how it stands is answered all the same.
        #expect(try client.request(["type": "musicPairing"])["musicPairing"] as? NSDictionary == ["open": false, "added": false] as NSDictionary)
    }

    @Test func aRemoteBeginsThePairingWithMusicAndSeesThatSomebodyTypedThePasscode() throws {
        var made: [FakeMusicPairing] = []
        let rig = try Rig(musicPairing: {
            made.append(FakeMusicPairing())
            return made[made.count - 1]
        })
        defer { rig.stop() }
        var lines: [String] = []
        rig.serverQueue.sync { rig.server.log = { lines.append($0) } }
        let code = try #require(try rig.openPairing()["code"] as? String)
        let phone = rig.connection()
        defer { phone.close() }
        let token = try #require(try phone.request(["type": "pair", "code": code, "name": "Phone"])["token"] as? String)
        try phone.hello(token: token)
        func standing(_ fields: [String: Any] = [:]) throws -> [String: Any] {
            try #require(try phone.request(fields.merging(["type": "musicPairing"]) { $1 })["musicPairing"] as? [String: Any])
        }

        // It is begun by whoever asks for it to be, and asked for twice it is the same one.
        #expect(try standing() as NSDictionary == ["open": false, "added": false] as NSDictionary)
        #expect(made.isEmpty)
        for _ in 0..<2 {
            let opened = try standing(["open": true])
            #expect(opened["open"] as? Bool == true)
            #expect(opened["added"] as? Bool == false)
            #expect(opened["passcode"] as? String == "4821")
            #expect(opened["name"] as? String == "RateCue Remote")
            #expect((290...300).contains(opened["seconds"] as? Int ?? 0))
        }
        #expect(made.count == 1)
        made[0].end(true)
        var after = try standing()
        for _ in 0..<100 where after["open"] as? Bool == true {
            Thread.sleep(forTimeInterval: 0.02)
            after = try standing()
        }
        #expect(after as NSDictionary == ["open": false, "added": true] as NSDictionary)
        #expect(made[0].timesClosed == 1)

        // Begun again it has other digits, and ended by the remote it came to nothing. It is the same
        // one: Music may still list it, and would list a second one beside it.
        #expect(try standing(["open": true])["passcode"] as? String == "4822")
        #expect(try standing(["open": false]) as NSDictionary == ["open": false, "added": false] as NSDictionary)
        #expect(made.count == 1)
        #expect(made[0].timesClosed == 2)
        // The log has what was done, and not the passcode.
        let logged = rig.serverQueue.sync { lines.filter { $0.contains("Music") } }
        #expect(logged == [
            "A pairing with Music was opened, for 300 seconds.", "Music took the helper for one of its remotes.",
            "A pairing with Music was opened, for 300 seconds.", "The pairing with Music ended, and Music does not have the helper from it."
        ])
    }

    /// Music may take a moment to keep the key it was given. A remote that reads that the helper was
    /// added asks for the list at once, and is not to be told then that Music does not know it.
    @Test func theHelperIsAddedOnceMusicLetsItInAndNotBefore() throws {
        let reader = FakeUpNext(.failure(.notPaired))
        var made: [FakeMusicPairing] = []
        let rig = try Rig(upNext: reader, musicPairing: {
            made.append(FakeMusicPairing())
            return made[made.count - 1]
        }, musicLetsInWithin: 60)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        func standing(_ fields: [String: Any] = [:]) throws -> [String: Any] {
            try #require(try client.request(fields.merging(["type": "musicPairing"]) { $1 })["musicPairing"] as? [String: Any])
        }

        _ = try standing(["open": true])
        made[0].end(true)
        // Tried more than once, and still open, with the digits as they were.
        for _ in 0..<500 where reader.asked < 2 { Thread.sleep(forTimeInterval: 0.02) }
        #expect(reader.asked >= 2)
        let meanwhile = try standing(["open": true])
        #expect(meanwhile["open"] as? Bool == true)
        #expect(meanwhile["added"] as? Bool == false)
        #expect(meanwhile["passcode"] as? String == "4821")
        // With the passcode come the words for whoever types it: what to do in Music, and what not.
        #expect(meanwhile["how"] as? String == MusicPairingWords.how(name: "RateCue Remote", passcode: "4821"))
        #expect(made.count == 1)
        // It is there for as long as Music has not let the helper in: Music drops the key of a remote that goes.
        #expect(made[0].timesClosed == 0)

        reader.set(.success(UpNext(lines: [UpNext.Line(title: "Take Five")])))
        var after = try standing()
        for _ in 0..<500 where after["open"] as? Bool == true {
            Thread.sleep(forTimeInterval: 0.02)
            after = try standing()
        }
        #expect(after as NSDictionary == ["open": false, "added": true] as NSDictionary)
        #expect(made[0].timesClosed == 1)
        #expect(titles(try list(client)) == ["Take Five"])
    }

    /// A Music that is gone after it had the key, as one that quit over it, has not added the
    /// helper as far as the helper can say, and is not waited for. One that lets it in and has no
    /// list to give has.
    @Test func theHelperIsNotAddedToAMusicThatDoesNotLetItInOrIsGone() throws {
        for (failure, added) in [(UpNextFailure.notPaired, false), (.musicNotOpen, false), (.noAnswer("Music answered 404 when asked for its queue"), true)] {
            let pairing = FakeMusicPairing()
            let rig = try Rig(upNext: FakeUpNext(.failure(failure)), musicPairing: { pairing }, musicLetsInWithin: 0.3)
            defer { rig.stop() }
            let client = try rig.client()
            defer { client.close() }
            _ = try client.request(["type": "musicPairing", "open": true])
            pairing.end(true)
            var after = try client.request(["type": "musicPairing"])["musicPairing"] as? [String: Any]
            for _ in 0..<500 where after?["open"] as? Bool == true {
                Thread.sleep(forTimeInterval: 0.02)
                after = try client.request(["type": "musicPairing"])["musicPairing"] as? [String: Any]
            }
            #expect(after as NSDictionary? == ["open": false, "added": added] as NSDictionary, "\(failure)")
        }
    }

    @Test func aPairingNobodyAnswersEndsByItselfAndOneThatCannotBeOpenedIsSaid() throws {
        let pairing = FakeMusicPairing()
        let rig = try Rig(musicPairing: { pairing }, musicPairingOpenFor: 0.3)
        defer { rig.stop() }
        let client = try rig.client()
        defer { client.close() }
        #expect((try client.request(["type": "musicPairing", "open": true])["musicPairing"] as? [String: Any])?["open"] as? Bool == true)
        Thread.sleep(forTimeInterval: 0.6)
        #expect(try client.request(["type": "musicPairing"])["musicPairing"] as? NSDictionary == ["open": false, "added": false] as NSDictionary)
        #expect(pairing.timesClosed == 1)

        let broken = try Rig(musicPairing: { FakeMusicPairing(opens: false) })
        defer { broken.stop() }
        let other = try broken.client()
        defer { other.close() }
        #expect(code { try other.request(["type": "musicPairing", "open": true]) } == "upNextUnavailable")
        #expect(try other.request(["type": "musicPairing"])["musicPairing"] as? NSDictionary == ["open": false, "added": false] as NSDictionary)
    }
}
