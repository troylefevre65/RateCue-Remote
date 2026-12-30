// SPDX-License-Identifier: GPL-3.0-only

/// A finger's move across the picture, to the next track or to the one before. It goes far more across than up or down, and is
/// still moving as the finger is lifted. A finger that came to rest has thought better of it, however far it went, and so has one that
/// was on its way back.
///
/// Android says how fast a finger was, and takes one from 50 dp a second on. Here the system says how far it would have gone on. In a
/// simulator that was up to 8 points at 60 points a second, 13 at 100, about 40 at 300 and 280 at 1,500, for a short move and a wide one.
public enum Sweep: Equatable, Sendable {
    case toNext, toPrevious

    /// In points. A shorter move is a touch in passing.
    static let least = 56.0
    /// In points. A finger that would not have gone on as far as this was at rest.
    static let goesOn = 12.0

    /// What a move was that went `across` to the right and `down`, and would have gone on to the right by `on`. Nil where it was no sweep.
    public init?(across: Double, down: Double, on: Double) {
        guard abs(across) >= Self.least, abs(across) >= 2 * abs(down), abs(on) >= Self.goesOn, (on < 0) == (across < 0) else { return nil }
        self = across < 0 ? .toNext : .toPrevious
    }
}
