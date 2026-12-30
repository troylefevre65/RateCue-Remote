// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What every request of the helper's to a service on the web has in common: it says nothing of
/// this Mac or of its listener that the service does not need.
///
/// Left to itself the system puts two things of the Mac into a request. `Accept-Language` names the
/// languages the Mac is set to, in the listener's order. `User-Agent` names the program with its
/// build, and the versions of the system's network library and of its kernel, which say which macOS
/// the Mac has. So the helper writes both itself, here, and every request and every session is
/// made here.
public enum Outside {
    /// The helper as a program, for a service that needs no more of it: no version, and nothing of
    /// the Mac. GitHub answers no request without a `User-Agent`.
    public static let program = "ratecue-remote-helper"

    /// The language every request names, whatever the Mac is set to. None of the services answers
    /// by it. Apple's search service goes by the store's country: on Dec 28, 2026 it gave the same
    /// answer to a request that named German, French, Japanese, Chinese, English and no language,
    /// in the stores of five countries and for an album looked up by its number.
    public static let language = "en"

    /// A request for `url` that says which program asks and names the one language. `accept` is
    /// for a service that is to be told which kind of answer is wanted.
    public static func request(_ url: URL, from program: String = Outside.program, accept: String? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        if let accept { request.setValue(accept, forHTTPHeaderField: "Accept") }
        request.setValue(program, forHTTPHeaderField: "User-Agent")
        request.setValue(language, forHTTPHeaderField: "Accept-Language")
        return request
    }

    /// How such a request is sent: no cookie is taken or sent, and no answer is kept on the Mac.
    /// `request` is how long an answer may stand still, and `resource` how long it may take in all.
    ///
    /// It has the helper's name and the one language too, for a task that is made from an address
    /// alone, with no request of `request(_:from:accept:)`: the Hi-Fi Mac's session found on
    /// Dec 28, 2026 that such a task would have the system's own two lines again. What a request
    /// says itself goes over what stands here, so LRCLIB still gets the name it requires.
    public static func keepingNothing(request: TimeInterval, resource: TimeInterval? = nil) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpAdditionalHeaders = ["User-Agent": program, "Accept-Language": language]
        configuration.timeoutIntervalForRequest = request
        if let resource { configuration.timeoutIntervalForResource = resource }
        return configuration
    }
}
