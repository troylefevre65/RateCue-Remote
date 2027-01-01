# RateCue Remote

**A remote control for Apple Music on a Hi-Fi Mac, with search and the playing format**

RateCue Remote runs Apple Music on the Mac that feeds a Hi-Fi from the listening position. From a phone, a tablet or an Apple TV you play, pause and skip, search Apple Music and your own library, and see the sample rate and bit depth of what is playing, as [RateCue](https://github.com/troylefevre65/RateCue) reports it. A tablet and an Apple TV can show [the lyrics](Apple/README.md#lyrics) as well. It is a companion to RateCue and takes the format from it. It plays no audio itself.

![Five devices with RateCue Remote, all at the same second of the same track: a television, and in front of it an iPad, an iPhone, an Android phone and an Android tablet. Each shows the track's cover, its format, 96 kHz / 24-bit, in green, and the words Dynamic master: −17 LUFS. The iPad and the tablet have a search of Apple Music beside it, and a button for the lyrics.](Apple/Screenshots/devices.jpg)

*The phone and the tablet at the right have the app for Android, which [can be had now](Android/INSTALL.md). The television, the iPad and the iPhone have the one for Apple's devices, which is [being made](Apple/README.md) and is not released. There are more pictures of [the app for Android](Android/README.md#how-it-looks) and of [the app for Apple's devices](Apple/README.md#how-it-looks). Every song, artist and cover in them is made up: [repeat my results](REPEAT-THE-RESULTS.md) says what is real.*

## Getting it

**On the Mac that plays the music,** with macOS 15 or later, two free apps:

1. **RateCue Remote Helper** controls Music for the remotes, which do nothing without it. [Three commands in Terminal](INSTALL.md#the-short-way) install it, on a Mac with Apple silicon.
2. **RateCue** reads the sample rate and bit depth of what plays, and can set the DAC to match. [Download it](https://github.com/troylefevre65/RateCue#get-the-preview), move it to Applications and open it. Then open Music and turn on **Monitor Apple Music** in RateCue's menu, which is off when RateCue is new, and say yes when macOS asks whether RateCue may control Music. Once the Mac's menu bar shows the format of what plays, a remote shows it too. Without RateCue a remote controls Music all the same, and shows no format.

**In your hand, the app,** on the same home network as the Mac: for an Android phone or tablet with Android 6.0 or later. [Its page](Android/INSTALL.md) has how the file is put on the device. The one for iPhone, iPad and Apple TV is [being made](Apple/README.md), and is not released.

**Then pair the two.** Click RateCue in the Mac's menu bar, and choose **RateCue Remote**, then **Pair a Remote…**. In the app tap **Pair with the helper**, and point the camera at the QR code on the Mac or type its twelve digits. [Pair a remote](INSTALL.md#5-pair-a-remote) has the rest, and how it goes without RateCue.

All three are development previews, made for one listener's Hi-Fi and tried there. **[The notes for the first beta](BETA-NOTES.md)** are the page to read before you begin: which versions belong together, what does not work yet, what can make the music louder, and how to report what goes wrong. [What you need](INSTALL.md#what-you-need) says what may be different on another Mac.

## Why

Listening from the chair takes three tools today, and none of them does the whole job.

| Today | Used for | What it cannot do |
| --- | --- | --- |
| Remote Buddy with a Siri Remote, on the big screen | Getting Apple Music playing | Take a search quickly: it is typed on [a keyboard on the screen](https://www.iospirit.com/products/remotebuddy/siri-remote/) with the remote's touch pad. |
| Apple's iTunes Remote app on an iPhone | Play, pause, skip, step back | Search all of Apple Music: it [searches your library](https://apps.apple.com/us/app/itunes-remote/id284417350) alone. Show the sample rate or bit depth. |
| Remote Desktop into the Mac | Searching for a song with a keyboard and mouse | Be used comfortably from the chair |

RateCue Remote is one remote for all three: iTunes Remote's controls, a search of Apple Music, and RateCue's format.

## The pieces

| Piece | What it is | Runs on | Lives in |
| --- | --- | --- | --- |
| **Music** | Apple's player. It does all the playing. | The Hi-Fi Mac | Apple's |
| **RateCue** | Reads the format Music plays and sets the DAC. The helper changes nothing of it. Its menu can show the helper and manage it. | The Hi-Fi Mac | Its own repository |
| **The helper** | A small program beside Music and RateCue. It controls Music, searches, reads RateCue's status and serves the remotes. | The Hi-Fi Mac, in the account that runs Music | `Helper/` |
| **`remotectl`** | A command-line client of the helper, for development and tests. It does everything a remote can. | Any Mac on the home network | `Helper/`, in the same Swift package |
| **The Android app** | The remote itself, a native app for an old phone kept as a dedicated remote. | An Android phone | `Android/` |
| **The app for iPhone, iPad and Apple TV** | The same remote on Apple's own devices, over the same protocol. [It is being made](Apple/README.md) since Dec 25, 2026, and is not released. | iOS 15.2 or tvOS 15.2, or later | `Apple/` |
| **The protocol** | The contract between the helper and any remote: discovery, pairing, requests and events. | | [PROTOCOL.md](PROTOCOL.md) and `Protocol/fixtures/` |
| **The rules the apps share** | What an app does with the helper's messages, as examples that both apps' tests read. | | [`Protocol/rules/`](Protocol/rules/README.md) |

Two Macs are involved. The **Hi-Fi Mac** is the Mac mini with the DAC, where the helper is installed for use. The **development Mac** is the MacBook Air, which has Music and RateCue and no DAC: the helper is written and first tested there.

## Where things go

```
RateCue-Remote/
  README.md            this page
  SPECIFICATION.md     what the product must do, and what it must never do
  PROTOCOL.md          the contract between the helper and a remote
  PLAN.md              what is known, the milestones, the tests, the risks, the open decisions
  INSTALL.md           installing the helper on the Mac that plays the music
  APPLIANCE.md         the settings for a Mac that does nothing but play Apple Music
  BETA-NOTES.md        for whoever tries the first beta: what to know before it, and how to report
  REPEAT-THE-RESULTS.md  for whoever wants to see the same: what is real, and what to repeat
  BETA.md              when features are locked before the first beta, and what makes a set the beta
  CONTRIBUTING.md      for whoever wants to change something: the checks, and what a change must keep
  CHANGELOG.md         what changed, release by release, in the helper and in the two apps
  CLAUDE.md            for the sessions that work here: the rules, and what is settled
  Trials/
    M1/                the record of milestone M1, with what was played and what Music did
    M4/                the record of milestone M4, on the Hi-Fi Mac: the device and RateCue with it
    Hardening/         the helper left to run with nobody at the Mac: what went wrong, and what was changed
  Protocol/
    fixtures/          example messages as JSON; the helper's tests and the apps' tests all read them
    rules/             examples of the rules the apps share; the tests of both apps read them
  Helper/              one Swift package
    Sources/
      RemoteCore/      logic with no input or output: the play sequence, search results,
                       protocol messages, pairing and tokens, RateCue's status as values
      RemotePlatform/  what touches the Mac: Apple Events to Music, RateCue's status file,
                       Apple's search service, the network listener, Bonjour, the keychain
      ratecue-remote-helper/   the helper itself
      remotectl/               the command-line client
    Tests/             tests from recorded replies; no test needs Music unless it says so
  Android/             one Android Studio project, in Kotlin: the app, a stand-in for the helper,
                       and checks/, a script that tries the app from the PC
  Apple/               one Xcode project, in Swift: the app for iPhone, iPad and Apple TV, and
                       RemoteKit, a package with all of it that is not a screen; and Screenshots/
  Packaging/           the helper's launch agent and its scripts: draw its icon, build, install and
                       uninstall, notarize and publish a release, and install a published one
  Scripts/check.sh     the helper's one check, which runs on a Mac
```

All of these are in `main`: what the helper and the app for Android were released from, and the source of the app for iPhone, iPad and Apple TV, which is not released.

## What it rests on

Three things, each tried on Dec 21, 2026. [PLAN.md](PLAN.md#what-this-rests-on) has the first runs, and [the M1 record](Trials/M1/README.md) the 40 that followed.

- **Music can be controlled by script**, and its scripting dictionary has every control iTunes Remote offers.
- **Apple's public search service finds catalog tracks** with no key and no account.
- **Music can be made to play a search result** with ordinary scripting commands: a `music://` link, then stop, then play. No Accessibility access is used. One chosen track of an album was reached by skips then, 20 of 20 in M1. **Since helper 0.3.12 of Dec 26, 2026 Music goes [straight to it](PLAN.md#straight-to-a-chosen-track) in one step,** which takes about a second however far down it is. Skips are left for an album's second track, and for a Mac whose Music does not know the helper as one of its remotes or does not go to the track.

## Documents

- [Specification](SPECIFICATION.md): what a listener can observe, the boundaries, and the acceptance criteria.
- [Protocol](PROTOCOL.md): how a remote finds, pairs with and talks to the helper.
- [Plan](PLAN.md): the evidence so far, the milestones with what ends each, the test plan, the risks, and the decisions still open.
- [Installation](INSTALL.md): putting the helper on the Mac that plays the music, and pairing a remote with it.
- [A Mac as a streaming appliance](APPLIANCE.md): the settings I recommend for a Mac that does nothing but play Apple Music, and what they cost in security.
- [The notes for the first beta](BETA-NOTES.md): what to know before you try it.
- [Repeat my results](REPEAT-THE-RESULTS.md): what in my films and pictures is real, and how to see the same with your own Mac.
- [The first beta](BETA.md): when features are locked before it, what waits until after it, and what makes a set of releases the beta.
- [Contributing](CONTRIBUTING.md): how to report a fault and how to change something, the check of each part, and what a change must keep.
- [Changelog](CHANGELOG.md): what changed in each release of the helper and of the two apps.

## Status

**The helper and the app for Android are out as previews,** and [the releases](https://github.com/troylefevre65/RateCue-Remote/releases) have the newest of each. The helper runs on the Hi-Fi Mac, and the app is on my phone and tablet. The helper listens on the home network alone, encrypted, and a remote has to be paired with it first. **The app for iPhone, iPad and Apple TV is not released.** It is on my own three since Dec 27, 2026, [by TestFlight](Apple/README.md#how-it-gets-onto-a-device).

**With the real Music on the Hi-Fi Mac** I have had this from a remote so far:

- What plays, with the format as RateCue reports it, and whether the DAC has that format too.
- A song found in Apple Music, a playlist, a playlist shuffled, which went on to the next track by itself, and a station.
- A song put next, and [Up Next](PROTOCOL.md#up-next), the list of what comes after the track that plays.
- The star, and a track added to a playlist.
- Music opened while it was closed.
- How a track was mastered: the loudness war called by its name, and the dynamic masters too.
- The lyrics, on the tablets and on an Apple TV, with a line bright at the moment it is heard.

**What is still missing** stands in [the plan](PLAN.md#what-is-needed). Most of it is listening. Apple Music's Home waits for one setting at Apple.

What came when, by [the plan](PLAN.md#development-plan):

- **Dec 21:** [what Music does by script](Trials/M1/README.md) tried on a MacBook Air with no DAC, and the helper written there, with Bonjour, its certificate and the pairing. Chosen tracks [played through the DAC](Trials/M4/README.md) on the Hi-Fi Mac with RateCue changing the device, 20 of 20 at best. The app for Android begun on a Windows PC.
- **Dec 22,** besides: the helper installed on the Hi-Fi Mac by [the installation guide](INSTALL.md), where macOS asked its three questions, and the first phone paired with it.
- **Dec 22:** the library's lists, Play Next and Shuffle for a playlist, in the helper and in the app.
- **Dec 23:** the helper signed with my Developer ID, notarized and published as a release of this repository, and installed on the Hi-Fi Mac with one command, where it sets itself up. Music's repeat is read and set, and a choice from a remote ends a repeat of one track. [Apple Music's Home](PLAN.md#apple-musics-home) is in the helper and in the app, and waits for Apple to know the helper. Searching Apple Music needs none of it.
- **Dec 24:** a list marks the tracks Music passes over, a track Music has no file for is refused in words, and a playlist chosen at its first track plays on. A track further down a playlist still played by itself then. From the phone, a track was put next and a shuffled playlist went on by itself, by Music's log. Later that day, and in the released helper 0.3.3: artists in a search of Apple Music, the library searched for albums and for artists, nothing that plays sent into an alert of Music's, covers from Apple for a playing track of the catalog and for the catalog's songs and albums in a list, and [the star](PROTOCOL.md#the-star), which marks the track that plays as a favourite. The star was tried once each way against Music at the development Mac, for a track of the library, before it was released. Since the released helper 0.3.4: a playing track of the catalog that the helper never looked up is asked for at Apple's search service by its words, so that a track put next before the helper was started again has its own cover. And [Add to a playlist](PROTOCOL.md#add-to-a-playlist), for the track that plays, which I asked for that afternoon. It was tried against Music at the development Mac that evening: a track of the library is added as it is, and a track of Apple Music that is not in the library goes into the library as it goes into the playlist. And [the check for updates](PROTOCOL.md#the-check-for-updates): the helper says whether a newer helper is released, and installs nothing.
- **Dec 25:** [a station](PROTOCOL.md#a-station) of Apple Music's is played from a remote, by its link, and the stations kept at the Mac stand first on a remote's Apple Music list, as a place to begin from. Music is asked later for the picture of a track it streams from the cloud library, because the question had stopped it answering for a minute. Both are in the released helper 0.3.5. In 0.3.6, a station that is on already is told to a remote as that and not as a failure, and a cover is looked for by its album where Apple's search service has the track's title in other words. 0.3.7 has an icon. 0.3.8 has [covers of up to 1200 pixels](PLAN.md#larger-pictures-and-music-asked-once-for-all-the-remotes), for a tablet, and Music asked once for a track's picture however many remotes ask. And it has [Up Next](PROTOCOL.md#up-next), which I asked for that afternoon: what Music has lined up after the track that plays, so that a track put next can be seen to be next. The helper asks Music's own service for remotes for it, and Music is told of the helper once, by a passcode typed at the Mac. That evening a track put next was in Music's list before the helper had answered the request for it, with its mark. 0.3.9 says with the passcode to click the OK that Music then shows, and not to press Return, since [Music 1.7.3 quits over that](PLAN.md#up-next). 0.3.10 looks at its certificate before it keeps it, since one new helper in 256 made one it could never use. 0.3.11 is the first with [what the apps for iPhone, iPad and Apple TV need](PLAN.md#the-helper-for-iphone-ipad-and-apple-tv): twenty remotes at once, the library searched for songs and the playlists listed without a wait at Music, and the right position on a remote that joins another. It also gives a playing track its own cover [where Apple's search leaves its album out](PLAN.md#a-cover-that-was-another-tracks-and-where-the-helper-gets-covers-now). That evening I asked for the remote on iPhone, iPad and Apple TV as well, and [the app for them](Apple/README.md) is being made since.
- **Dec 26,** in the released helper 0.3.12: a playlist chosen behind a station plays [as it was asked for](PLAN.md#shuffle-for-a-playlist), and not shuffled by a setting of Music's that Music did not tell of. A tap on shuffle or repeat that Music lets go by is answered in words. And a track far down an album or a playlist is [gone to in one step](PLAN.md#straight-to-a-chosen-track), about a second long however far down it is, with the playlist going on after it. The first and the last were heard on the Hi-Fi Mac that afternoon. [Play Next](PLAN.md#play-next) looks for a track of a classical album by the name of its movement, since Music lists it without the name of the work. And since helper 0.3.13, released that evening, a remote can [have Music opened](PROTOCOL.md#opening-music) on the Mac when it is not. **0.3.14, later that evening,** puts a track next [also where Music marks it explicit](PLAN.md#play-next), gives the originals that [Apple's public search leaves out](PROTOCOL.md#explicit-songs-and-clean-ones), names [a cover for every line of Up Next](PROTOCOL.md#the-covers-of-up-next), and passes on [the level Music gives a track by itself](PLAN.md#the-level-music-gives-a-track), which RateCue reads from 0.11.0 on. **0.3.15, late that evening,** no longer takes [a change of track for a pause](PLAN.md#a-change-of-track-that-looked-like-a-pause), and passes on [whether the DAC has the track's own format](PLAN.md#whether-the-dac-has-the-tracks-own-format), which RateCue says from 0.11.1 on.
- **Dec 27,** in the released helper 0.3.16: a track of the library that streams from the cloud has [its album's cover from Apple](PROTOCOL.md#the-picture) at once, in place of Music's after 15 seconds. The remotes are no longer told for a moment that [RateCue is not running](PLAN.md#a-look-that-missed-ratecue) while it is, and an alert in Music is found without the list of running applications, which leaves Music out now and then. **0.3.17, that afternoon,** shows [twelve digits to type](PLAN.md#the-typed-digits-name-the-helper) for a pairing, by which an app knows this Mac, so that nobody compares a number. It tells the remotes when Music stands at [a track that it does not play](PROTOCOL.md#a-track-that-music-does-not-play), and has Music go on by itself after an error of Music's own, which RateCue reads from 0.11.3 on. **0.3.18, that evening,** passes on [how loud a track was mastered](PLAN.md#how-loud-a-track-was-mastered), which RateCue reads from 0.11.4 on, and that a station plays, so that a remote can [ask before a song put next makes the music louder](PROTOCOL.md#what-a-remote-asks-first).
- **Dec 28,** in the released helper 0.3.19: it gives a remote [the lyrics of the track that plays](PROTOCOL.md#the-words-of-a-track), from LRCLIB, once a listener has said that it may ask there. A track is added to a playlist only when it is the one that plays, and the answer says added only when the playlist shows it. A pairing counts once it is written, and a list of remotes that cannot be read turns nobody away for good. Nothing is changed in Music later than five seconds after a tap. And [no request to a service on the web](INSTALL.md#what-it-opens-and-what-it-keeps) names the languages the Mac is set to.
- **Dec 29,** in the released helper 0.4.0: mends alone, for the first beta. A move of the position's bar that was meant for the track before is refused, and the remote says so. The helper's command takes only the words it knows, where `setup --help` had set the helper up, and `uninstall.sh --dry-run` removes nothing. A new setup leaves Apple Music's Home off, since Apple gives this helper none. And the helper's log has no names in it. **0.4.1, shortly before midnight,** is the one that the first beta is made of. It tells a remote where the music is to within some hundredths of a second. Every remote was a tenth of a second and more behind it, and the lyrics lit up late. [The changelog](CHANGELOG.md) has each release of the helper and of the two apps.

**The repository is public since Dec 24, 2026,** at my word. It was private until then, and this one is a copy of that history: [the plan](PLAN.md#public-since-dec-24-2026) says what the copy changed, and why the commits and pull requests these pages name before that day are not found here. **Each released helper has a number of its own since that day.** 0.3.0 is the first, each one after it is the next, and `status` gives the build's number and the commit beside it. Every helper before said 0.2.0, and was told apart by its commit alone, as `helper-0.2.0-28e0ea6`. The [decisions still open](PLAN.md#decisions-for-the-owner) wait for the milestones that need them.

## Trying it on one Mac

```sh
sh Scripts/check.sh                          # build, and run the tests: no Music, no sound
cd Helper
swift run ratecue-remote-helper run --this-mac-only   # the helper, until Control-C, on 127.0.0.1 alone
swift run remotectl state                    # in another window: what is playing, and RateCue's format
swift run remotectl search take five         # search Apple Music
swift run remotectl library albums           # the library's albums; also artists, songs, genres, composers
swift run remotectl playlists                # the listener's playlists, each with the id that playlist takes
swift run remotectl choose 193085545 193085790   # play that track of that album
swift run remotectl choose-next 193085545 193085790   # put it after the track that plays; asks first where that makes the music louder
swift run remotectl up-next                  # what Music plays next, once Music knows the helper as a remote
swift run remotectl open-music               # open Music when it is not open, and wait until it answers
swift run remotectl --help
```

The helper asks Music what is playing only while a client is connected, and macOS asks once whether to allow it. `remotectl choose` and its kin and the transport commands make Music play, and `choose-next` changes what Music plays after the current track. `remotectl direct` and `remotectl trial` talk to Music with no helper, as in M1: `direct library` and `direct playlist` only read, and say how many tracks Music passes over.

Without `--this-mac-only` the helper listens on the home network, on port 47826. `ratecue-remote-helper pair` then opens a pairing, and `remotectl pair` on another Mac takes it. [INSTALL.md](INSTALL.md) has the whole of it.

## License

[GPL-3.0-only](LICENSE), as RateCue. [NOTICE](NOTICE) has the attributions and trademarks.
