// SPDX-License-Identifier: GPL-3.0-only
import Testing
@testable import RemoteRules

@Suite struct BackdropTests {
    private let red = 0xFFC82828
    private let white = 0xFFFFFFFF
    private let black = 0xFF000000

    /// The dim words of each look, which have to be read over the color.
    private let dimOnDark = 0xFFA3ACB8
    private let dimOnLight = 0xFF525C68

    private func contrast(_ one: Int, _ other: Int) -> Double {
        let (a, b) = (Backdrop.lightness(one), Backdrop.lightness(other))
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private func parts(_ color: Int) -> (red: Int, green: Int, blue: Int) { (color >> 16 & 0xFF, color >> 8 & 0xFF, color & 0xFF) }

    @Test func aPictureGivesADeepColorOfItsOwnHueInTheDarkLook() throws {
        let tint = try #require(Backdrop.tint(Array(repeating: red, count: 16), light: false))
        #expect(Backdrop.lightness(tint) <= Backdrop.deepestLight + 0.005)
        #expect(parts(tint).red > parts(tint).green * 2, "Its red leads.")
        #expect(contrast(tint, dimOnDark) >= 4.5, "The dim words stand off it.")
    }

    @Test func aPictureGivesAPaleColorOfItsOwnHueInTheLightLook() throws {
        let tint = try #require(Backdrop.tint(Array(repeating: red, count: 16), light: true))
        #expect(Backdrop.lightness(tint) >= Backdrop.palestDark - 0.005)
        #expect(parts(tint).red > parts(tint).green, "Its red leads.")
        #expect(contrast(tint, dimOnLight) >= 4.5, "The dim words stand off it.")
    }

    @Test func theBrightestPictureAndTheDarkestAreKeptReadableInBothLooks() throws {
        for picture in [white, black, 0xFFFFFF00, 0xFF0000FF, 0xFF808080] {
            let deep = try #require(Backdrop.tint([picture], light: false))
            #expect(contrast(deep, dimOnDark) >= 4.5, "The dark look, of the picture \(parts(picture)).")
            let pale = try #require(Backdrop.tint([picture], light: true))
            #expect(contrast(pale, dimOnLight) >= 4.5, "The light look, of the picture \(parts(picture)).")
        }
    }

    @Test func aDarkPictureIsLeftAsDarkAsItIsAndAGreyOneStaysGrey() throws {
        let dark = 0xFF101418
        #expect(Backdrop.tint([dark, dark], light: false) == dark)
        let grey = parts(try #require(Backdrop.tint([0xFF808080], light: false)))
        #expect(grey.red == grey.green)
        #expect(grey.green == grey.blue)
    }

    @Test func aPictureWithNothingToSeeGivesNoColor() {
        #expect(Backdrop.tint([], light: false) == nil)
        #expect(Backdrop.tint([], light: true) == nil)
        // Points that are clear, or more than half clear, are passed over.
        #expect(Backdrop.tint([0x00FF_FFFF, 0x7FC8_2828], light: false) == nil)
        #expect(Backdrop.tint([0x00FF_FFFF, red], light: false) == Backdrop.tint([red], light: false))
    }

    @Test func aColorBetweenTwoIsTheFirstAtNoneAndTheSecondAtAll() {
        #expect(Backdrop.between(black, white, part: 0) == black)
        #expect(Backdrop.between(black, white, part: 1) == white)
        #expect(Backdrop.between(black, white, part: 0.5) == 0xFF808080)
        #expect(Backdrop.between(black, white, part: 7) == white)
    }

    @Test func musicsRepeatGoesRoundFromNothingToEverythingToTheOneTrack() {
        #expect(MusicRepeat.off.next == .all)
        #expect(MusicRepeat.all.next == .one)
        #expect(MusicRepeat.one.next == .off)
    }
}
