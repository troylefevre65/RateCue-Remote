# Contributing to RateCue Remote

I make this for my own Hi-Fi, and anybody may read it, use it and change it. **What helps me most is a report of what went wrong for you:** [the notes for the first beta](BETA-NOTES.md#when-something-is-wrong) say how to write one, and what to leave out of it. Something that lets a stranger in, or that leaves your home unasked, is reported [privately](.github/SECURITY.md).

**Features are locked until the first beta is out.** Until then a change mends a fault, or a page. [The first beta](BETA.md#after-the-lock) has the rule. An idea for something new is welcome as [an issue](https://github.com/troylefevre65/RateCue-Remote/issues/new/choose), and waits until after it.

## Making a change

1. Create a topic branch: `git switch -c your-topic`.
2. Add a test that fails without your change. Where no test can show it, say what you did and what you saw.
3. Run the check of each part that you changed, from the root of the repository. GitHub runs none of them by itself.

   | Part | Its check | What it needs |
   | --- | --- | --- |
   | The helper: `Helper/` and `Packaging/` | `sh Scripts/check.sh` | A Mac with macOS 15 or later, and Swift 6 |
   | The app for Android: `Android/` | `cd Android && ./gradlew build` | [A JDK and the Android SDK](Android/README.md), on any system |
   | The app for iPhone, iPad and Apple TV: `Apple/` | `sh Apple/check.sh` | A Mac with Xcode 27.3 |
   | `Protocol/` | All three, since the tests of every part read it | |

   No check needs Music, RateCue, a DAC or a device, and none makes a sound.
4. Open a pull request. Say what the change is for, what you checked, and what you have not seen. Keep what has nothing to do with it in a pull request of its own.

## What belongs together

- **What the helper and an app say to each other** is in [PROTOCOL.md](PROTOCOL.md), with an example of each message in `Protocol/fixtures/`. A change there changes the page, the examples and every part that they touch, in one pull request. An app from before the change has to go on working with a new helper, and the other way round.
- **What both apps do in the same way** is in [`Protocol/rules/`](Protocol/rules/README.md), as examples that both apps' tests read. A rule is changed there first, and then in both apps.
- **What a listener sees** is told in the pages for listeners too: [INSTALL.md](INSTALL.md), [BETA-NOTES.md](BETA-NOTES.md), and the page of the app.

[The README](README.md#where-things-go) has where each part lives.

## What a change must keep

[The specification](SPECIFICATION.md#7-security-and-privacy-boundaries) has the boundaries in full. In short:

- The helper serves the home network alone, and nobody who is not paired.
- Nothing new leaves the home without the listener's yes, and what leaves it is named in the notes.
- A remote changes two things in the library, the star and a track added to a playlist, and neither unasked.
- Nothing makes the music louder unasked.
- What RateCue only estimates is never shown as confirmed.

**Say what was seen apart from what was thought.** "It may help" is a reason. "It helped" wants the device, the date and the version. A test with a made-up Music is no trial with the real one.

**Leave out of every file, picture and report:** names, addresses, tokens, keys, serial numbers, and what is in anybody's library. The tests have made-up tracks and artists. A song's lyrics stand in no test and on no page: the lines there are made up too.

## License

Contributions use the repository's [GPL-3.0-only license](LICENSE). Submit only what you have the right to license, and keep the names and notices of others with what is theirs. [NOTICE](NOTICE) has the attributions and trademarks.
