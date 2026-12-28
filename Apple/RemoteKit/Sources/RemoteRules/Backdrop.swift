// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// The color behind Now Playing, taken from the playing track's picture: what the picture is on the
/// whole, made deep enough for the dark look or pale enough for the light one that the words over it
/// read as they do over the plain ground.
///
/// Colors are whole numbers of the form 0xAARRGGBB, and the alpha comes first.
public enum Backdrop {
    /// The dark look's color is no lighter than this. Its dim words then stand off it as 4.5 to 1 or
    /// more.
    public static let deepestLight = 0.045

    /// The light look's color is no darker than this, for the same reason.
    public static let palestDark = 0.65

    /// The color for a picture, from some of its points. Nil for a picture with nothing to see: no points,
    /// or all of them clear. Points that are more than half clear are passed over.
    public static func tint(_ points: [Int], light: Bool) -> Int? {
        let seen = points.filter { $0 >> 24 & 0xFF >= 128 }
        guard !seen.isEmpty else { return nil }
        var (red, green, blue) = (0.0, 0.0, 0.0)
        for point in seen {
            red += linear(point >> 16 & 0xFF)
            green += linear(point >> 8 & 0xFF)
            blue += linear(point & 0xFF)
        }
        red /= Double(seen.count)
        green /= Double(seen.count)
        blue /= Double(seen.count)

        let lightness = lightness(red, green, blue)
        if light {
            // Mixed with white until it is pale enough.
            if lightness < palestDark {
                let white = (palestDark - lightness) / (1 - lightness)
                red += (1 - red) * white
                green += (1 - green) * white
                blue += (1 - blue) * white
            }
        } else if lightness > deepestLight {
            // Made deeper with its hue kept.
            let by = deepestLight / lightness
            red *= by
            green *= by
            blue *= by
        }
        return 0xFF << 24 | shown(red) << 16 | shown(green) << 8 | shown(blue)
    }

    /// How light a color is to the eye, from 0 for black to 1 for white.
    public static func lightness(_ color: Int) -> Double {
        lightness(linear(color >> 16 & 0xFF), linear(color >> 8 & 0xFF), linear(color & 0xFF))
    }

    /// A color part of the way from one to another: 0 gives the first, 1 the second.
    public static func between(_ from: Int, _ to: Int, part: Double) -> Int {
        let share = min(max(part, 0), 1)
        func mixed(_ shift: Int) -> Int {
            let (a, b) = (from >> shift & 0xFF, to >> shift & 0xFF)
            return Int((Double(a) + Double(b - a) * share).rounded())
        }
        return mixed(24) << 24 | mixed(16) << 16 | mixed(8) << 8 | mixed(0)
    }

    private static func lightness(_ red: Double, _ green: Double, _ blue: Double) -> Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }

    /// A part of a color as the light it stands for, from 0 to 1.
    private static func linear(_ part: Int) -> Double {
        let share = Double(part) / 255
        return share <= 0.04045 ? share / 12.92 : pow((share + 0.055) / 1.055, 2.4)
    }

    /// The other way: the light as the part of a color that shows it.
    private static func shown(_ light: Double) -> Int {
        let share = min(max(light, 0), 1)
        let part = share <= 0.0031308 ? share * 12.92 : 1.055 * pow(share, 1 / 2.4) - 0.055
        return Int((part * 255).rounded())
    }
}
