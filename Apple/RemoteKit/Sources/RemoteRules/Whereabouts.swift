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
///
/// Bonjour tells of a helper once, and its address is asked for then. A Mac that has another address
/// since goes on being seen, at the old one, for as long as the app is on show, and on a television or
/// on a tablet left on its stand that is for days. So `worthLookingAnew` says when enough tries in a row
/// have reached nobody that the network is worth asking again.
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

    /// The tries since the helper last answered.
    private var tries = 0
    /// The places tried in this round. A round is over when every place there is has had its try.
    private var tried: Set<Place> = []
    private var last: Place?

    /// By the session's waits the eighth try comes after half a minute or so, and every eight after it
    /// take about one. A helper that was only started again is back before that.
    static let looksAnew = 8

    /// True at every eighth try in a row that is made with nobody reached. What Bonjour showed is then to
    /// be looked for from the beginning.
    public var worthLookingAnew: Bool { tries > 0 && tries % Self.looksAnew == 0 }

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

    /// The place to try now: the likeliest that has had no try in this round, and round again. So a helper
    /// that Bonjour shows at a new address is tried there next, whatever was tried before. Nil when there
    /// is none.
    public func next(_ seen: [Sighting]) -> Place? {
        let all = places(seen)
        guard let first = all.first else { return nil }
        let untried = all.first { !tried.contains($0) }
        if untried == nil { tried = [] }
        let place = untried ?? first
        tried.insert(place)
        tries += 1
        last = place
        return place
    }

    /// The place last tried answered as the helper. It is kept, and the next search starts from the top.
    @discardableResult
    public func reached() -> Place? {
        tries = 0
        tried = []
        if let last { kept = last }
        return last
    }

    /// The helper a typed code goes to, among those Bonjour shows: the one of the name that was `chosen`, or
    /// the only one there is when none was. Six digits are shown at one Mac, and another would refuse them. So with
    /// several and none chosen there is none, whichever was found first, and one that was chosen and has gone
    /// is not replaced by another.
    public static func picked(_ seen: [Sighting], chosen: String?) -> Sighting? {
        guard let chosen else { return seen.count == 1 ? seen[0] : nil }
        return seen.first { $0.name == chosen }
    }
}
