# Examples of the rules the apps share

The app for Android has its rules in Kotlin, in `Android/core`. The apps for iPhone, iPad and Apple TV have the same rules in Swift, in `Apple/RemoteKit`. Each rule here is written as examples: what goes in, and what has to come out. The tests of both read these files, so a rule that is changed in one and not in the other fails a test.

`fixtures`, beside this folder, has the messages between the helper and an app. These are about what an app does with them. The helper's tests read two of them: `typed-code.json`, since the helper shows what an app is to know it by, and `louder-next.json`, since its command-line remote asks the same.

| File | What it is about |
| --- | --- |
| `says.json` | What an app says in words, on the screen and to whoever has it read out, and the sentences that never change |
| `format-words.json` | A format as RateCue writes it, a position and a length, as they are written and as they are read out |
| `loudness.json` | How a track was mastered, where that is to be called out, and how many of its bits reach the device |
| `up-next-page.json` | The opened list of Up Next, what stands in its place, and a track's place in it |
| `start-page.json` | The start page, and when it asks for the playlists |
| `arrangement.json` | How the library and Now Playing share a window |
| `backdrop.json` | The colour behind Now Playing |
| `home-network.json` | Which addresses an app goes to |
| `typed-code.json` | The digits a person types to pair, and which helper they name |
| `helper-clock.json` | What the helper's clock reads, for a remote that is connected for days and whose own clock runs faster or slower |
| `seek-watch.json` | What the bar shows after the position was let go, until the helper's state has it |
| `state-watch.json` | How long a track stays on show when a look at Music has failed |
| `device-watch.json` | Whether the device has the track's format, in RateCue's words, and what is seen without a tap where it has not, as the listener chose |
| `playing-line.json` | Which line of a list is the track that plays |
| `presentation-watch.json` | Presentation Mode: how long the screen is kept on, and when what plays is shown alone |
| `louder-next.json` | What is asked before a song is put next, where that makes the music louder at once |
| `second-tap.json` | Which tap does nothing: the second half of the one before it, where that has put something else under the finger, and one that was on its way there as something changed by itself |

## How a file is read

- **`cases`** has one example to a line. `of` names what is asked of the rule, `given` has what goes in, and `gives` what has to come out. `why` is there where an example does not explain itself.
- **What the helper sends is written as the helper sends it,** with only the parts that matter to the example. It is to be read by the code that reads the helper's messages.
- **Null is nothing:** no words, no colour, no address. A field that is not there and one that is null are the same.
- **`about`** says what else there is to know of a file, such as how close a colour has to come.
- **Every kind of example in a file is to be known to the tests that read it.** One that a test does not know is a rule that was added, and fails there until it is carried over.

## How a rule is changed

1. Change it on one side, with its test.
2. On the Kotlin side, `./gradlew :core:test --tests '*RuleExamplesTests*' -PwriteRules` in `Android` writes what the rules give now into these files. Read what has changed there before it is committed: an example says what is right, and not merely what is. From the Swift side, change `gives` by hand.
3. Say so on the page the sessions share. The other side's test fails until it follows.

Every title, name and address in these files is made up or kept for examples.
