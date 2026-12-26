// SPDX-License-Identifier: GPL-3.0-only
import CoreGraphics
import Foundation
import ImageIO
import RemoteRules

/// A picture as it came from the helper, and as it is drawn.
public struct Picture: Equatable {
    public let image: CGImage
    let bytes: Data
    /// What tells one picture from another: a number made of its bytes, the same in every run of the app.
    public let mark: Int

    /// Nil for what is no picture. It is made ready to draw here, off the screen's queue, so that drawing
    /// it the first time holds nothing up.
    init?(_ bytes: Data) {
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { return nil }
        self.image = image
        self.bytes = bytes
        mark = KeptPicture.mark(of: bytes)
    }

    public static func == (one: Picture, other: Picture) -> Bool { one.mark == other.mark && one.bytes.count == other.bytes.count }

    /// Some points of the picture, spread over it, each as 0xAARRGGBB: what the ground's color is made of.
    public var points: [Int] {
        let side = 16
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { memory -> Bool in
            guard let context = CGContext(
                data: memory.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        return stride(from: 0, to: pixels.count, by: 4).map { at in
            let alpha = Int(pixels[at + 3])
            // Each part was drawn times the alpha.
            func part(_ index: Int) -> Int { alpha == 0 ? 0 : min(255, Int(pixels[at + index]) * 255 / alpha) }
            return alpha << 24 | part(0) << 16 | part(1) << 8 | part(2)
        }
    }
}

/// The files the app keeps in its caches, which the system may empty. Each is of one helper, and goes with
/// the pairing. Writing is done off the screen's queue, one at a time and whole or not at all.
final class Keeper {
    let folder: URL
    private let queue = DispatchQueue(label: "org.ratecue.remote.keeper", qos: .utility)

    init(folder: URL) { self.folder = folder }

    /// Nil for a file that is not there, or is larger than the app writes it.
    func read(_ name: String, most: Int) -> Data? {
        let url = folder.appendingPathComponent(name)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= most else { return nil }
        return try? Data(contentsOf: url)
    }

    func write(_ data: Data, to name: String) {
        let (folder, url) = (folder, folder.appendingPathComponent(name))
        queue.async {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
    }

    func remove(_ name: String) {
        let url = folder.appendingPathComponent(name)
        queue.async { try? FileManager.default.removeItem(at: url) }
    }

    /// Has something done after what was asked before it.
    func then(_ work: @escaping () -> Void) { queue.async(execute: work) }
}
