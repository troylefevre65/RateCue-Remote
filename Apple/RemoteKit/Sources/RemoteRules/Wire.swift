// SPDX-License-Identifier: GPL-3.0-only

/// The protocol's version, and how a connection names it: as a WebSocket subprotocol.
public enum Wire {
    public static let version = 0
    public static let subprotocol = "ratecue-remote.v0"

    /// The longest message the helper reads from a remote, in bytes.
    public static let longestRequest = 16 * 1_024

    /// The Bonjour service type the helper advertises.
    public static let serviceType = "_ratecue-remote._tcp"

    /// The scheme of the link a pairing QR code holds.
    public static let pairingScheme = "ratecue-remote"

    /// The largest picture the helper gives, in pixels on its longer side. One built before
    /// Dec 25, 2026 gives 600 at most, whatever it is asked for.
    public static let largestArtwork = 1_200

    /// The size a line's cover is asked for in, in pixels.
    public static let lineArtwork = 200

    /// The size in which a picture is asked for that is drawn this many pixels wide: the next full
    /// hundred, so that a few pixels more or less are not another picture. It is never smaller than
    /// a list's line has, nor larger than the helper gives.
    public static func artworkSize(drawn: Int) -> Int {
        min(max((drawn + 99) / 100 * 100, lineArtwork), largestArtwork)
    }

    /// How many lines of a list are asked for at a time: what the helper sends when it is not told.
    /// It sends 200 at most.
    public static let page = 100
}
