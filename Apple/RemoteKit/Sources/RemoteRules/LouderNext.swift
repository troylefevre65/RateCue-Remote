// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What is asked before a song is put next, since that can make the music louder at once.
///
/// Music turns tracks of a station down by itself, and a song put next ends that for the track that plays too. Music's log has it twice, by
/// 4.7 dB and by 2.7. From a track at 32%, the lowest level seen, it would be 9.9 dB by arithmetic, and at a high volume that is a risk to
/// speakers and ears. The owner asked for the question on Dec 27, 2026. When it is asked and in which words is the same with every remote:
/// `Protocol/rules/louder-next.json` has the examples.
public enum LouderNext {
    public struct Question: Equatable, Sendable {
        /// By how much the music gets louder, in whole decibels. Nil where nobody knows.
        public let rise: Int?
        public let title: String
        public let words: String
    }

    /// The two ways on. The first sends nothing, and is the one for whoever does not choose.
    public static let answers = ["Cancel", "Put it next"]
    /// The least rise that is asked about, in decibels.
    static let asksFrom = 1.0

    /// Nil where the song can go to the helper at once.
    public static func asks(_ state: RemoteState) -> Question? {
        // With no track there is nothing to put the song after, and the helper says so.
        guard state.music.running, state.music.player != .stopped else { return nil }
        let isPaused = state.music.player == .paused
        let ending = "Turn your amplifier down first."
        guard let level = state.music.soundCheckLevel, level > 0 else {
            guard state.music.station else { return nil }
            return Question(rise: nil, title: "This may make the music louder", words: """
                Music can turn a station's tracks down, and putting a song next ends that at once. How much louder this one would get is not \
                known here. \(ending)
                """)
        }
        let rise = 20 * log10(100 / Double(level))
        guard rise >= asksFrom else { return nil }
        let whole = Int(rise.rounded())
        // Nobody has seen how a paused track goes on after it.
        return isPaused
            ? Question(rise: whole, title: "This may make the music louder", words: """
                Music has this track at \(level)%. Putting a song next may make it about \(whole) dB louder once it goes on. \(ending)
                """)
            : Question(rise: whole, title: "This will make the music louder", words: """
                Music is playing this track at \(level)%. Putting a song next makes it about \(whole) dB louder at once. \(ending)
                """)
    }

    /// What is asked once more when the listener chose to go on, since another track may play by then. Nil where what was `said` still
    /// covers it.
    public static func asksAgain(_ state: RemoteState, said: Question) -> Question? {
        guard let now = asks(state), now.rise != said.rise else { return nil }
        guard let rise = now.rise, let before = said.rise else { return now }
        return rise > before ? now : nil
    }
}
