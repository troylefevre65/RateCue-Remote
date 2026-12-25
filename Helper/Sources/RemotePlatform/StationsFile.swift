// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import RemoteCore

/// The stations of Apple Music kept at the Mac for the remotes, in a file beside the helper's other
/// files, which only its account can read. The command at the Mac writes it, and the helper reads
/// it each time a remote asks for Home. So a change is seen at the next asking, with no restart.
public enum StationsFile {
    public static var url: URL { HelperFile.folder.appendingPathComponent("stations.json") }

    /// What is kept. Nothing when there is no file, or one that cannot be read. `problem` says that
    /// there is one that cannot be, so that the command at the Mac does not write over it unsaid.
    public static func read(from url: URL = StationsFile.url) -> (kept: KeptStations, problem: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (KeptStations(), nil) }
        do {
            return (try JSONDecoder().decode(KeptStations.self, from: Data(contentsOf: url)), nil)
        } catch {
            return (KeptStations(), "The stations kept at the Mac could not be read from \(url.lastPathComponent).")
        }
    }

    public static func write(_ stations: KeptStations, to url: URL = StationsFile.url) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try HelperFile.writePrivately(try encoder.encode(stations), to: url)
    }
}
