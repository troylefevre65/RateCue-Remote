# The app for iPhone, iPad and Apple TV

The remote itself, on Apple's own devices. It is to do what [the Android app](../Android/README.md) does on a phone and on a tablet: pair with the helper, show what plays with the format as RateCue reports it, control Music, search Apple Music and the library on the Mac, go through the library's lists and the playlists, choose what plays, and show Up Next. It speaks [the protocol](../PROTOCOL.md) as it stands.

**It is being made, and is not released.** The owner asked for it on the evening of Dec 25, 2026. [Pull request 32](https://github.com/troylefevre65/RateCue-Remote/pull/32) has who does what and how it stands, and [the plan](../PLAN.md#m8-the-apps-for-iphone-ipad-and-apple-tv) has what was found out on the way.

**It is on no device yet.** It is no file to download and open, as the Android app is. [How it gets onto a device](#how-it-gets-onto-a-device) has the ways there are, and the one the owner chose.

## One app for the three

One Xcode project with one target makes one app, in SwiftUI, from **iOS 15.2 and tvOS 15.2** on. An old iPhone or iPad that is kept as a remote is what the app is for, and Xcode 27 builds for nothing older than 15. In 15.0 and 15.1 a list takes no notice of a bar that lies over its foot, and an alert may come without its words, by [Apple's release notes](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-15_2-release-notes). What runs 15.0 runs 15.2 as well.

| | iPhone | iPad | Apple TV |
| --- | --- | --- | --- |
| **What is seen** | The library or Now Playing, one at a time | Both, where the window has room for both | Tabs across the top, and Now Playing comes first |
| **Paired by** | The QR code, or the six digits typed | The same | The six digits typed |
| **Driven by** | A finger | A finger | The arrows, a click and Play/Pause of its remote |

- **The window's size decides** how the library and Now Playing share an iPad, and not the kind of device. The rule is the Android tablet's, in `Arrangement`.
- **The words and the colors are the Android app's,** so that two remotes of one Mac say and show the same.
- **On an Apple TV the position in the track is moved by fifteen seconds,** back or on, since there is no finger to draw it with. Clicks that follow one another are gathered, and the place is asked for once.
- **Let go at its far end, the position's bar goes on to the next track,** as Music does there, and after the last one the music ends. It is the same on Android, and two tests in each app hold it.
- **What Music turns the track down or up to by itself stands right after the format,** as `↓58%` or `↑129%`. Music evens out how loud the tracks of a station are, with Sound Check off in its settings too, and its volume slider does not show it. It has a color of its own, violet, which is RateCue's for it in the Mac's menu bar: green and amber say how sure the format is, and the slider below 100% is a notice with a button that puts it back. A tap on the format says what it is, as on Android, and on an Apple TV those words are always there. Nothing stands there at 100%, and nothing while Music does not play. Settings has the number at 100% too. It takes RateCue 0.11.0 and helper 0.3.14 at the Mac: earlier ones do not say it.
- **Whether the DAC has the track's own format is said in RateCue's words,** those of the **Status** line in its menu, behind the tap on the format and in Settings. The app compares no formats itself, since the two may differ on purpose. Where RateCue does not mean them to, its words stand in plain view as well, as a notice, once that has been so for five seconds: at a change of track it may be so for a moment. A pause has the five seconds begin anew. There is no such notice where RateCue is not set to switch the device. The rule is `DeviceWatch`, and both apps have it. It takes a RateCue after 0.11.0 and a helper after 0.3.14.
- **Before each notice stands a warning's mark,** a triangle in the red that RateCue has for what the listener can put right.
- **It has one window on an iPad.** A second would show the same library and the same Now Playing, and what is done in the one would change the other under a finger.
- **It is connected only while it is on the screen.** When the app is left the connection ends, and when it is opened again it is made anew.
- **It goes on where it was left.** The system ends an app that is out of sight for a while. Opened again, the app has the same in front: Now Playing or the library, which of its lists, the words, and Songs, Albums or Artists. It searches for them anew. An album or a list that was open is to be opened again. An app that fell while it was on show begins with Now Playing, and so does one that was put away in the app switcher. An iPad or an Apple TV may go on all the same where the app was asleep by then, since it tells nobody.
- **What a search finds lies over the start page.** Once the words are taken back, the start page is where it was left, as on Android. On an Apple TV the letters stand over the list, so it is at its top whenever somebody types.
- **Of two editions of one name, each says which it is,** as [on Android](../Android/README.md): an E in a small frame after the name of an explicit song or album, and "Clean version" before the artist of the other. A helper up to 0.3.13 does not say which is which, and nothing is marked then.
- **What an answer did not have yet comes by itself.** Apple's search leaves out every explicit song. A helper from 0.3.14 on [looks for them](../PROTOCOL.md#explicit-songs-and-clean-ones), and may answer before it had the time to. The app sends the same search again then, when the helper says to, three times at the most and without a word. It does so only while the same words are in the field and the list is in front.
- **Such lines come in at the top, so a list takes them only while it rests there,** and on an Apple TV only while no line has the focus. Whoever reads further down has nothing move under the finger, and finds them on the way back up. For 0.4 seconds after they came a tap does nothing, since it was meant for what stood there before.
- **A cover that the helper puts off,** because it has searched too often a moment ago, is asked for again when the helper says to. Its place stays plain until then. The helper may have to look for the covers of Up Next's lines, one after the other, so the app waits 30 seconds for a cover before it gives up, where it was 13.
- **A Music that is closed on the Mac can be opened from here.** "Open Music" stands under the words that say Music is not open, and in the bar at the foot of the library, which says so to somebody who has just tapped a song. The owner asked for it on Dec 26, 2026: at a Mac with no screen nobody opens Music for a listener with a remote. It plays nothing, and a song that was refused is not sent again. It is there with a helper that says it can do it, and with an older one the words stand alone. For the first three minutes a Music that does not answer yet is said to be starting. The rule is `OpenWatch`, and both apps have it.
- **It connects to the helper on the home network and to nothing else.** What Apple Music, Apple's search service or GitHub have to say comes from the helper.
- **It says so when the device is not on Wi-Fi,** in the Android app's words, and does not read then as if the Mac were off. A phone on mobile data alone asks nobody for the helper. A cable counts as Wi-Fi does, which an Apple TV may have.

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

**The connection** is Network.framework's WebSocket, over TLS 1.2 or later. It takes the certificate the pairing gave, by its SHA-256, and no other, and it sees that certificate anew at every connection. The helper is found by Bonjour, and an address that is not on a home network is not tried, whoever names it. The system asks the person once whether the app may use the home network, and [may refuse a look before that is answered](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy): the app then looks anew as soon as it is in hand again.

**The camera** draws the QR code larger where its lens is sharp only from further off. The main camera of a large new iPhone is, from some 20 to 24 cm on, and there the code on a MacBook's display is small. `Scanning` works the zoom out from the lens, in the way of [Apple's sample](https://developer.apple.com/documentation/avfoundation/avcambarcode-detecting-barcodes-and-faces): about 2 for a lens that is sharp from 24 cm on, and none for one that is from 12 cm on.

## Read out by VoiceOver

The rules are [the Android app's](../Android/README.md#read-out-by-a-screen-reader), which its session found with Android's own screen reader, and the words are held to the same examples. VoiceOver does a part of it by itself. What the app adds is in `Aloud` and `Spoken`, and what counts as news is in `News`.

- **A screen can be gone through by its headings:** the names of the track that plays, of a list, an album and an artist, the words over a group, and the steps of a pairing. A line of a list is one thing, with all that stands on it. A length is said as a time, "5 minutes 28 seconds", and digits are said one by one.
- **What is news is read out, and what a screen comes with is not.** News is the track that begins, or why there is none, what becomes of a choice, what a search found, and the connection where something was amiss with it. A track that was just chosen is not said again as it begins. The format is not said when it changes, since it does so more than once with a track. Of steps that follow each other within half a second only the last is said.
- **The position says a time:** "1 minute 38 seconds of 5 minutes 28 seconds". It says nothing by itself while the track plays. A flick moves it by fifteen seconds. On an Apple TV a click on "Fifteen seconds on" does, and the time it has come to is said.
- **The letters of a long list are one thing to be stepped through,** "Go to letter", and come before the lines. It says the letter the list stands at.
- **What opens or closes in another place than under the finger is said:** Up Next, and the star with Add to playlist.
- **Where what was tapped goes, VoiceOver begins at the top of what came in its place,** and says what that is. So it does at each step of a pairing: the camera, the check number, why a code was refused. Once the passcode for Up Next is typed at the Mac, the list is told of.
- **What lies behind is gone past:** the library while Now Playing is over it, and the other way round. Each of the two is a container of its own for that. SwiftUI's `accessibilityHidden(false)` on a screen that is none brings out again whatever is hidden inside it.

## Build and test

With Xcode 27.3, from the top of the repository:

```sh
sh Apple/check.sh                              # both of what follows, for real devices, and nothing is signed
swift test --package-path Apple/RemoteKit      # the package's tests: no simulator, no helper, no Music
xcodebuild -project Apple/RateCueRemote.xcodeproj -scheme "RateCue Remote" \
    -destination "generic/platform=iOS Simulator" build     # and "generic/platform=tvOS Simulator"
```

`Scripts/check.sh` is the helper's, and does none of these. A simulator uses its Mac's network, so the app in it finds a helper on the home network by itself.

## How it gets onto a device

**By TestFlight, at the owner's word of Dec 26, 2026.** Nothing is signed yet and nothing was sent to Apple: the first step is the owner's. These are the ways there are, as Apple's own pages had them the night before.

| Way | Which devices | What it takes | How long it runs |
| --- | --- | --- | --- |
| **TestFlight, for the account's own people,** whom Apple calls internal testers. Apple's TestFlight app gets it over the air, and each new build after it | [iOS and iPadOS 16, tvOS 18](https://apps.apple.com/us/app/testflight/id899247664) and later | A paid developer account, a record of the app at App Store Connect, and a build uploaded there. No cable, and [no Developer Mode](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device) | [90 days](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) for each build |
| **Xcode, which builds it and puts it there** | [iOS, iPadOS and tvOS 17](https://developer.apple.com/support/xcode/) and later, with Xcode 27.3 | The device paired with the Mac and registered with the account, and Developer Mode on an iPhone or an iPad. An Apple TV has no such mode | [7 days](https://developer.apple.com/support/compare-memberships/) with a free Apple Account. How long with a paid one was not found |
| **A file signed for known devices,** put there [with Device Hub or Apple Configurator](https://developer.apple.com/documentation/xcode/distributing-apps-to-your-development-devices) | Whether it reaches iOS 15, which it would be for, was not found | A paid account, and each device registered with it, [100 of each kind in a year](https://developer.apple.com/help/account/devices/devices-overview/) at the most | Not found |
| **The App Store** | All that the app runs on | Apple's review. The app's page there [shows the name](https://developer.apple.com/programs/enroll/) the membership is for | Not looked up |

- **Chosen for the owner's own devices: TestFlight, for the owner's account alone.** At a device it takes Apple's TestFlight app and nothing else, and nobody who is not invited sees the app. A new build has to go up at least every 90 days.
- **What only a person can do for it,** by Apple's pages: make a [key](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api) at App Store Connect, and fill in the form "New App" there once, since [Apple's interface](https://developer.apple.com/documentation/appstoreconnectapi/apps) makes no app's record. "App Manager" with access to certificates and identifiers is the least the key has to be, by [Apple's table of roles](https://developer.apple.com/support/roles/). Then Apple's TestFlight app on each device, and the invitation taken there. The rest is done by scripts on the development Mac: the identifier, the signing, the upload, and the group of the account's own people, which gets every later build by itself. They were tried against a made-up App Store Connect, and never at Apple.
- **For a device that TestFlight does not reach,** which is one with iOS 15 or an Apple TV from before tvOS 18, the way is found out when there is such a device to do it for. The app runs from iOS 15.2 and tvOS 15.2 on.
- **No signed build goes into a release of this repository.** It carries the name on the certificate, and one for known devices carries their identifiers too.
- **Somebody else** builds it from this source with Xcode and an Apple Account of their own, under a bundle identifier of their own.
- **Tried:** the release archive that an upload starts from, for each of the two systems, made at the command line in some 17 seconds each and not signed. The icons, the privacy declaration and the answer on encryption are in it. **Not tried:** the signing, and Apple's own check of an archive, which is asked for with the account.

## What was seen, and what was not

As of the evening of Dec 26, 2026.

- **The tests pass,** 706 of them, in a debug build and in a release build.
- **Somebody who had not written it read all of it,** the code and what Apple says of the parts it uses, and found 14 things. They are mended, and gone through again in simulators where one can show them:
  - What was open in the library closed when another tab was looked at, and the search was made anew. Now an album, its place and what was found are as they were left.
  - One look at Music that came to nothing emptied the screen for a moment and closed the star. Now nothing moves for six seconds, which is more than any helper needs to ask again. After that it says that Music is not answering.
  - The list of playlists and the question about Music's volume went when the device was turned. Now they stay.
  - On the Apple TV the focus was lost at a click on the star, on the mark that has a list read again, and on "Look for updates now". Now it stays there while the Mac is asked, and a playlist that cannot be played can be gone past.
  - After pairing again with an album open, the album was a page that asked for nothing. Now the library begins from its start.
  - Where the app may not use the local network, the words for it were cut off. Now they fit, with the largest letters too, and lead to Settings.
- **Six faults were found as the two apps were held beside each other,** by the PC's list of what the Android app does and by its reading of this one. They are mended, and gone through on an iPhone and an iPad mini:
  - A word was added to a search, and the new results began in the middle, where the list had been left. Now they begin at their top, also where an album lay over the list meanwhile.
  - A tap on a name in the search field marked it as a wrong word and offered others, and the next letter took the place of all of it. Now the letter goes where the tap was.
  - The app began anew when the system had ended it out of sight. Now it goes on, on an Apple TV too. The app's process was ended for it as the system does it. With no helper within reach the list says "Searching…" until the first try has failed, and only then that there is no connection.
  - A search that was on its way was not said to be, after a look at the other list. The answer came all the same. Now "Searching…" stands there until it does. A test holds this one.
  - The app would have begun anew also where the system had only taken its window, to have the memory, and not the listener. Now it goes by whether the app was told that it ends, and by which window it is in. Left, ended or put away in six ways and opened again, an iPhone was right in all of 27 rounds. An iPad mini was in 23 of 29, and in the others it went on with an app that was asleep or already ended as it was put away. A simulator does not take a window for the memory, so that is held by reading alone.
  - Settings came back further up than it was left, after any time out of sight, since its list was a short one with no connection. Now every line stays and keeps its height, and says that its value is not known. No old value is shown, nor is one among what VoiceOver goes through. That was seen with the Home Screen between, from the list's end, and with a helper that fell silent.
- **An Apple TV puts the focus on the first line in sight** when the app comes back from the Home Screen, in Settings and in every other list. A list in an app made for this trial alone, in which nothing changes, does the same there, so it is left as it is.
- **What the app asks stays open when an iPhone is turned:** the volume, which playlist, and forgetting the helper. How to play a song is asked by iOS's own menu, which the system closes then, as it does in any app.
- **A helper that goes silent and closes nothing,** as when its Mac falls asleep, is said to be out of reach after 8 to 10 seconds, on an iPhone and an Apple TV. When it answers again the app is connected within two seconds, also after 45 seconds of silence.
- **On a device set to Arabic** the screens are as on any other: laid out from the left, with English words and the same digits, on an iPhone and an Apple TV.
- **What VoiceOver is given** was written down by a build made for that alone, on an iPhone, on an iPad mini held both ways and on an Apple TV: every line with its name, its value and its place in the order, and what the app has it say by itself, with the times. That was done for Now Playing, the library, a list with its letters, a search, Up Next with its passcode, a pairing by a link and by a typed code, a wrong code, Settings, Music closed and opened again, and a helper that was silent for 14 seconds. It showed these, which are mended:
  - With no track the position's bar was read out, where nobody sees it, and so was a heading with no name.
  - Every step of a choice was said, three of them within half a second. VoiceOver would have been at the first when the track played.
  - Once the passcode was typed at the Mac, nothing said that the list had come.
  - On the Apple TV shuffle and repeat spoke of a tap.
- **In simulators of an iPhone, an iPhone SE, an iPad mini, a 13-inch iPad and an Apple TV,** all with version 27.3, the app was gone through against a helper with a made-up Music: pairing by a link and by the typed code, Now Playing, the star and Add to playlist, Up Next, the start page, a search, an album, the library's lists, and what it says when Music is closed, RateCue is not running or the helper refuses.
- **"Open Music" was gone through** on an iPhone, an iPhone SE with the largest letters, an 11-inch iPad and an Apple TV, upright and sideways where a device can be turned. A stand-in answered the request at first, since no helper had it yet. Music came after some three seconds and was on show, or macOS did not open it and that was said, or it had not come after 20 seconds and the button could be tapped again. Later that evening the iPhone and the Apple TV were gone through against [the helper's own code for it](https://github.com/troylefevre65/RateCue-Remote/pull/87), with a made-up Music behind it: one that answered after four seconds, one that took 71, as the real one had on the Hi-Fi Mac, one that macOS does not open, and one of which nothing is heard. With a helper that cannot open Music there was no button. On the Apple TV the focus stays on the button meanwhile and is on Play once Music is open. "Opening Music…" stands out by 5.1 to 1 at the least, in both looks. Two things showed that are mended: the words for what is being done were as faint as a button that is off, at 2.6 to 1, and "Music has not opened on the Mac yet." stood for some seconds beside the track of a Music that had come since.
- **With a made-up library of 30,036 songs** the list of them opens within a second, and a letter takes about one.
- **Apple's accessibility audit** was run on each of the iPhone's screens, in the dark and in the light look, and on the Apple TV's tabs. Every control has a name and room for a finger. What is read stands out from its ground by 4.4 to 1 at the least, measured on pictures of the screens. The hint in a search field and the headings of a form are the system's own and stand out less.
- **A line that is not to be tapped says why, and those words are not dimmed with it.** "It has no tracks to play." and "Music has no file for it." stand out by 8.7 to 1 on the iPhone in the dark look and by 6.3 in the light one, by 9.1 and 6.8 on the iPad, and by 7 and 6.4 on the Apple TV. The PC's session saw on Android that they had been the hardest thing in the app to read. Here the system had dimmed them once more, down to 2.8 to 1, as it does with everything in a button or a link that is off. What is beside the title stays dimmed, such as "0 tracks".
- **With the largest letters the device offers,** the names are whole and every control is on the screen: on an iPhone, an iPhone SE and an iPad mini, held upright and sideways, with a warning on show, with Up Next and with the star. Before Dec 26 "Play" was broken inside the word, a name in a list had room for four letters, and with Up Next open the pause button lay below the edge. What is said of the track can be moved where there is no room for it, and it fades out over the controls. The Apple TV has no such sizes.
- **Very large letters that come or go while the app runs** left the search field in an odd state on an iPhone: drawn at its new size, it took a tap in its upper part alone, and once it had been closed an animation in it did not end. That is iOS 27.3's doing, and an app started with such letters is free of it. Since the evening of Dec 26 the library begins from its first screen when such letters come or go, and the search opens at every size.
- **On an iPhone held sideways** the controls stay where they are when a warning comes. Before Dec 26 pause moved down by 34 points, and "Up Next" to the edge of the screen.
- **A phone that folds,** the iPhone Duo: what is open stays open when it is opened out and closed. That was seen for pairing, Now Playing, the start page, the playlists, a playlist's tracks, Up Next, the star and Settings. Opened out and held sideways it has the library and Now Playing side by side.
- **With the released helpers 0.3.10 and 0.3.11 and the real Music,** all of `RemoteKit` was tried at the Hi-Fi Mac in a program with no screen, and nothing was amiss. [The plan](../PLAN.md#m8-the-apps-for-iphone-ipad-and-apple-tv) has what that covered.
- **A track far down is gone to in one step** where the helper does so, which it does [since Dec 26](../PLAN.md#straight-to-a-chosen-track). In the iPhone simulator, with that helper and the made-up Music, the sixth track of an album played 1.5 seconds after the tap: "Opening the album…", "Starting…", "Playing.", with no skip between. The eighth of a playlist's twelve took half a second, and Up Next had the four after it. Where that Music went to another track, "Opening the album…" was said a second time, and then the chosen one played.
- **Pictures made to look as such a camera sees RateCue's code** were read by two of Apple's readers at the Hi-Fi Mac, forty codes at each distance. On a MacBook's display they read 27 and 40 of them from 24 cm without a zoom, and 5 and 31 from 30 cm. With a zoom of 2 they read all of them from both. The figures for the lens were estimated.
- **A sweep across the picture was tried at seven speeds** on an iPhone. A wide one had to be three times as fast as a short one, so that a wide, easy one sprang back. Now each counts whose finger is still moving as it is lifted, as on Android. The rule is `Sweep`. A finger that comes to rest, and one that goes down or aslant, asks for nothing.
- **The start page was moved down, something was searched for, and the words were taken back** on an iPhone, with the largest letters too and with the phone turned meanwhile, and on an iPad mini. Its lines stood where they had stood. Until the evening of Dec 26 it was at its top then. As a search is closed, iOS moves the list down with the bar that comes back over it, by 54 points on the iPhone, and does so when nothing was typed as well. What was found keeps its place while an album of it is open, and while another list is in front. VoiceOver is given nothing of the page that is covered.
- **The marks for the two editions were seen** on an iPhone in a search for songs and for albums, on the page of an explicit album and on that of a clean one, and with the largest letters in a list of albums. On an Apple TV they were seen in a search and on an album's page, and on an iPad mini in a search, in the light look.
- **Explicit songs that came a moment after the answer** were gone through against the helper's own code for them, with Apple's real search and the artists' lists held back for seven seconds. At its top a list had the new lines at once. Moved down it stood still, and had them once it was back at its top: an iPhone and an iPad mini did so. With a line's menu held open while they came, "Play Next" put the held song next. The Apple TV had them at once while the focus was on the letters. With a line in focus nothing moved, also while the focus went down the list, and they came once it was back at the letters.
- **What Music turns a track to was seen** on an iPhone, an iPad mini and an Apple TV, with a made-up RateCue that gave 58, 129 and 100%: beside a format that is confirmed and one that is an estimate, with a notice on show at the same time, with Music paused, in both looks, and with the largest letters, which have it on a second line. It stands out from its ground by 4.8 to 1 at the least. What VoiceOver would say has it once, in words, with the format.
- **Whether the DAC has the track's format was seen** on an iPhone and an Apple TV with a made-up RateCue that said each of its three words: behind the tap, in Settings, and as a notice, which went at a pause and came five seconds after the music went on. The notice was seen on an iPad mini too, held both ways, and the lines behind the tap with the largest letters.
- **The covers of Up Next's lines were seen** with the helper's own code for them and Apple's real search: those of an album of Apple Music's, those of tracks in the made-up library whose album has a number in Apple's store, and the plain place of tracks without one.
- **"This device is not on Wi-Fi" was seen** on an iPhone, with the largest letters too, in a build that was told so: a simulator has the Mac's own network, and that was left on. What the system says of Wi-Fi and of a cable was asked for on the Mac alone.
- **Not seen:** a real helper opening a real Music for it, and the level of a track or the word on the DAC from a real RateCue. Any of it on a device, and so not the camera and what its zoom does, the question whether the app may use the local network, or a device's own keychain. A system older than 27.3, since Xcode 27.3 gave no older simulator at the command line. VoiceOver itself, which does not run in a simulator: nobody has listened to it, nor seen where it goes when a screen comes. An iPad's camera beside another app, which has words of its own. A tap in the moment after lines came by themselves, and a cover that a real helper puts off: tests hold both rules, and nobody has met them.
