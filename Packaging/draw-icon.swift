// SPDX-License-Identifier: GPL-3.0-only
// Usage: swift Packaging/draw-icon.swift <folder>.iconset
//
// Draws the helper's icon into that folder, in seven sizes. build-helper.sh makes the .icns of them.
//
// The mark is the one of the phone's app: a waveform, and beside it a dot with two arcs, which is the
// cue sent over the air. The app's drawing has the same numbers, on the same grid of 72 by 72, in
// Android/app/src/main/res/drawable/ic_launcher_mark.xml. A change to the one is a change to both.
//
// macOS 27 sets a picture on a grey tile when it does not take its shape for an app's icon. So the
// grid is the tile of a Mac's icon here: 824 of 1024 across, with a clear margin around it. And the
// smallest sizes are left out: the pictures an .icns can hold for 16 and 32 points at one pixel to the
// point are set on a grey tile whatever their shape. Without them macOS scales a larger one down.
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ rgb: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
}

func icon(pixels: Int) -> CGImage {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // From here on in the grid's own units, with its origin at the tile's top left.
    let side = CGFloat(pixels)
    context.translateBy(x: side * 100 / 1024, y: side * 924 / 1024)
    context.scaleBy(x: side * 824 / 1024 / 72, y: -side * 824 / 1024 / 72)

    func fill(from top: CGFloat, to foot: CGFloat, _ steps: [(at: CGFloat, rgb: UInt32)]) {
        let gradient = CGGradient(colorsSpace: space, colors: steps.map { color($0.rgb) } as CFArray, locations: steps.map(\.at))!
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: foot),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    // The ground, in the dark blue of RateCue's icon.
    let tile = RoundedRectangle(cornerRadius: 16.2, style: .continuous).path(in: CGRect(x: 0, y: 0, width: 72, height: 72))
    context.addPath(tile.cgPath)
    context.clip()
    fill(from: 0, to: 72, [(0, 0x15236B), (0.4, 0x0B185C), (1, 0x030935)])

    // The waveform: seven bars with round ends, 3.4 wide and 2.1 apart, about the middle line at 36.
    context.saveGState()
    for (index, height) in [6, 15, 26, 38, 26, 15, 6].enumerated() {
        let bar = CGRect(x: 6 + 5.5 * CGFloat(index), y: 36 - CGFloat(height) / 2, width: 3.4, height: CGFloat(height))
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 1.7, cornerHeight: 1.7, transform: nil))
    }
    context.clip()
    fill(from: 17, to: 55, [(0, 0x2FFAFE), (1, 0x00D6FE)])
    context.restoreGState()

    // The dot, and the two arcs about its middle, each to 52 degrees above and below the line.
    let middle = CGPoint(x: 49.4, y: 36)
    context.setFillColor(color(0xFEC130))
    context.fillEllipse(in: CGRect(x: middle.x - 2.8, y: middle.y - 2.8, width: 5.6, height: 5.6))
    context.setStrokeColor(color(0xFEC130))
    context.setLineWidth(2.8)
    context.setLineCap(.round)
    for radius in [9, 15.5] {
        let arc = CGMutablePath()
        arc.addArc(center: middle, radius: radius, startAngle: -52 * .pi / 180, endAngle: 52 * .pi / 180, clockwise: false)
        context.addPath(arc)
        context.strokePath()
    }
    return context.makeImage()!
}

func fail(_ words: String) -> Never {
    FileHandle.standardError.write(Data((words + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2, CommandLine.arguments[1].hasSuffix(".iconset") else {
    fail("Usage: swift Packaging/draw-icon.swift <folder>.iconset")
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (name, pixels) in [("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
                       ("512x512", 512), ("512x512@2x", 1024)] {
    let file = folder.appendingPathComponent("icon_\(name).png")
    guard let picture = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("The icon could not be written to \(file.path).")
    }
    CGImageDestinationAddImage(picture, icon(pixels: pixels), nil)
    guard CGImageDestinationFinalize(picture) else { fail("The icon could not be written to \(file.path).") }
}
