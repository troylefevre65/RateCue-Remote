// SPDX-License-Identifier: GPL-3.0-only
// Stand-in until the rule itself is carried over.
public struct Sighting: Equatable, Sendable {
    public var name: String
    public var host: String
    public var port: Int
    public var id: String?
    public init(name: String, host: String, port: Int, id: String?) { self.name = name; self.host = host; self.port = port; self.id = id }
}
