// SPDX-License-Identifier: GPL-3.0-only
import Foundation

/// What a remote asks before it has the helper put a song next, since that can make the music louder at
/// once. The rule is one for all the remotes, with its examples in `Protocol/rules/louder-next.json`. Here
/// it is for `remotectl`.
///
/// Music turns tracks of a station down or up by itself, and a song put next ends that for the track that
/// plays too. Music's log has it twice, on Dec 26, 2026 at the Hi-Fi Mac: from 57.9% to 100% within a
/// second, which is 4.7 dB, and from 72.9% to 100%, which is 2.7. The first was heard. From a track at 32%,
/// the lowest level seen, it would be 9.9 dB by arithmetic, and at a high volume that is a risk to speakers
/// and ears. The owner asked for the question the day after.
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

    /// What is asked before a song is put next, by the state as the helper sends it. Nil where the song can go
    /// to the helper at once.
    public static func asks(_ state: [String: Any]) -> Question? {
        guard let music = state["music"] as? [String: Any], music["running"] as? Bool == true, let player = music["player"] as? String else { return nil }
        // With no track there is nothing to put the song after, and the helper says so.
        guard player != PlayerState.stopped.rawValue else { return nil }
        let isPaused = player == PlayerState.paused.rawValue
        let ending = "Turn your amplifier down first."
        guard let level = music["soundCheckLevel"] as? Int, level > 0 else {
            guard music["station"] as? Bool == true else { return nil }
            return Question(
                rise: nil, title: "This may make the music louder",
                words: "Music can turn a station's tracks down, and putting a song next ends that at once. How much louder this one would get is not known here. \(ending)"
            )
        }
        let rise = 20 * log10(100 / Double(level))
        guard rise >= asksFrom else { return nil }
        let whole = Int(rise.rounded())
        // Nobody has seen how a paused track goes on after it.
        return isPaused
            ? Question(rise: whole, title: "This may make the music louder", words: "Music has this track at \(level)%. Putting a song next may make it about \(whole) dB louder once it goes on. \(ending)")
            : Question(rise: whole, title: "This will make the music louder", words: "Music is playing this track at \(level)%. Putting a song next makes it about \(whole) dB louder at once. \(ending)")
    }

    /// What is asked once more when somebody chose to go on, since another track may play by then. Nil where what
    /// was `said` still covers it.
    public static func asksAgain(_ state: [String: Any], said: Question) -> Question? {
        guard let now = asks(state), now.rise != said.rise else { return nil }
        guard let rise = now.rise, let before = said.rise else { return now }
        return rise > before ? now : nil
    }

    /// Goes through it with somebody who answers each question at once. True has the song put next.
    public static func mayGo(_ state: () throws -> [String: Any], answer: (Question) throws -> Bool) rethrows -> Bool {
        guard var question = asks(try state()) else { return true }
        while try answer(question) {
            guard let again = asksAgain(try state(), said: question) else { return true }
            question = again
        }
        return false
    }
}
