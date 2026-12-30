// SPDX-License-Identifier: GPL-3.0-only
// Usage: swift Apple/draw-icons.swift
//
// Draws the apps' icons into Apple/App/Assets.xcassets: the one picture an iPhone and an iPad take, and
// for an Apple TV the layers of its icon and the picture at the top of its screen.
//
// The mark is the one of the Android app and of the helper: a waveform, and beside it a dot with two
// arcs, which is the cue sent over the air. The numbers are those of
// Android/app/src/main/res/drawable/ic_launcher_mark.xml and of Packaging/draw-icon.swift, on the same
// grid of 72 by 72. A change to one is a change to all three.
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let assets = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("App/Assets.xcassets")

func color(_ rgb: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
}

/// The dark blue of RateCue's icon, from edge to edge.
func ground(_ context: CGContext, _ size: CGSize) {
    let gradient = CGGradient(colorsSpace: space, colors: [color(0x15236B), color(0x0B185C), color(0x030935)] as CFArray, locations: [0, 0.4, 1])!
    context.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
}

/// The mark, `side` across, about the middle of the picture. The y axis goes down.
func mark(_ context: CGContext, _ size: CGSize, side: CGFloat) {
    context.saveGState()
    context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
    context.scaleBy(x: side / 72, y: side / 72)

    // The waveform: seven bars with round ends, 3.4 wide and 2.1 apart, about the middle line at 36.
    context.saveGState()
    for (index, height) in [6, 15, 26, 38, 26, 15, 6].enumerated() {
        let bar = CGRect(x: 6 + 5.5 * CGFloat(index), y: 36 - CGFloat(height) / 2, width: 3.4, height: CGFloat(height))
        context.addPath(CGPath(roundedRect: bar, cornerWidth: 1.7, cornerHeight: 1.7, transform: nil))
    }
    context.clip()
    let wave = CGGradient(colorsSpace: space, colors: [color(0x2FFAFE), color(0x00D6FE)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(wave, start: CGPoint(x: 0, y: 17), end: CGPoint(x: 0, y: 55), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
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
    context.restoreGState()
}

func write(_ path: String, _ width: Int, _ height: Int, opaque: Bool, _ draw: (CGContext, CGSize) -> Void) throws {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : .premultipliedLast).rawValue)!
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 1, y: -1)
    draw(context, CGSize(width: width, height: height))
    let file = assets.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let picture = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(picture, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(picture) else { throw CocoaError(.fileWriteUnknown) }
}

func contents(_ path: String, _ fields: [String: Any]) throws {
    let file = assets.appendingPathComponent(path).appendingPathComponent("Contents.json")
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    let all = fields.merging(["info": ["author": "xcode", "version": 1]]) { $1 }
    try JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: file)
}

try contents("", [:])

// iPhone and iPad: one picture without a clear corner. The system cuts its own shape.
try write("AppIcon.appiconset/icon.png", 1024, 1024, opaque: true) { ground($0, $1); mark($0, $1, side: $1.width * 0.92) }
try contents("AppIcon.appiconset", ["images": [["filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]])

// Apple TV: an icon of two layers, which move against each other as the icon is looked at.
let brand = "TV Icon.brandassets"
func stack(_ name: String, _ width: Int, _ height: Int, scales: [Int]) throws {
    try contents("\(brand)/\(name).imagestack", ["layers": [["filename": "Front.imagestacklayer"], ["filename": "Back.imagestacklayer"]]])
    for layer in ["Front", "Back"] {
        let folder = "\(brand)/\(name).imagestack/\(layer).imagestacklayer"
        try contents(folder, [:])
        for scale in scales {
            try write("\(folder)/Content.imageset/\(layer.lowercased())@\(scale)x.png", width * scale, height * scale, opaque: layer == "Back") {
                if layer == "Back" { ground($0, $1) } else { mark($0, $1, side: $1.height * 1.02) }
            }
        }
        try contents("\(folder)/Content.imageset", ["images": scales.map { ["filename": "\(layer.lowercased())@\($0)x.png", "idiom": "tv", "scale": "\($0)x"] }])
    }
}
try stack("App Icon", 400, 240, scales: [1, 2])
try stack("App Icon - App Store", 1280, 768, scales: [1])
for (name, width) in [("Top Shelf Image", 1920), ("Top Shelf Image Wide", 2320)] {
    for scale in [1, 2] {
        try write("\(brand)/\(name).imageset/shelf@\(scale)x.png", width * scale, 720 * scale, opaque: true) { ground($0, $1); mark($0, $1, side: $1.height * 0.9) }
    }
    try contents("\(brand)/\(name).imageset", ["images": [1, 2].map { ["filename": "shelf@\($0)x.png", "idiom": "tv", "scale": "\($0)x"] }])
}
try contents(brand, ["assets": [
    ["filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"],
    ["filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"],
    ["filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"],
    ["filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"]
]])
