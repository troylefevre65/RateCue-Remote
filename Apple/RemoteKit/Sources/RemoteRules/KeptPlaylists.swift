// SPDX-License-Identifier: GPL-3.0-only

/// The listener's playlists as the app keeps them on the device, so that the start page has them when
/// the app is started, with nothing asked of Music.
///
/// What is kept is the helper they came from, by the `id` of its certificate's fingerprint; when they
/// came, by the device's time of day; and the lines as the helper sent them, which are read again as any
/// reply is.
public struct KeptPlaylists: Equatable, Sendable {
    public let helper: String
    /// Milliseconds since 1970.
    public let cameAt: Int
    public let lines: [Entry]
    private let sent: JSON

    /// The largest file that is read, in bytes.
    public static let most = 512 * 1_024

    /// What a reply to `playlists` gave, to be kept. Nil for a reply with no list in it.
    public init?(helper: String, cameAt: Int, reply: Reply) {
        self.init(helper: helper, cameAt: cameAt, sent: reply.fields["playlists"])
    }

    /// Reads what `written` wrote. Nil for a file of another helper, and for one that is not one of
    /// these: what cannot be read is done without.
    public init?(parsing text: String, helper: String) {
        let parts = text.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0] == helper, let cameAt = Int(parts[1]) else { return nil }
        self.init(helper: helper, cameAt: cameAt, sent: JSON(parsing: String(parts[2])))
    }

    private init?(helper: String, cameAt: Int, sent: JSON?) {
        guard let sent, let lines = Entry.list(["playlists": sent], "playlists") else { return nil }
        self.helper = helper
        self.cameAt = cameAt
        self.lines = lines
        self.sent = sent
    }

    /// What the file holds: the helper, the time, and the lines on one line of their own.
    public var written: String { "\(helper)\n\(cameAt)\n\(sent.written)" }
}
