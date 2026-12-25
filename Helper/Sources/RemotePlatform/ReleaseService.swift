// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// The project's releases, asked of GitHub, where they are published.
///
/// The repository is public, so the list is given to anybody: the request carries no account, no
/// token, no cookie and no identifier, and says nothing of this helper but its name as a program.
/// GitHub sees the address the request comes from, as any site does. An address without a login
/// is given sixty answers an hour, which is why the helper asks when it is asked to and keeps the
/// answer.
public struct GitHubReleases: ReleaseLooking {
    /// The repository the helper and the app are released in.
    public static let repository = "troylefevre65/RateCue-Remote"
    /// The most the list may weigh. A hundred releases with their notes are under a megabyte.
    static let mostBytes = 4 * 1_024 * 1_024

    public init() {}

    public func releases() throws -> [PublishedRelease] {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = "/repos/\(Self.repository)/releases"
        components.queryItems = [URLQueryItem(name: "per_page", value: "100")]
        guard let url = components.url else { throw UpdatesFailure.noAnswer("the request could not be formed") }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // GitHub answers no request without one. It names the program and nothing else.
        request.setValue("ratecue-remote-helper", forHTTPHeaderField: "User-Agent")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        final class Box: @unchecked Sendable {
            var result: Result<Data, UpdatesFailure> = .failure(.noAnswer("no reply"))
        }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        session.dataTask(with: request) { data, response, error in
            let http = response as? HTTPURLResponse
            if let error {
                box.result = .failure(.noAnswer(error.localizedDescription))
            } else if let http, http.statusCode == 403 || http.statusCode == 429 {
                box.result = .failure(.limited(retryAfter: Self.retryAfter(http, now: Date())))
            } else if let http, http.statusCode != 200 {
                box.result = .failure(.noAnswer("status \(http.statusCode)"))
            } else if let data, !data.isEmpty, data.count <= Self.mostBytes {
                box.result = .success(data)
            } else {
                box.result = .failure(.unreadable)
            }
            done.signal()
        }.resume()
        done.wait()
        return try Releases.parse(try box.result.get())
    }

    /// In how many seconds GitHub says it answers again: its `retry-after`, or the time its
    /// `x-ratelimit-reset` names. Between a minute and an hour, whatever it says.
    static func retryAfter(_ response: HTTPURLResponse, now: Date) -> Int? {
        let seconds: Double?
        if let after = response.value(forHTTPHeaderField: "retry-after").flatMap(Double.init) {
            seconds = after
        } else if let reset = response.value(forHTTPHeaderField: "x-ratelimit-reset").flatMap(Double.init) {
            seconds = reset - now.timeIntervalSince1970
        } else {
            seconds = nil
        }
        return seconds.map { Int(min(max($0, 60), 3_600)) }
    }
}

/// Whether the check for updates is turned on at the Mac, kept in a file beside the helper's other
/// files. It is on until it is turned off there: no file, or one that cannot be read, is on. The
/// owner asked for the check, and a switch is here for whoever does not want the helper to ask
/// GitHub anything.
public enum UpdatesSwitchFile {
    public static var url: URL { HelperFile.folder.appendingPathComponent("updates.json") }

    public static func read(from url: URL = UpdatesSwitchFile.url) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return true }
        return fields["on"] as? Bool != false
    }

    public static func write(_ on: Bool, to url: URL = UpdatesSwitchFile.url) throws {
        try HelperFile.writePrivately(Data(Messages.text(["on": on]).utf8), to: url)
    }
}
