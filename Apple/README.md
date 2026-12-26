# The app for iPhone, iPad and Apple TV

The remote itself, on Apple's own devices. It is to do what [the Android app](../Android/README.md) does on a phone and on a tablet: pair with the helper, show what plays with the format as RateCue reports it, control Music, search Apple Music and the library on the Mac, go through the library's lists and the playlists, choose what plays, and show Up Next. It speaks [the protocol](../PROTOCOL.md) as it stands.

**It is being made, and is not released.** The owner asked for it on the evening of Dec 25, 2026. [Pull request 32](https://github.com/troylefevre65/RateCue-Remote/pull/32) has who does what and how it stands, and [the plan](../PLAN.md#m8-the-apps-for-iphone-ipad-and-apple-tv) has what was found out on the way.

**How it gets onto a device is not settled.** It is no file to download and open, as the Android app is.

## One app for the three

One Xcode project with one target makes one app, in SwiftUI, from **iOS 15 and tvOS 15** on. Xcode 27 builds for none older, and an old iPhone or iPad that is kept as a remote is what the app is for.

| | iPhone | iPad | Apple TV |
| --- | --- | --- | --- |
| **What is seen** | The library or Now Playing, one at a time | Both, where the window has room for both | Tabs across the top, and Now Playing comes first |
| **Paired by** | The QR code, or the six digits typed | The same | The six digits typed |
| **Driven by** | A finger | A finger | The arrows, a click and Play/Pause of its remote |

- **The window's size decides** how the library and Now Playing share an iPad, and not the kind of device. The rule is the Android tablet's, in `Arrangement`.
- **The words and the colors are the Android app's,** so that two remotes of one Mac say and show the same.
- **On an Apple TV the position in the track is moved by fifteen seconds,** back or on, since there is no finger to draw it with. Clicks that follow one another are gathered, and the place is asked for once.
- **Let go at its far end, the position's bar goes on to the next track,** as Music does there, and after the last one the music ends. It is the same on Android, and two tests in each app hold it.
- **It is connected only while it is on the screen.** When the app is left the connection ends, and when it is opened again it is made anew.
- **It connects to the helper on the home network and to nothing else.** What Apple Music, Apple's search service or GitHub have to say comes from the helper.

## What is where

```
Apple/
  RateCueRemote.xcodeproj   the one project
  App/                      the screens
    RemoteApp.swift         where the app begins
    Shared/                 what the three devices have in common: the lists, an album, pairing, Settings,
                            Up Next, and the parts Now Playing is made of
    Pocket/                 iPhone and iPad: the library and Now Playing, and the camera
    Television/             Apple TV: its tabs, and Now Playing across a room
    PrivacyInfo.xcprivacy   what the app declares to Apple that it uses of a device, and why
  RemoteKit/                a Swift package with everything below the screens
  draw-icons.swift          draws the icons, from the measures of the Android app's and the helper's
```

**RemoteKit has three targets, each resting on the one before:**

| Target | What goes in | On Android |
| --- | --- | --- |
| `RemoteRules` | The protocol's messages, the state, the session, and every rule: what is asked for and when, which answer still counts, what is said in words. It has no input or output. Its connection and its clock are handed to it | `core` |
| `RemoteLink` | What touches the device: the connection, the helpers found on the network, the keychain | `link` |
| `RemoteModel` | `Controller`, which every screen shows and asks of. Pairing as a person goes through it. The pictures, and what is kept of them on the device | in `app` |

A screen draws what the controller has and decides nothing. So most of the app is tested on a Mac, with no simulator.

**Some of the system's functions need a reason in `PrivacyInfo.xcprivacy`,** and [Apple's list](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api) says which. The app uses two kinds: the user defaults, and the dates of files. Without them App Store Connect refuses a build, and TestFlight gets its builds from there. A new use of such a function is declared there too.

**The rules are the Android app's, in Swift.** [`Protocol/rules`](../Protocol/rules/README.md) has examples of the ones both apps have, and the tests of both read them. A rule that changes is changed there too, and the other app's test fails until it follows. One rule is another on purpose: here a list is as long from the start as it is in the library, and its lines come for the places in sight. SwiftUI's list loses its place when lines are put before the first.

**The connection** is Network.framework's WebSocket, over TLS 1.2 or later. It takes the certificate the pairing gave, by its SHA-256, and no other, and it sees that certificate anew at every connection. The helper is found by Bonjour, and an address that is not on a home network is not tried, whoever names it.

## Build and test

With Xcode 27.3, from the top of the repository:

```sh
sh Apple/check.sh                              # both of what follows, for real devices, and nothing is signed
swift test --package-path Apple/RemoteKit      # the package's tests: no simulator, no helper, no Music
xcodebuild -project Apple/RateCueRemote.xcodeproj -scheme "RateCue Remote" \
    -destination "generic/platform=iOS Simulator" build     # and "generic/platform=tvOS Simulator"
```

`Scripts/check.sh` is the helper's, and does none of these. A simulator uses its Mac's network, so the app in it finds a helper on the home network by itself.

## What was seen, and what was not

As of the evening of Dec 25, 2026.

- **The tests pass,** 615 of them, and all but the newest three at two Macs.
- **In simulators of an iPhone, an iPhone SE, an iPad mini, a 13-inch iPad and an Apple TV,** all with version 27.3, the app was gone through against a helper with a made-up Music: pairing by a link and by the typed code, Now Playing, the star and Add to playlist, Up Next, the start page, a search, an album, the library's lists, and what it says when Music is closed, RateCue is not running or the helper refuses.
- **With a made-up library of 30,036 songs** the list of them opens within a second, and a letter takes about one.
- **Apple's accessibility audit** was run on each of the iPhone's screens, in the dark and in the light look, and on the Apple TV's tabs. Every control has a name and room for a finger. What is read stands out from its ground by 4.4 to 1 at the least, measured on pictures of the screens. The hint in a search field and the headings of a form are the system's own and stand out less.
- **A line that is not to be tapped says why, and those words are not dimmed with it.** "It has no tracks to play." and "Music has no file for it." stand out by 8.7 to 1 on the iPhone in the dark look and by 6.3 in the light one, by 9.1 on the iPad and by 7 on the Apple TV, both in the dark look. The PC's session saw on Android that they had been the hardest thing in the app to read. Here the system had dimmed them once more, down to 2.8 to 1, as it does with everything in a button or a link that is off. What is beside the title stays dimmed, such as "0 tracks".
- **With the released helper 0.3.10 and the real Music,** all of `RemoteKit` was tried at the Hi-Fi Mac in a program with no screen, and nothing was amiss. [The plan](../PLAN.md#m8-the-apps-for-iphone-ipad-and-apple-tv) has what that covered.
- **A track far down is gone to in one step** where the helper does so, which it does [since Dec 26](../PLAN.md#straight-to-a-chosen-track). In the iPhone simulator, with that helper and the made-up Music, the sixth track of an album played 1.5 seconds after the tap: "Opening the album…", "Starting…", "Playing.", with no skip between. The eighth of a playlist's twelve took half a second, and Up Next had the four after it. Where that Music went to another track, "Opening the album…" was said a second time, and then the chosen one played.
- **Not seen:** any of it on a device, and so not the camera, the question whether the app may use the local network, or a device's own keychain. A system older than 27.3. VoiceOver, which is written for and was not listened to.
