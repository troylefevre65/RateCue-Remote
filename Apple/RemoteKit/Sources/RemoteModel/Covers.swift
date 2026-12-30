// SPDX-License-Identifier: GPL-3.0-only
import Combine
import CoreGraphics
import Foundation
import RemoteRules

/// Where the covers shown last are held, so that a line that comes back into sight has its cover at once. It may let go of any of
/// them at any time. Such a cover is read from the device again, and is there a moment later.
public protocol CoverMemory: AnyObject {
    func cover(_ key: String) -> CGImage?
    func hold(_ cover: CGImage, _ key: String)
    func empty()
}

/// The memory of the device itself, which the system empties when it runs short.
public final class SystemMemory: CoverMemory {
    private final class Cached {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let held = NSCache<NSString, Cached>()

    public init() { held.totalCostLimit = 24 * 1_024 * 1_024 }

    public func cover(_ key: String) -> CGImage? { held.object(forKey: key as NSString)?.image }
    public func hold(_ cover: CGImage, _ key: String) {
        held.setObject(Cached(cover), forKey: key as NSString, cost: cover.bytesPerRow * cover.height)
    }
    public func empty() { held.removeAllObjects() }
}

/// The covers of a list's lines, each under the name the helper gave it.
///
/// A line's picture is looked for in three places, in this order: in memory, on the device, and at the
/// helper. One that came from the helper is kept on the device, so that the same list shown again asks the
/// helper for nothing. That matters after the helper was started again: it then has to look an album up to
/// give its cover, and those lookups count among its searches.
///
/// `CoverWatch` says when the helper is asked. A line that waits for a cover watches `Slot`, which has it
/// once it comes.
public final class Covers {
    /// The place of one cover on the screen: what a line watches.
    public final class Slot: ObservableObject {
        @Published public fileprivate(set) var image: CGImage?
        /// The helper has said that it has no picture by this name, so that nobody waits for one. It is asked again on the
        /// next connection.
        @Published public fileprivate(set) var isWithout = false
        fileprivate var of: CoverWatch.Of?

        public init() {}
    }

    private final class Held {
        weak var slot: Slot?
        init(_ slot: Slot) { self.slot = slot }
    }

    private let clock: any RunningClock
    private let keeper: Keeper
    private let memory: any CoverMemory
    private let ask: (CoverWatch.Of, @escaping (Data?, CoverWatch.Came) -> Void) -> Void
    private let connected: () -> Bool
    private let worker = DispatchQueue(label: "org.ratecue.remote.covers", qos: .userInitiated)
    /// The places that wait for each cover. A place is held weakly: a screen that has gone is not kept for
    /// its pictures.
    private var waiting: [CoverWatch.Of: [Held]] = [:]
    /// The covers being read from the device, or made into pictures from what the helper sent.
    private var busy: Set<CoverWatch.Of> = []
    /// The covers the helper has said on this connection that it has no picture for.
    private var without: Set<CoverWatch.Of> = []
    private var helper: String?
    private lazy var watch = CoverWatch(clock: clock) { [weak self] asking in self?.send(asking) }

    static let folder = "covers"
    /// How many covers are kept on the device. The ones not looked at for longest go first.
    static let most = 400

    init(
        clock: any RunningClock, keeper: Keeper, memory: any CoverMemory, connected: @escaping () -> Bool,
        ask: @escaping (CoverWatch.Of, @escaping (Data?, CoverWatch.Came) -> Void) -> Void
    ) {
        self.clock = clock
        self.keeper = keeper
        self.memory = memory
        self.connected = connected
        self.ask = ask
    }

    /// Says which helper the covers are of, by its mark: nil for none. The covers of another helper are put
    /// away, on the device and in memory, since a name is one helper's.
    func of(_ helper: String?) {
        guard helper != self.helper else { return }
        self.helper = helper
        memory.empty()
        waiting = [:]
        without = []
        let root = keeper.folder.appendingPathComponent(Self.folder)
        worker.async {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] where name != helper {
                try? FileManager.default.removeItem(at: root.appendingPathComponent(name))
            }
        }
    }

    /// A new connection, behind which the helper may have what it had not.
    func anew() {
        without = []
        watch.anew()
        for of in waiting.keys { load(of) }
    }

    /// Shows a cover in a place, by the helper's name for it, or takes the picture out for a line that names
    /// none.
    public func show(_ name: String?, size: Int = Wire.lineArtwork, in slot: Slot) {
        let of = name.map { CoverWatch.Of(name: $0, size: size) }
        if of == slot.of, of == nil || slot.image != nil { return }
        if let before = slot.of, before != of { leave(before, slot) }
        slot.of = of
        slot.isWithout = of.map(without.contains) ?? false
        guard let of else {
            slot.image = nil
            return
        }
        if let held = held(of) {
            slot.image = held
            return
        }
        // The same cover in the size of a line stands in until the larger one comes.
        slot.image = size == Wire.lineArtwork ? nil : held(CoverWatch.Of(name: of.name, size: Wire.lineArtwork))
        waiting[of, default: []].removeAll { $0.slot == nil || $0.slot === slot }
        waiting[of]?.append(Held(slot))
        load(of)
    }

    /// The line has left the screen. A cover nobody waits for any more is not asked for.
    public func leave(_ slot: Slot) {
        guard let of = slot.of else { return }
        leave(of, slot)
        slot.of = nil
    }

    private func leave(_ of: CoverWatch.Of, _ slot: Slot) {
        waiting[of]?.removeAll { $0.slot == nil || $0.slot === slot }
        guard waiting[of]?.isEmpty == true else { return }
        waiting[of] = nil
        watch.leave(of)
    }

    private func key(_ of: CoverWatch.Of) -> String { "\(of.size) \(of.name)" }
    private func held(_ of: CoverWatch.Of) -> CGImage? { memory.cover(key(of)) }

    private func file(_ of: CoverWatch.Of) -> URL? {
        // A name is the helper's. It goes into a file's name only as far as it is plain.
        guard let helper, of.name.count <= 100, of.name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
        return keeper.folder.appendingPathComponent(Self.folder).appendingPathComponent(helper).appendingPathComponent("\(of.name)-\(of.size)")
    }

    private func load(_ of: CoverWatch.Of) {
        guard !busy.contains(of), !without.contains(of), !watch.asks(of) else { return }
        guard let file = file(of) else { return want(of) }
        busy.insert(of)
        worker.async { [weak self] in
            let picture = (try? Data(contentsOf: file)).flatMap(Picture.init)
            if picture != nil { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path) }
            DispatchQueue.main.async {
                self?.busy.remove(of)
                if let picture { self?.arrived(of, picture.image) } else { self?.want(of) }
            }
        }
    }

    private func want(_ of: CoverWatch.Of) {
        // A place may have gone without a word, and then waits for nothing.
        guard waiting[of]?.contains(where: { $0.slot?.of == of }) == true, connected() else { return }
        _ = watch.want(of)
    }

    private func send(_ asking: CoverWatch.Asking) {
        let of = asking.of
        ask(of) { [weak self] data, came in
            guard let self else { return }
            watch.answered(asking, came)
            switch came {
            case .picture:
                guard let data else { return }
                busy.insert(of)
                let file = file(of)
                worker.async { [weak self] in
                    let picture = Picture(data)
                    if picture != nil, let file { Self.keep(data, file) }
                    DispatchQueue.main.async {
                        self?.busy.remove(of)
                        if let picture { self?.arrived(of, picture.image) } else { self?.none(of) }
                    }
                }
            case .none: none(of)
            // One that was put off is asked for again by the watch, and its place stays plain until then.
            case .later, .lost: break
            }
        }
    }

    private func arrived(_ of: CoverWatch.Of, _ image: CGImage) {
        memory.hold(image, key(of))
        for held in waiting.removeValue(forKey: of) ?? [] where held.slot?.of == of { held.slot?.image = image }
    }

    /// There is no picture by this name. The places that wait for it say so, and go on waiting, since `anew` asks again.
    private func none(_ of: CoverWatch.Of) {
        without.insert(of)
        for held in waiting[of] ?? [] where held.slot?.of == of { held.slot?.isWithout = true }
    }

    private static func keep(_ data: Data, _ file: URL) {
        let folder = file.deletingLastPathComponent()
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        guard let names = try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]), names.count > most else { return }
        let byAge = names.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }.sorted { $0.1 < $1.1 }
        for (old, _) in byAge.prefix(names.count - most) { try? files.removeItem(at: old) }
    }
}
