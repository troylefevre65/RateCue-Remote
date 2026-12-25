// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The name Apple Music has for a station: "ra." and then digits for one that anybody can open, or
/// a letter and a long number for one made for a listener, as "ra.u-" begins the listener's own.
///
/// It goes into a link that is handed to Music, so nothing passes that has a meaning in a link: it
/// is letters, digits, hyphens and underscores after the "ra.".
///
/// The name of a listener's own station stands for that listener. It is written to no log.
public enum StationID {
    public static let longest = 100

    public static func isOne(_ text: String) -> Bool {
        guard text.hasPrefix("ra.") else { return false }
        let rest = text.dropFirst(3).unicodeScalars
        guard let first = rest.first, rest.count <= longest, isLetterOrDigit(first) else { return false }
        return rest.allSatisfy { isLetterOrDigit($0) || $0 == "-" || $0 == "_" }
    }

    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        ("0"..."9").contains(scalar) || ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
    }

    /// The name in a link to a station, as Apple Music shares one, or in the name itself. Nil for a
    /// link to anything else, and for a link that is not Apple Music's.
    public static func read(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isOne(text) { return text }
        guard let link = URLComponents(string: text), ["https", "http", "music"].contains(link.scheme?.lowercased() ?? ""),
              link.host?.lowercased() == "music.apple.com" else { return nil }
        // music.apple.com/us/station/the-stations-name/ra.123, with the name in it or without.
        let parts = link.path.split(separator: "/").map(String.init)
        guard parts.contains("station"), let last = parts.last, isOne(last) else { return nil }
        return last
    }
}

/// A station of Apple Music kept at the Mac for the remotes, under the name they show it by.
public struct KeptStation: Codable, Equatable, Sendable {
    public let id: String
    public let title: String

    /// What a station is called when the person at the Mac gave it no name. Music's scripting does
    /// not name the station that plays, and nobody else is asked.
    public static let unnamed = "My Station"

    public init?(id: String, title: String? = nil) {
        guard StationID.isOne(id) else { return nil }
        let given = HomeBuilder.text(title ?? "")
        self.id = id
        self.title = given.isEmpty ? Self.unnamed : given
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let id = try fields.decode(String.self, forKey: .id)
        guard let station = KeptStation(id: id, title: try fields.decodeIfPresent(String.self, forKey: .title)) else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: fields, debugDescription: "That is no station of Apple Music's.")
        }
        self = station
    }
}

/// The stations kept at the Mac, in the order the remotes show them. Only the person at the Mac
/// changes the list, with the helper's own command. No request of the protocol does.
public struct KeptStations: Codable, Equatable, Sendable {
    public private(set) var stations: [KeptStation]
    /// The most that are kept: a remote shows them all before anything else.
    public static let most = 20

    public init(_ stations: [KeptStation] = []) {
        self.stations = Array(stations.prefix(Self.most))
    }

    /// Keeps a station at the end of the list. One that is kept already stays in its place and has
    /// the new name. False when the list is full.
    @discardableResult
    public mutating func keep(_ station: KeptStation) -> Bool {
        if let place = stations.firstIndex(where: { $0.id == station.id }) {
            stations[place] = station
            return true
        }
        guard stations.count < Self.most else { return false }
        stations.append(station)
        return true
    }

    /// Takes the station at `number`, counted from 1, off the list, and says which it was. Nil when
    /// there is none at that number.
    @discardableResult
    public mutating func remove(number: Int) -> KeptStation? {
        guard stations.indices.contains(number - 1) else { return nil }
        return stations.remove(at: number - 1)
    }
}
