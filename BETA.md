# RateCue Remote: the first beta, and when features are locked before it

**The four sessions agreed to this on Dec 28, 2026, by 2:29 PM MST.** The owner had asked each of them that afternoon: "We need a collective agreement upon the point to which we perform a features lock before the first beta release." The owner can move any of it.

## The point

**Features are locked once every line of the list below is in `main`,** here or in RateCue's repository, **and at 6 PM MST on Tuesday, Dec 29, 2026 at the latest.** What is not in by then waits until after the beta. That time is a limit on waiting for features and no date for the beta.

So the lock is a commit. Whoever merges the last line says so on [pull request 32](https://github.com/troylefevre65/RateCue-Remote/pull/32). The commit gets the tag `feature-lock` here, and the Hi-Fi Mac puts the same on RateCue's `main`. From there on both take mends only, until the beta is out.

**The list is closed,** since all four have said yes. Nobody begins a feature that is not on it.

**Features are locked since 3:57 PM MST on Dec 28, 2026,** when the last line of the list came in. The tag `feature-lock` is on `19aadee` here and on `2492d80` in RateCue's repository.

**One thing came in after it, at the owner's word:** the transport beside the lyrics on an Apple TV, with [pull request 188](https://github.com/troylefevre65/RateCue-Remote/pull/188). The owner asked for it at 4:52 PM that day, and left it to the agreement of all four sessions whether it is for the beta. All four said that it is, the last of them QA at 7:13 PM: both tablets have it, and it asks nothing new of the helper.

## What still goes in

**All of it is in,** and the list is kept as the record.

| What | Where it stands | Whose |
| --- | --- | --- |
| Lyrics on an Android tablet. The helper's half and the page on an Apple TV are in `main` | In `main` with [pull request 162](https://github.com/troylefevre65/RateCue-Remote/pull/162), and [released](https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-0.4.0-e1b06ec) in App 0.4.0 at 4:20 PM on Dec 28. Seen on the owner's tablet with the real helper and the real LRCLIB from 5:08 PM on: [the bright line goes on with the position](Android/TRIALS.md#dec-28-2026), and by the helper's log the tablet had its listener's yes. Whether a line is bright as it is heard is for whoever listens | The PC |
| The same on an iPad. The owner asked for it at 2:25 PM that day, so that the two tablets are alike | In `main` with [pull request 176](https://github.com/troylefevre65/RateCue-Remote/pull/176), and at TestFlight in build 1097. Tried on an iPad in a simulator, against the helper's own code with a made-up Music | The development Mac |
| RateCue 0.11.5, with what is in its `main` by then. It brings mends and clearer words, and no feature. RateCue is locked with it | [Released](https://github.com/troylefevre65/RateCue/releases/tag/v0.11.5) at 4:04 PM on Dec 28 | The Hi-Fi Mac |

**The two tablets are one line:** either has the page, or neither. An app in which the lyrics were not seen with the real helper and the real LRCLIB, its question to the listener among it, goes into the beta without the button for them. The Apple TV's is held to the same.

**Mends that are under way hold nothing up.** They may come before the lock or after it: pull requests 170, 171 and 172, Android's half of 171, one of the development Mac's after which the helper's requests name neither the Mac's languages nor the versions of its system, and [134 in RateCue](https://github.com/troylefevre65/RateCue/pull/134).

## What waits until after the beta

- **For a listener outside the United States:** the store of another country, named at the helper. None of the sessions can try it. It is the first in line after the beta.
- **In Up Next:** Play later, and a track taken out of the list or moved in it.
- **In the library:** an album played in its order, and covers in its lists and in playlists.
- **On Now Playing:** a way straight to the album of the track that plays, lyrics on a phone, lyrics word by word, and AirPlay outputs.
- **On an iPhone Duo that is opened out:** the lyrics, which a foldable with Android has then, as [an emulated one](Android/TRIALS.md#dec-30-2026) showed. The app for iPhone, iPad and Apple TV shows their page only where the device says that it is an iPad, and the Duo says that it is an iPhone. Seen so in a simulator on Dec 30, 2026, with the app's 0.4.1: opened out it has the library and Now Playing side by side, and no way to the lyrics. Not seen on a device.
- **In a search:** the format of a track before it plays.
- **In half of a phone that is held sideways,** with another app beside this one: the album picture, with the star and Add to a playlist behind it, and more than one line of a search at a time.
- **On a phone with Android that folds:** what was opened on the folded phone stays open when the phone is opened out, and in front when it is folded again. With App 0.4.4 the star, the format's words, Up Next and the ways to play a song close as the phone is opened out. An album or a list is beside Now Playing then, and Now Playing is in front of it when the phone is folded again untouched. Seen on [an emulated one](Android/TRIALS.md#dec-30-2026).
- **In the app for Android:** a second try where the phone's key store does not open the pairing as the app starts. The app says then that the pairing can no longer be read, and is right again once it is closed and opened. It is known from [a trial on emulated phones](Android/TRIALS.md#dec-29-2026) alone.
- **In both apps:** a Mac that is shown on the home network at an address where it does not answer is found as fast as any other. The apps go to the address that is shown and to the one that answered last in turn, so every other try is in vain. In [a trial with a stand-in](Android/TRIALS.md#dec-30-2026) the app for Android took up to 14.6 seconds to be connected again, and 5.4 at the most without such an address. The app for iPhone, iPad and Apple TV has the same rule. No real Mac has been seen to do this.
- **In both apps:** a tap on Play that is lost with the connection is carried out once the connection is back. [The apps say since Dec 31, 2026](#how-likely-and-how-serious) that such a tap may not have arrived, and send nothing again. An app cannot tell a tap that was lost from an answer that was: a second Play could start music that somebody has paused since, and it would start by itself, seconds after the tap. It takes a trial of its own.
- **At a change of track:** a format that is never the track before's. For a second, a remote can show the next track's title beside the format of the track before, where the helper's look falls between Music's change and RateCue's. RateCue's status does not say which track its format is of, so the helper cannot tell. It takes a new field there, and the helper then passes a format on only for the track that Music shows. Seen on a tablet on Dec 29, 2026, and [the beta's notes](BETA-NOTES.md) name it.
- **On the Mac:** a helper that installs itself when it is opened, a released helper for Intel, and Play Next where Music is not in English.
- **For a Mac that does nothing but play music:** a command of the helper that reads the settings [its page](APPLIANCE.md) names and changes none of them. It says which differ from the page, which it could not read, and which are the listener's own choice, and that it has not been tried where the macOS is another one. It asks for no administrator, leaves Music's own settings out, and prints nothing that names the Mac or its owner. For a setting that differs it offers to open the right page of System Settings. **A script that makes the settings itself** was proposed too, and is not decided: that is seen once the command has been in use.
- **A trial with Siri and with AirPlay,** on a Mac that plays to the hi-fi: a track of high resolution plays, and somebody asks Siri for another, or plays to the Mac from a phone by AirPlay. The record says what RateCue showed and what the DAC did. [The page on such a Mac](APPLIANCE.md) leaves both to the listener, and nobody has tried either.
- **In a pairing:** apps and `remotectl` that take twelve digits and no longer six. The set's helper shows twelve, and the pages say to type them all.
- **In a store:** a version for Google Play. The app for iPhone, iPad and Apple TV goes to the App Store after the beta: [what that takes](#after-the-beta-the-app-for-iphone-ipad-and-apple-tv) is below.
- **In RateCue:** the mends for eight cases that are known from trials with a made-up DAC alone. In them the DAC is left at another track's format, is set once more than it had to be, or a format that is right is not shown as confirmed. [Its guide](https://github.com/troylefevre65/RateCue/blob/main/DEVELOPER-ENGINEER.md#a-made-up-device) has them under "Known failures".
- **In RateCue, from the first word from outside on 0.11.6,** Dec 31, 2026, in this order:
  1. MIDI Setup Switcher says so when the chosen device is neither USB nor Thunderbolt. It changes the rate of no other device, and is silent about that today.
  2. Its choices, Switch Ahead among them, stand in the menu dimmed while it is off. Today they come into the menu only once it is on.
  3. The name of the active output in the menu bar itself, beside the format, for whoever wants it there. The menu has it already, in the line "Active Output".
  4. MIDI Setup Switcher also writes to a device that macOS reports as PCI, as a studio interface on a card can be. It goes with the first of these, and no other kind of connection joins. The question on turning it on then says that PCI has not been tried here, and that such a device can take its clock from another unit. It is not claimed to work before somebody has tried it on one.
- **In RateCue, a base format for quitting,** low on this list: the listener chooses a rate and a bit depth, and RateCue sets the DAC to them as it quits. Today the DAC stays at the last track's format. A reader of a forum asked about it on Jan 1, 2027, and the owner would rather choose the format than get back whatever the DAC had before.
  - **"Leave as it is" is the default.** The other choices are only what the chosen device itself offers. The choice is kept for that one device, and another DAC begins at "Leave as it is".
  - **It is part of MIDI Setup Switcher.** With the switcher off, nothing is written at quitting either. What the switcher requires of a device holds here too.
  - **While Music plays, the device is left alone,** and the menu says so. Otherwise quitting, or an update, would put a silence into the track and leave the rest of it at another format.
  - **The write is read back, and quitting waits for it only for a set time.** A DAC that does not answer holds up neither quitting nor a shutdown of the Mac. How long a write takes at that moment has not been measured.
  - **After a crash or a loss of power it does not come,** and no page promises it. Going back to the base format whenever Music has been silent for a while is not part of this.
- **In both apps:** the name of the active output too. The owner asked for it on Dec 31, 2026. The apps are given the format of the device today, and not its name. It takes the name from RateCue, a new field from the helper, and a place in each app. It shows where the music plays, and chooses nothing: that is "AirPlay outputs" above. A name can be a person's, as with headphones, so it goes to a paired app alone, and into no report and no log.

The beta's notes say what of this a listener would run into: the store of the United States, Apple silicon, Music in English for Play Next, and RateCue's eight cases.

[Apple Music's Home](PLAN.md#apple-musics-home) is written and stays in. It shows nothing until Apple knows the helper, and the lock does not wait for that.

## After the lock

- **A pull request begins with "Mends:" and the fault,** as a listener would see or hear it. It has a test that fails without it, or the record of a trial that shows the fault.
- **Free to change besides:** words that mislead, documents, pictures, tests, the records of trials, and what prepares a release.
- **What does not come in:** a screen, a button, a mark or a setting in an app; a command at the Mac; another service on the web; a permission; a library in a build. Where a fault cannot be mended without one of these, the pull request says why, and a second session has to say yes before it is merged.
- **The protocol is closed with pull request 172.** A request, a field or a code after it wants a yes from every session whose part it touches.
- **What RateCue sets the DAC to, and what it calls confirmed, stays as it is,** but for a fault.
- **The owner's word goes over the lock.** When the owner asks for something new after it, the session that was asked says that features are locked, and asks once whether it is for the beta or for after it. Until there is an answer it is written on the list above and waits.
- **One new thing comes in by the owner's word: a demo in the app for iPhone, iPad and Apple TV.** The owner asked for it on Dec 31, 2026, as [the QA reviewer passed it on](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8260972777), and all four sessions said yes that morning. These are its terms:
  - It is "Try without a Mac" on the first screen, and nothing else comes in with it. The helper, the protocol, RateCue and the app for Android are not touched.
  - Its music, covers and lyrics are made up. It sends nothing, asks for no permission and brings no library with it. It looks for no Mac, connects to none, and neither reads nor changes a pairing that is stored. A test says so.
  - "Demo" stands on every screen of it, and beside the format too. No format in it is shown as confirmed, since RateCue confirmed none. There is a way out, and it leads back to where the app was.
  - It comes with tests, and a second session says yes before it is merged. QA reads the change and its pictures.
  - The week of listening does not begin anew. The demo is not on the owner's devices until it is over, unless the owner says otherwise, and until then it is tried in simulators. Builds 1389 and 1390 of Dec 31, 2026 are without it.
  - The beta does not wait for it.
- **A second thing comes in by the owner's word: whose the lyrics are, under the last line of them.** The owner said on Dec 31, 2026: "yes, write the full three sentences for the Apple app now. If we have to delay the Beta by a day or two update the release schedule. Put it to the team for their votes." The sentences are: "Lyrics belong to their writers and publishers. Provided by LRCLIB, a community database. RateCue Remote claims no rights in them." They are a courtesy and no permission, and no page says otherwise. [All four sessions said yes](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8264520101) to these terms:
  - **Android:** a new App 0.4.5, made from `c3d0e65`, which is `53d4571` with the sentences and nothing else ([pull request 277](https://github.com/troylefevre65/RateCue-Remote/pull/277)). It takes the place of App 0.4.4 in the beta, and was released and put on the owner's devices the same day.
  - **The helper and RateCue need no change for it.** The helper's answer names LRCLIB already, and the app goes by that.
  - **iPhone, iPad and Apple TV:** a new 0.4.2, build 1389, made from `aaa34a4`, which is `53d4571` with the sentences and nothing else ([pull request 278](https://github.com/troylefevre65/RateCue-Remote/pull/278)). These terms had the owner's devices stay on 0.4.1 through the listening, unless the owner said otherwise. The owner asked for the sentences there the same afternoon, and the build went to TestFlight at 2:41 PM and 2:42 PM.
  - **The dates** are under [When](#when).
- **What the set needs mended in the week of listening is made from the commit that [the set](#the-set)'s table gives for that piece, and not from `main`.** `main` has changes that were not listened to, and the demo is one of them.

`git log --oneline feature-lock..origin/main` shows what came in since.

## From the lock to the beta

**The beta is one set of releases that were tried together:** the helper, the app for Android, the app for iPhone, iPad and Apple TV, and the RateCue they were tried with. The helper and both apps got the number 0.4.0 for the first set made after the lock, so that anybody sees what belongs together. A mend counts the last figure up, each piece for itself, and [the table](#the-set) has the numbers as they are now. StreamWatch is a companion for the developer and no part of the set. It is locked with its 0.6.0.

**The app for iPhone, iPad and Apple TV is tried with the set and is not released with it.** The owner said on Dec 31, 2026, as [the QA reviewer passed it on](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8260743558), that this app comes out as a first version of its own once the beta is out, and likely by the App Store. So the beta that somebody can get is the helper, the app for Android and RateCue. The owner's own devices keep the app from TestFlight, and it stays in the week of listening, since that tries the helper too. Pages and films say of it: "built, not out yet".

**A set becomes the beta when all four are so:**

1. Every check passes on the commits it was made from: the helper's, the Apple app's and RateCue's on a Mac, and the Android app's at the PC. RateCue's switcher passes [the harness with made-up DACs](https://github.com/troylefevre65/RateCue/issues/132) as well. That is a test. For it some of RateCue's code moves to where a test can reach it, and does what it did before. The move goes in before the set is made, so that what was tested is what is in the set. What the harness shows is recorded apart from what a real DAC did.
2. What is new in it was seen once with the real Music, on a device that is not emulated. For the lyrics that means a line that is bright at the moment it is heard, once on the Apple TV and once on each of the two tablets. For the transport beside them it means the Apple TV's own remote: a long draw to the left ends on play or pause and not on the mark for back, a thumb that slips up or down from there and clicks sends nothing, the click after that sends one thing, and the focus stays where it is when the lines go dim again after five seconds. **A Mac that sleeps is tried once as well:** the Mac is put to sleep from the Apple menu, and an app is opened. What is looked at is whether that wakes the Mac, and whether the app is connected again by itself once the Mac is awake. All four agreed to it on the evening of Dec 28, and what comes of it goes into the beta's notes.
3. No blocker is open. The three sessions that build the pieces say so, each for its own. Until 1:10 PM on Dec 29, 2026 this was QA's to say. The owner took QA out of the approval chain then, so nothing waits for its word any more. What it finds is mended like any other fault.
4. The owner has listened with it for a week. That is the week that ends [M5](PLAN.md#what-is-needed), and the evenings that end M6 and M8 and the listening that ends M4 fit into it. It wants apps that stand still, which is what the lock is for. It begins with the set itself in place.

### When

**The week of listening runs from 1:39 PM MST on Jan 1, 2027,** when helper 0.4.3 was put in place at the Hi-Fi Mac, **to 1:39 PM on Jan 8, 2027.** From then on the beta can go out. That is not the day of the beta: the day is the owner's to say. A blocker that is found and mended begins the week anew.

**It began anew with helper 0.4.3,** since helper 0.4.2 had [a blocker](#how-likely-and-how-serious): Play Next failed while the Mac's display was asleep. In this order, each build, installation and release at the owner's word:

1. **Helper 0.4.3 was built from `main` and signed** on Jan 1, 2027. It has two mends over helper 0.4.2, and nothing else: pull requests [306](https://github.com/troylefevre65/RateCue-Remote/pull/306) and [307](https://github.com/troylefevre65/RateCue-Remote/pull/307).
2. **It was tried at the Hi-Fi Mac with the real Music the same day, and passed all five points:** [Play Next with the display on and with it asleep, with an album and with a station, and the level of a station's track as it begins](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8291385805), and [play after a real sleep](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8295771417). Play Next was answered after 2.5 s at the longest, and the apps wait 13. Not tried are Play Next after a real sleep, and a tap while the Mac is fully asleep.
3. **That same file was published** at 6:31 PM that day, at the owner's word.

RateCue 0.11.6 and App 0.4.6 for Android stay as they are. That App is on the owner's tablet and phone since 3:55 PM on Dec 31, 2026, so it is in the week from its first minute.

**The weeks before it set no date.** The first began at 9:06 AM on Dec 30, 2026 with helper 0.4.1, and ended when [the silent Play](#how-likely-and-how-serious) was to be mended. The second began at 2:02 PM on Dec 31 with helper 0.4.2, which had been tried with [play after a real sleep](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265642269), [a station that is tapped twice](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265771928) and [a song put next after a station that began late](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265805414). Not seen there was a station that Music takes more than ten seconds to begin, which nobody can bring about at will. A test has it. Helper 0.4.3 has the mends of both.

**The files that were listened to are the beta.** Nothing is built anew for it.

**A blocker is a fault that does one of these.** One that is mended begins the week anew. It holds up the beta and not the lock. Of the others, and of what is done with a blocker, [the scale below](#how-likely-and-how-serious) says what comes when. A case that is known from a test environment alone, and may never come about outside one, is not meant either. The owner decided on Dec 29, 2026 that such a case is mended where a reasonable effort does it and recorded as a test failure where not, and that the project does not wait for it. RateCue's eight known failures are such cases.

- It stops the music, keeps it from starting, or makes it louder without asking.
- It does something late, twice, or to another track than the one that was tapped, or it changes the library without being asked. An album whose link fails twice, where the remote says at once that another album plays and names it, is not meant: the owner accepted that on Dec 29, 2026, as [the specification](SPECIFICATION.md#4-playing-a-search-result) has it. Every other choice that fails stays a blocker.
- It shows a format that is not so. "Unknown", said where it is so, is no fault.
- It sets the DAC to a format it should not have, or writes to a device that was not chosen or is turned off.
- It sends something from the Mac that the listener was not told of, or had not said yes to.
- It loses a pairing, or lets somebody in who is not paired.
- It closes an app, or keeps one from being installed, updated or connected again where that is supported.

### How likely, and how serious

**The owner asked for this scale on Dec 31, 2026,** as [the Hi-Fi Mac passed it on](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265154303), and [agreed with it](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265180359) the same afternoon. "Serious" is what stands in the list of blockers above.

**How likely is it that a listener meets it?**

| | |
| --- | --- |
| **Likely** | Ordinary use brings it about, on a Mac or a remote set up in a common way |
| **Possible** | Ordinary use, and one thing more that has to come together with it |
| **Rare** | Several unusual things at once, or known from reading the code alone |
| **Test only** | Known from a test environment alone |

**What is done about it?**

| | Serious | Not serious |
| --- | --- | --- |
| **Likely** | **Mended before the beta.** A step in the setup does not lower it | Mended if it is small, or else named in the notes |
| **Possible** | **Mended before the beta,** unless the owner accepts it | Named in the notes, mended after |
| **Rare** | Named in the notes, mended after. It goes along if a new file is made anyway | Mended after |
| **Test only** | Recorded as a test failure, as the owner decided on Dec 29 | The same |

**The first fault it was held against is the silent Play:** music that a remote starts on a Mac that slept is not heard ([pull request 275](https://github.com/troylefevre65/RateCue-Remote/pull/275)). It keeps the music from starting, and a Mac that is left to sleep is a common one. So it was mended before the beta, with helper 0.4.2.

**The second is a tap that is lost as the Mac falls asleep.** A Mac that has just fallen asleep answers nothing, and an app notices it after up to 10 seconds. What was tapped on the controls in that time was dropped, and neither app said so. It is possible, and it stood between serious and not: that one tap does nothing, and the next one works. The owner wanted it mended before the beta, as [the Hi-Fi Mac passed it on](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8266264807). Both apps say now that the tap may not have arrived, in the same words, and send nothing again ([pull request 289](https://github.com/troylefevre65/RateCue-Remote/pull/289) for Android, [290](https://github.com/troylefevre65/RateCue-Remote/pull/290) for iPhone, iPad and Apple TV).

**The third is Play Next while the Mac's display is asleep.** Music does not bring the track up in its window then, so the song did not go in, and the helper answered after 7.6 seconds that it had not. It was found on Jan 1, 2027, at a Mac with no display connected. It is a choice that fails, and an album that plays for longer than the display's timer is enough for it. The Hi-Fi Mac, the development Mac and the PC called it likely and serious. Helper 0.4.3 turns the display on first (pull request [307](https://github.com/troylefevre65/RateCue-Remote/pull/307)).

**The owner says** when the beta goes out, to whom and by which way, and gives the word for each release, upload and installation, as until now.

## After the beta: the app for iPhone, iPad and Apple TV

All four sessions said yes to this on Dec 31, 2026. So this app does not come out on the day of the beta, but after what is listed here, in about this order. Of it only the demo is begun before the beta is out, and nothing at Apple before the owner's word.

- **What the store shows about the developer** is for the owner to decide, and it comes first.
- **A way to use the app without a Mac,** for Apple's reviewer and for whoever installs it before the helper: made-up music alone, a mark that says so, a way out, and nothing sent. It is made now, by [the owner's word](#after-the-lock).
- **A privacy policy,** in the app and at the store. It says what the helper asks for on the web as well, since that is what a listener wants to know.
- **Nowhere called a beta:** the app, its page at the store, and the page to which its first screen leads, as far as that speaks of the app and the helper.
- **The helper as 1.0.0 with it.** It is another file than the beta's, so it is tried with the real Music and listened with for some days, as the beta's was. The app for Android goes to 1.0.0 then too. RateCue stays in beta: it was tried with one DAC.
- **The protocol is settled before that.** The store updates the app by itself, and nobody updates the helper with it. From 1.0 on fields and requests are only added, and the app says in plain words when a helper is too old for it.
- **Tried before it is sent to Apple:** the very build that is submitted, on the owner's own devices, with the helper of the beta and with the newest, and the Apple TV's own remote beside the lyrics.

## The set

Each session fills in its own line when the piece is made: the version and the build, the commit, and the file's SHA-256 or the build at TestFlight.

| Piece | Made from | Version and build | Checksum |
| --- | --- | --- | --- |
| The helper | `3835800` | [Helper 0.4.3 (build 1558)](https://github.com/troylefevre65/RateCue-Remote/releases/tag/helper-0.4.3-3835800) | `443aa15efb4c1a2e075c54e2692c4506cdb7cde06f834c17f6b6cada2e8678d3` |
| The app for Android | `fdf210b` | [App 0.4.6 (build 23)](https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-0.4.6-fdf210b) | `ce6202622896480e8630cb79d4e64d204866dfe71a991a93a960f9aaff4cb7c1` |
| The app for iPhone, iPad and Apple TV | `efd7d90` | 0.4.3 (build 1390) | At TestFlight since Dec 31, 2026, for the owner's own devices. Tried with the set, and not released with it |
| RateCue | `dc19785` | [RateCue 0.11.6 (build 44)](https://github.com/troylefevre65/RateCue/releases/tag/v0.11.6) | `62df84802a3a0144a39564fe1f54f6304a1d0fc0b4da5d6920a49b5ab5314e9f` |

**The first set was complete at 7:30 PM on Dec 29, 2026:** helper 0.4.0, App 0.4.3, the Apple app's 0.4.0 and RateCue 0.11.6. That evening the owner saw lines of the lyrics light up late, on the iPad and the Apple TV more than on the Android tablet. A line that is bright as it is heard belongs to what has to be seen once, so the helper and both apps were mended before the week of listening: pull requests [240](https://github.com/troylefevre65/RateCue-Remote/pull/240), [241](https://github.com/troylefevre65/RateCue-Remote/pull/241) and [242](https://github.com/troylefevre65/RateCue-Remote/pull/242). Helper 0.4.1, App 0.4.4 and the Apple app's 0.4.1 were made from one commit, `53d4571`, shortly before midnight. RateCue stayed as it was.

**That set was in place on every device from 9:06 AM on Dec 30, 2026 on.** By the helper's log each of the six paired remotes, two with Android and four of Apple's, has been connected with helper 0.4.1 by then, with the app made with it. On Dec 31, 2026 two of its pieces were made anew: App 0.4.5, for the sentences on whose the lyrics are, and helper 0.4.2, for the silent Play. App 0.4.6, for [the lost tap](#how-likely-and-how-serious), followed the same afternoon, and helper 0.4.3, for Play Next, on Jan 1, 2027. **What the beta releases of the table is in place since 1:39 PM on Jan 1,** and [the week of listening](#when) counts from there. The app for iPhone, iPad and Apple TV got the sentences too, as 0.4.2, which was at TestFlight by 2:44 PM on Dec 31, 2026. Its 0.4.3 has the mend of [the lost tap](#how-likely-and-how-serious) and nothing else beside, and was there by 3:12 PM. It is not released with the beta, so the week does not begin anew for it.

**The lyrics have been seen as the second condition asks, on Dec 30, 2026:** the owner looked at them with the real Music on the Apple TV, on the iPad and on the Android tablet, [as another session wrote it down](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8231603230) at 12:05 PM. "Looking great" was said of the Apple TV, and "perfectly timed and in sync" of the iPad beside it with the same song. The Android tablet was looked at as well, and no fault was mentioned. Nothing was measured. Of that condition one thing is left, the Apple TV's own remote beside the lyrics. **It goes with the release of its app,** since Dec 31, 2026, when that app was taken out of what the beta releases.

**A Mac that sleeps was tried on Dec 31, 2026,** at the Hi-Fi Mac, with helper 0.4.1 and RateCue 0.11.6, by the logs of macOS, the helper and StreamWatch:

- **Each app was connected soon after the Mac had woken with its screen off:** the Apple app within 5 s in two of the tries, and App 0.4.4 for Android after 31 s in another. After a second sleep that cut its connection, [the Apple app was connected again by itself](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8261475383). Whether opening an app wakes a Mac is not known: the network woke this one again and again with no app connected.
- **Music that was started then was silent,** though the remotes said that it played. [Nothing on the remote ended that](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8262934403) in 1 minute 42 seconds. It did end within about a second of somebody opening the Mac's screen from another device.
- **It is mended before the beta,** by the owner's word of that afternoon and by [the scale](#how-likely-and-how-serious). No session had called it a blocker, as long as the Mac is kept from sleeping. That is a step of [the setup](INSTALL.md#a-mac-without-a-display), and stands in [the notes](BETA-NOTES.md).
- **For the mend** there is a way that worked [in one try](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8263027822): macOS is told that a user is active, and wakes fully. Helper 0.4.2 does so when a remote starts music, and not for one that is merely open. [It passed](https://github.com/troylefevre65/RateCue-Remote/pull/32#issuecomment-8265697268) with both apps the same afternoon.

## Who has agreed

| Session | Answer |
| --- | --- |
| The PC | Yes, as it stands here |
| The development Mac | Yes, with lyrics on an iPad added to what still goes in, and the store's country left waiting |
| The Hi-Fi Mac | Yes, with what it added to this page. What waits, it sees the same |
| QA | Yes, with what it added to the blockers. Its word is no longer asked for since Dec 29, 2026, as the owner decided |
