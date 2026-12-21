// SPDX-License-Identifier: GPL-3.0-only
import CoreImage
import Foundation

/// A QR code drawn in a terminal window, for a handset's camera to read at pairing.
public enum QRCode {
    /// The code as rows of modules, true for dark, without a border. Nil when it could not be made.
    public static func modules(for text: String) -> [[Bool]]? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let image = filter.outputImage else { return nil }
        let width = Int(image.extent.width), height = Int(image.extent.height)
        guard width > 0, height > 0, let rendered = CIContext().createCGImage(image, from: image.extent) else { return nil }
        var pixels = [UInt8](repeating: 255, count: width * height)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .none
        context.draw(rendered, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { row in (0..<width).map { pixels[row * width + $0] < 128 } }
    }

    /// The code as text: two rows of modules to a line, black on white whatever the window's colors,
    /// with a border of two modules.
    public static func terminal(_ text: String) -> String? {
        guard let code = modules(for: text), let width = code.first?.count else { return nil }
        let blank = [Bool](repeating: false, count: width + 4)
        var rows = [blank, blank] + code.map { [false, false] + $0 + [false, false] } + [blank, blank]
        if rows.count % 2 == 1 { rows.append(blank) }
        var lines: [String] = []
        for index in stride(from: 0, to: rows.count, by: 2) {
            let line = zip(rows[index], rows[index + 1]).map { top, bottom -> String in
                switch (top, bottom) {
                case (true, true): "█"
                case (true, false): "▀"
                case (false, true): "▄"
                case (false, false): " "
                }
            }.joined()
            lines.append("\u{1B}[30;47m\(line)\u{1B}[0m")
        }
        return lines.joined(separator: "\n")
    }
}
