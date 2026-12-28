// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore
import RemotePlatform
import Testing

/// What the helper's requests to Apple and to GitHub are on the wire, read by a server on this Mac
/// in their place. A request to LRCLIB is read the same way, in `LRCLIBWireTests`. No test here asks
/// a service on the web.
@Suite struct OutsideWireTests {
    /// The headers a request may have. The first three are the helper's own, and the system adds
    /// the others, which say nothing of the Mac: where the request goes, that the answer may be
    /// packed, and that the connection may stay.
    static let allowed: Set<String> = ["user-agent", "accept-language", "accept", "host", "accept-encoding", "connection"]

    /// The headers of what a server was sent, by their names in small letters.
    static func headers(of request: String) -> [String: String] {
        var found: [String: String] = [:]
        for line in request.components(separatedBy: "\r\n").dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            found[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return found
    }

    /// Two requests of the same kind came, and neither says anything of the Mac or of its listener.
    static func nothingOfTheMac(in requests: [String], first: String, accept: String, _ here: SourceLocation = #_sourceLocation) {
        #expect(requests.count == 2, sourceLocation: here)
        for request in requests {
            #expect(request.components(separatedBy: "\r\n").first == first, sourceLocation: here)
            let headers = headers(of: request)
            // The cookie that the first answer set is not sent with the second request, and nothing is sent that is not named above.
            #expect(Set(headers.keys).subtracting(allowed).isEmpty, "\(headers.keys.sorted())", sourceLocation: here)
            #expect(headers["user-agent"] == "ratecue-remote-helper", "The program, with no version, and nothing of the system.", sourceLocation: here)
            #expect(headers["accept-language"] == "en", "One language, whatever the Mac is set to.", sourceLocation: here)
            #expect(headers["accept"] == accept, sourceLocation: here)
        }
    }

    @Test func aSearchSaysNothingOfTheMacOrOfItsListener() throws {
        let body = #"{"resultCount":0,"results":[]}"#
        let server = try AnswersOnThisMac(answer: LRCLIBWireTests.answer("200 OK", ["Set-Cookie: seen=yes; Path=/", "Content-Type: text/javascript; charset=utf-8"], body: body))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/search?term=First%20Light&media=music&entity=song&limit=25&country=us"))
        for _ in 1...2 {
            #expect(String(decoding: try SearchService.overTheNetwork(url), as: UTF8.self) == body)
        }
        Self.nothingOfTheMac(in: server.requests, first: "GET /search?term=First%20Light&media=music&entity=song&limit=25&country=us HTTP/1.1", accept: "*/*")
    }

    @Test func aCoverIsAskedForInTheSameWay() throws {
        let server = try AnswersOnThisMac(answer: LRCLIBWireTests.answer("200 OK", ["Set-Cookie: seen=yes; Path=/", "Content-Type: image/jpeg"], body: "a made-up picture"))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/image/thumb/Music/v4/aa/bb/cover.jpg/600x600bb.jpg"))
        for _ in 1...2 {
            #expect(String(decoding: try AppleCoverFetcher.overTheNetwork(url), as: UTF8.self) == "a made-up picture")
        }
        Self.nothingOfTheMac(in: server.requests, first: "GET /image/thumb/Music/v4/aa/bb/cover.jpg/600x600bb.jpg HTTP/1.1", accept: "*/*")
    }

    /// A task that is made from an address alone, on a session of `Outside.keepingNothing`. `main` asked the search and the
    /// cover so until Dec 28, 2026, and the system then wrote its own two lines.
    @Test func aTaskMadeFromAnAddressAloneSaysNothingOfTheMacEither() throws {
        let server = try AnswersOnThisMac(answer: LRCLIBWireTests.answer("200 OK", ["Set-Cookie: seen=yes; Path=/"], body: "{}"))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/anything?at=all"))
        for _ in 1...2 {
            let session = URLSession(configuration: Outside.keepingNothing(request: 8, resource: 12))
            defer { session.invalidateAndCancel() }
            let done = DispatchSemaphore(value: 0)
            session.dataTask(with: url) { _, _, _ in done.signal() }.resume()
            #expect(done.wait(timeout: .now() + 10) == .success)
        }
        Self.nothingOfTheMac(in: server.requests, first: "GET /anything?at=all HTTP/1.1", accept: "*/*")
    }

    @Test func theReleasesAreAskedForInTheSameWay() throws {
        let server = try AnswersOnThisMac(answer: LRCLIBWireTests.answer("200 OK", ["Set-Cookie: seen=yes; Path=/", "Content-Type: application/json; charset=utf-8"], body: "[]"))
        defer { server.stop() }
        let url = try #require(URL(string: "http://127.0.0.1:\(server.port)/repos/somebody/something/releases?per_page=100"))
        for _ in 1...2 {
            #expect(String(decoding: try GitHubReleases.overTheNetwork(url), as: UTF8.self) == "[]")
        }
        Self.nothingOfTheMac(in: server.requests, first: "GET /repos/somebody/something/releases?per_page=100 HTTP/1.1", accept: "application/vnd.github+json")
    }
}

/// The one place where a request to a service on the web is made.
@Suite struct OutsideTests {
    @Test func aRequestNamesTheProgramAndOneLanguageAndNothingElse() throws {
        let url = try #require(URL(string: "https://example.com/somewhere"))
        #expect(Outside.request(url).allHTTPHeaderFields == ["User-Agent": "ratecue-remote-helper", "Accept-Language": "en"])
        #expect(
            Outside.request(url, from: "Another Name v1.2", accept: "application/json").allHTTPHeaderFields
                == ["User-Agent": "Another Name v1.2", "Accept-Language": "en", "Accept": "application/json"]
        )
        #expect(Outside.request(url).url == url)
        #expect(Outside.request(url).httpMethod == "GET")
    }

    /// The name has no version in it, and nothing of the system: letters and hyphens alone.
    @Test func theProgramsNameSaysNoVersion() {
        #expect(Outside.program.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || $0 == "-" })
        #expect(!Outside.program.isEmpty)
    }

    @Test func noCookieIsTakenOrSentAndNoAnswerIsKept() {
        let configuration = Outside.keepingNothing(request: 8, resource: 12)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
        #expect(configuration.httpAdditionalHeaders as? [String: String] == ["User-Agent": "ratecue-remote-helper", "Accept-Language": "en"])
        #expect(configuration.timeoutIntervalForRequest == 8)
        #expect(configuration.timeoutIntervalForResource == 12)
        // With no time for the whole given, the system's own stays.
        #expect(Outside.keepingNothing(request: 15).timeoutIntervalForRequest == 15)
        #expect(Outside.keepingNothing(request: 15).timeoutIntervalForResource == URLSessionConfiguration.ephemeral.timeoutIntervalForResource)
    }

    /// A request that is made anywhere else is one that this rule does not reach, so no other file of the helper makes one. The
    /// connections to remotes and to Music on the home network are of another kind, and are not meant.
    @Test func noOtherFileOfTheHelperMakesARequest() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.allObjects as? [URL])
            .filter { $0.pathExtension == "swift" }
        try #require(files.count > 20, "The helper's sources were not found at \(sources.path).")
        try #require(files.contains { $0.lastPathComponent == "Outside.swift" })
        var sessions = 0
        for file in files where file.lastPathComponent != "Outside.swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for made in ["URLRequest(", "URLSessionConfiguration", "URLSession.shared", "Data(contentsOf: URL(string", "NSURLConnection"] {
                #expect(!text.contains(made), "\(file.lastPathComponent) has \(made), and a request is made in Outside.swift alone.")
            }
            // And every session is one of `Outside.keepingNothing`, whatever its task is made from. The Hi-Fi Mac's session found
            // that `URLSession(configuration: .ephemeral)` has none of the words above.
            let made = text.components(separatedBy: "URLSession(").dropFirst()
            sessions += made.count
            for rest in made {
                #expect(rest.hasPrefix("configuration: Outside.keepingNothing("), "\(file.lastPathComponent) makes a session of its own: URLSession(\(rest.prefix(40))")
            }
        }
        #expect(sessions == 4, "The search, the covers, the releases and the lyrics each make one, and \(sessions) were found.")
    }
}
