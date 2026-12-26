// SPDX-License-Identifier: GPL-3.0-only

/// A helper that Bonjour found on the network. `id` is what it advertises as its `id`, the first 16
/// hexadecimal digits of its certificate's SHA-256. It is nil when the device did not pass the
/// advertisement's text on.
public struct Sighting: Equatable, Sendable {
    public var name: String
    public var host: String
    public var port: Int
    public var id: String?

    public init(name: String, host: String, port: Int, id: String?) {
        self.name = name
        self.host = host
        self.port = port
        self.id = id
    }
}

/// Where to look for the paired helper. Its address may change from day to day and its certificate does
/// not, so the helper is found by its `id` each time, and the address kept from pairing is only what is
/// tried when Bonjour shows nothing.
///
/// Nothing here decides whether what answers is the helper. The connection does, by the whole
/// certificate. A wrong place costs one failed try and no more.
public final class Whereabouts {
    public struct Place: Hashable, Sendable {
        public var host: String
        public var port: Int

        public init(host: String, port: Int) {
            self.host = host
            self.port = port
        }
    }

    private let helper: Fingerprint

    /// The address that last answered as the helper: the one from pairing, until another has.
    public private(set) var kept: Place

    private var tries = 0
    private var last: Place?

    /// `host` and `port` are the address kept from pairing, or the one that has answered since.
    public init(helper: Fingerprint, host: String, port: Int) {
        self.helper = helper
        kept = Place(host: host, port: port)
    }

    /// The places worth a try, the likeliest first: a helper advertising this helper's `id`, then one
    /// whose `id` could not be read, then the address kept. A helper that advertises another `id` is
    /// another helper and is left out, and so is any address outside the home network.
    public func places(_ seen: [Sighting]) -> [Place] {
        let ours = seen.filter { $0.id?.lowercased() == helper.id }
        let unread = seen.filter { $0.id == nil }
        let all = (ours + unread).map { Place(host: $0.host, port: $0.port) } + [kept]
        var worth: [Place] = []
        for place in all where HomeNetwork.allows(place.host) && (1...65_535).contains(place.port) && !worth.contains(place) {
            worth.append(place)
        }
        return worth
    }

    /// The place to try now. Each call moves on to the next, and round again. Nil when there is none.
    public func next(_ seen: [Sighting]) -> Place? {
        let all = places(seen)
        guard !all.isEmpty else { return nil }
        let place = all[tries % all.count]
        tries += 1
        last = place
        return place
    }

    /// The place last tried answered as the helper. It is kept, and the next search starts from the top.
    @discardableResult
    public func reached() -> Place? {
        tries = 0
        if let last { kept = last }
        return last
    }
}
