# RateCue Remote: installing the helper

**For the Mac that plays the music**

RateCue Remote has two halves. This page is for the helper, the Mac's half: a small program beside Music that starts by itself and that a paired remote reaches over the home network. The other half is the app on an Android phone or tablet, and [its own page](Android/INSTALL.md) has that. The one for iPhone, iPad and Apple TV [is not released](Apple/README.md). `remotectl` on another Mac is a remote too.

## The short way

On the Mac that plays the music, open Terminal, which is in the Utilities folder of Applications, and run:

```sh
curl -L https://github.com/troylefevre65/RateCue-Remote/archive/refs/tags/helper-0.4.3-3835800.tar.gz | tar xz
cd RateCue-Remote-helper-0.4.3-3835800
sh Packaging/install-release.sh helper-0.4.3-3835800
```

This takes helper 0.4.3, the one that the first beta is made of, checks that Apple has notarized it, and installs it for your account alone. The lines name that release, so that you get the helper the apps were tried with and not whatever came after it. It needs no GitHub account and no developer tools, and an administrator only where the Mac's firewall is on, for one of macOS's questions. It ends by bringing up what macOS asks and by saying what is left, so stay at the Mac until it has ended: [step 4](#4-allow-what-macos-asks) has each question. Then [pair a remote](#5-pair-a-remote). Keep the folder, since [removing the helper](#removing) is done from it.

The steps further down are for whoever builds the helper. Step 3 also says what the short way does.

**What has been tried.** On Dec 22, 2026 this page was followed on the project's own Hi-Fi Mac, with macOS 27.3 and the firewall on: the helper was installed with its launch agent, macOS asked its three questions, and a phone paired. [The plan](PLAN.md#m3-the-network) has the record. That Mac has had released helpers since Dec 23, and has been updated many times. Since then the helper has come back by itself [after a restart](#a-mac-without-a-display) as well. Not tried: any Mac but the project's own two, and removing the helper. Say what happens where they differ.

## What you need

- **A Mac with Apple silicon,** for a released helper, which is built for no other. A Mac with an Intel processor would have to [build its own](#2-build-the-app), and nobody has tried that.
- **macOS 15 or later, with Music.** The helper has run with macOS 27.3 and 27.3.1. Nothing older has been tried.
- **The account that runs Music.** The helper is installed for that account alone, runs only while it is logged in, and never runs as root. So after a restart somebody has to log in, which [a Mac without a display](#a-mac-without-a-display) has to be ready for.
- **RateCue, for the format.** Without it the remote still controls Music and shows no format. With it, open Music, then RateCue, and turn on **Monitor Apple Music** in RateCue's menu: it is off when RateCue is new. macOS asks whether RateCue may control Music, and RateCue reads no format until that is allowed. A remote shows what RateCue's menu bar shows, so look there first. [RateCue's own page](https://github.com/troylefevre65/RateCue#get-the-preview) has its steps.
- **Only to build the helper:** Swift, from Xcode or Apple's Command Line Tools, and `git`.

What may be different on your Mac:

- **Playing what a search finds takes an Apple Music subscription,** in Music on that Mac. The search and the covers take no account.
- **The helper searches the United States store,** and what it hands Music is of that store. With an account of another country, an album may be missing or not play. That has not been tried, and the installer cannot name another store yet.
- **Play Next needs Music in English,** because the helper finds it in Music's own menu by that name. In another language the remote says that it was not found there. The rest does not go by Music's menus, and has not been tried in another language.
- **Apple Music's Home comes on no Mac yet.** Apple does not know the helper, and the remote says so. A search needs none of it, and neither do [the stations you keep](#stations-for-the-remotes) on the Mac for the remotes. [Apple Music, for Home](#apple-music-for-home) has more.

## 1. Get it and check it

```sh
git clone https://github.com/troylefevre65/RateCue-Remote.git
cd RateCue-Remote
sh Scripts/check.sh
```

The check builds everything and runs the tests. It needs no Music and makes no sound.

## 2. Build the app

```sh
sh Packaging/build-helper.sh
```

This makes `dist/RateCue Remote Helper.app`, a small app with no window and no Dock icon, with `remotectl` inside it.

**Signing.** macOS ties the helper's permissions to its signature. The script signs with the identity RateCue uses, `RateCue Local Development`, when the Mac has it, and the permissions then last across updates. Without it the app is signed ad hoc, and macOS asks for the permissions again after every build. [Apple Music's Home](#apple-music-for-home) takes more: Apple answers a program it has registered for MusicKit with its developer's account, signed by that developer. A helper built here and signed with a local identity, or ad hoc, is not that program to Apple. Everything else works in it, and where Home would be a remote says that the helper's build does not have it.

**A helper made on another Mac.** `sh Packaging/notarize-helper.sh` is for a Mac that holds a Developer ID. It builds the app signed with it, has Apple notarize it, staples Apple's ticket to the app, and writes `dist/RateCue-Remote-Helper-<version>-<commit>.zip` with its checksum. It looks for one Developer ID Application identity in the keychain and for a `notarytool` keychain profile, `notarytool` unless `RATECUE_REMOTE_NOTARY_PROFILE` names another, and stops before the build when either is missing. It prints neither the signer's name nor the team. `sh Packaging/publish-helper.sh` does all of that from a clean `main` and publishes the archive as a release of this repository, which `install-release.sh` in step 3 takes on the Mac that is to run it. By hand, on that Mac: check the archive against its checksum, unpack it into `dist/` in this folder, and go on with step 3. Either way nothing is built there. The signature is another than the local identity's, so macOS may ask for the helper's permissions again the first time. First run on Dec 23, 2026, for a helper built from `main`: Apple accepted it, and Gatekeeper took the stapled app as notarized. A helper made so is on the Hi-Fi Mac since 18:07 that day, in place of one that carried the local identity. In its first minutes macOS asked nothing about Music, and the firewall took it by its signature. No handset had connected by then. [The plan](PLAN.md#apple-musics-home) has what was seen.

## 3. Install it

```sh
sh Packaging/install.sh --dry-run    # prints what it would do, and does nothing
sh Packaging/install.sh
```

It puts the app in `~/Applications` and a launch agent in `~/Library/LaunchAgents`. The helper starts at once, starts at every login, and is started again whenever it stops. No administrator is needed. macOS registers it as an item that runs in the background, under the helper's name.

**It ends by setting the helper up,** so that nothing has to be typed afterwards: `install.sh` runs `ratecue-remote-helper setup`, and that command can be run again at any time. Somebody has to be at the Mac, since macOS asks its questions on the screen. The setup:

- **Has the helper look at Music,** which is what makes macOS ask whether the helper may control it. It opens Music, behind what is in front, when Music is not open.
- **Opens System Settings where the access to Music's window is given,** which Play Next takes, lists the steps, and looks for the access to come. macOS puts no question for this one, whatever a program does: [Music's window, for Play Next](#musics-window-for-play-next) has that.
- **Makes the helper one of Music's remotes,** which Up Next takes. Where Music does not know the helper yet, it brings Music to the front, shows a passcode on the screen with what to do, and waits for somebody to type it in Music and to click the OK that Music then shows. This is done once. With `--no-up-next` it is left out: [Music's remotes, for Up Next](#musics-remotes-for-up-next) has it.
- **Leaves Apple Music's Home off,** and has macOS ask nothing about it: Apple gives this helper none yet, and a search needs none of it. Where Home was turned on before it stays on. The setup asks Apple for it once then, and says what came. A refusal by Apple is not among what is left, since nothing at this Mac mends it. With `--no-home` Home is not looked at: [Apple Music, for Home](#apple-music-for-home) has what goes to Apple with it.
- **Says how many remotes are paired and connected.** It does not look at whether a remote on the network reaches the helper, and says so: a connected remote is what shows it.
- **Says what it found, and at its end three things apart:** that the helper is installed, whether a remote can be paired, which takes macOS's yes to Music and a list of remotes that the helper can read, and what a remote works without: Play Next and Up Next, each by its name and with what is left for it. A helper with which a remote works is not said to have something wrong with it. It waits five minutes for each answer, or as long as `--wait` gives in seconds, and ends with 2 when something is left, of the three as well. With `--json` the field `canPair` says that a remote can be paired, and `ready` that all of it is in order. With `--no-open` it opens nothing. `sh Packaging/install.sh --no-setup` leaves the setup for later.

**A helper published for this Mac is installed with one command,** with nothing built here:

```sh
sh Packaging/install-release.sh --dry-run    # downloads and checks, and installs nothing
sh Packaging/install-release.sh
```

It takes the newest release of this repository whose tag begins `helper-`, or the one named. It checks the archive against its checksum, the app's signature, and that Gatekeeper takes it as notarized, and then goes on as `install.sh` does, ending in the setup unless `--no-setup` is given. The copy it unpacked into `dist/` is removed after, whether the install went through or not, so that the Mac is left with the one helper. On a Mac with an Intel processor, or with a macOS before 15, it says so and installs nothing. Since Dec 25, 2026 it takes no GitHub account. Before that it asked GitHub through `gh`, the GitHub command line, which wants one.

**Each release has a number of its own,** since Dec 24, 2026: the next after the release before it, 0.3.0 the first. Nothing is edited for it: `publish-helper.sh` works the number out and the build writes it into the app, with the build's number, which is how many commits led to the one it was built from. `helper status` says all three, as "Version 0.3.1 (build 181), built from …", and `status --json` gives them as `version`, `build` and `commit`. Every helper released before that day says 0.2.0. **0.4 is the first beta's:** the helper and both apps have it in their versions, so that anybody sees [what belongs together](BETA.md#from-the-lock-to-the-beta). For that the version in the source was raised by hand.

A release is tagged with its version and the commit it was built from, and a helper says which commit it was built from. So `install-release.sh` installs nothing when the helper here is that release already, and says so. With `--again` it installs it once more. On the Mac that makes the releases, `sh Packaging/publish-helper.sh` builds, signs, notarizes and publishes one from `main`.

Run on Dec 23, 2026, on the development Mac: `install-release.sh --dry-run` downloaded the helper published that day and found it in order. The setup has been run against stand-ins for Music and for Apple Music, by the helper's tests. On the Hi-Fi Mac that evening `install-release.sh` installed the release `helper-0.2.0-9c13aab` and ran the setup. macOS let the helper control Music with no question, the pane opened and I gave the access to Music's window there, and Apple gave no Home, which the setup said was left. Run again, the script said that the helper installed is the release already. At 20:34 the same evening it installed `helper-0.2.0-28e0ea6` there: the access the helper had was kept, and the phone connected again. `install.sh` has not yet ended in a setup for a helper built on the Mac it runs on.

## 4. Allow what macOS asks

Have Music open, and stay at the Mac until each question has come and been answered. macOS asks once for each, on the screen, the first time the helper needs it:

- **To find devices on the local network,** as the helper starts. Without this a remote cannot find the helper.
- **To control Music,** when the first client says hello, and not before: the helper looks at Music only while a client is connected. `helper handsets`, below, is such a client and brings the question up. Without this the remote can do nothing, and says so. While the question waits, a client is told that Music is not answering. In one case only the helper turns to Music with no client: after a pause for an error of Music's own, and then only with a remote paired.
- **To accept incoming connections,** if the Mac's firewall is on, at the first connection to the Mac's address on the network, and not when the helper starts. That one needs an administrator. Left alone, it should come when the first remote connects. To have it now, connect from the Mac to its own address, which counts:

```sh
nc -z "$(ipconfig getifaddr en0)" 47826    # en1 where that is the interface on the network
```

Then check:

```sh
alias helper="$HOME/Applications/RateCue\ Remote\ Helper.app/Contents/MacOS/ratecue-remote-helper"
helper status      # running, its port, and how many remotes are paired
helper handsets    # says hello to the helper, which then looks at Music
```

### Music's window, for Play Next

A remote can put a track after the one that plays. Music's scripting has no command for that, so the helper chooses Play Next in Music's window, and macOS wants a permission for it that it does not ask about like the others. The helper works without it: a remote then plays, searches and shows the format as before, and says of a track to play next that macOS has not let the helper use Music's window.

**On macOS 27.3,** going by what RateCue needed on the Hi-Fi Mac on Dec 14 and 15, 2026. The helper's setup opens the place. I gave the helper the access there on Dec 23, at the setup's asking, and on Dec 24 a track put next from the phone went into Music's queue, by Music's own log.

1. Open **System Settings → Privacy & Security → System & App Protection Override**. The **Accessibility** list in Privacy & Security holds only apps such as screen readers, and is not the place.
2. Add RateCue Remote Helper, from the Applications folder of your account. macOS shows **Choose Apps for “RateCue Remote Helper.app” to Control**. Click **Choose Apps**. **Override System Protections** would let the helper control the whole Mac, which it does not need.
3. Add **Music**, and click **Done**. Music is added at **Ask First**.
4. Open the helper's entry and change Music from **Ask First** to **Always**. macOS asks for your password. At **Ask First**, macOS puts a question on the Mac's screen before the helper first uses Music's window: **Allow “RateCue Remote Helper.app” to temporarily control “Music.app”?**, with **Allow Until Tomorrow** as its yes. Going by that name it asks again on another day. A Mac with nobody at it leaves the question unanswered, and the remote says that it may be waiting.

**Before macOS 27.3,** the first track a remote asks to play next should bring up macOS's notice that the helper would like to control this computer using accessibility features. Under **System Settings → Privacy & Security → Accessibility**, turn on RateCue Remote Helper. Play Next has not been run on such a Mac.

Then, with something playing, ask for a track to play next from a remote. Music comes to the front for a second or two while its menu is open, and what was in front comes back. Music's window is left showing the track. What is typed at the Mac in that second goes to Music, so the helper waits for the keyboard to have been quiet for a second first, and tells the remote to try again when somebody keeps typing.

### Music's remotes, for Up Next

A remote can show what Music plays next, which takes helper 0.3.8 or a later one. Music tells that to the remotes it knows, as it does to Apple's Remote app, and has to be told of the helper once. The setup sees to it, and so does this:

```sh
helper up-next           # does Music tell the helper what it plays next? It changes nothing
helper up-next --pair    # make the helper one of Music's remotes
```

With `--pair`, Music comes to the front and a note on the screen has a passcode of four digits, with what to do. **These four digits are for Music alone, once, at the Mac.** No remote asks for them, and they are not the twelve digits that [pair a remote](#5-pair-a-remote).

1. In Music, select **RateCue Remote** below **Devices** in the sidebar, and type the passcode. Type nothing after the four digits.
2. Music then says "Your Remote is now able to control Music." **Click OK there with the mouse.**

**Do not press Return or Enter for that OK.** Music 1.7.3 quits unexpectedly when it is pressed with a key. That is a fault of Music's own, met twice on Dec 25, 2026, and [the plan](PLAN.md#up-next) has what was read of it. Music keeps what it had stored: opened again, it knows the helper, and nothing has to be typed again. The command says so when it finds that Music has quit, and opens it again.

The command says that Music has taken the helper, and the note stays ten seconds longer. It waits five minutes for the passcode, or as long as `--wait` says. With `--no-open` it prints the passcode and the same words, and opens nothing.

- **It is done once.** The key Music knows the helper by from then on is in `music-remote.json`, in [its folder](#what-it-opens-and-what-it-keeps). Keep that file as you would a password: with it a program on your home network could control this Music.
- **Nothing goes over the network for it.** The helper makes itself known to this Mac alone, and asks Music on the Mac's own loopback.
- **It reads the list and changes nothing in it.** Taking a track out, or moving one, is done in Music.
- **To take it back,** Music has **Forget All Remotes** in its Advanced settings, by [Apple's guide](https://support.apple.com/guide/music/set-up-the-itunes-remote-app-mus4cd95db32/mac). It forgets every remote, Apple's Remote app among them.

It was run with Music itself on Dec 25, 2026, at two Macs: [the plan](PLAN.md#up-next) has what was seen.

### Apple Music, for Home

**Apple gives this helper no Home yet,** as of Dec 29, 2026: it does not know the helper, and nothing at the Mac changes that. So the setup leaves Home off, and there is nothing to do here. Up to helper 0.3.19 the setup turned it on, and macOS asked about Apple Music for nothing. What follows is for the day on which Apple knows the helper.

With nothing searched for, a remote's Apple Music list shows Apple Music's Home: what Apple Music has picked for the listener whose account Music is signed in to on this Mac. The helper asks Apple for it, in the name of that account. Home is off until it is turned on here, and a remote cannot turn it on. Leave this out and the helper asks Apple's public search service alone, with no account: for what somebody searches for, and for the covers of tracks. [What it opens, and what it keeps](#what-it-opens-and-what-it-keeps) has what it sends for those. A remote then says that Home is not turned on, and its search works as before.

```sh
helper home            # how it stands. It changes nothing, and sends nothing
helper home --allow    # turn it on. If macOS asks on this Mac's screen, answer it there
helper home --off      # turn it off again
```

`home --allow` turns Home on, and the helper keeps that. macOS may then ask whether RateCue Remote Helper may use Apple Music: the command waits for the answer and says what it was. macOS asks once. To change its answer later: **System Settings → Privacy & Security → Media & Apple Music**, and RateCue Remote Helper there.

- **What goes to Apple:** a request for the account's recommendations, when a remote shows its Apple Music list, and no more often than every ten minutes. Apple's own framework adds what says which developer's program asks and for which listener. Nothing of the library goes, nothing of what is played or searched for, and nothing is written to the account.
- **What comes back** is passed on to the remote that asked, and kept in the helper's memory for ten minutes. `helper.log` has how many sections and lines came, and none of their words.
- **It takes the helper as its developer released it,** as [Signing](#2-build-the-app) says. A helper built here answers that Apple did not take it for a program it knows.

Done on the Hi-Fi Mac on Dec 23, 2026, with the helper as its developer released it: `home --allow` brought macOS's question to the screen, it was answered there, and the command said that Home is on and that macOS lets the helper use Apple Music. Apple's token service then refused the helper, with its identifier registered at Apple minutes before, and the helper went on refusing without asking Apple again until it was restarted. That was mended the same evening: a helper that was refused now asks Apple afresh, and needs no restart. [The plan](PLAN.md#apple-musics-home) has both. The place in System Settings and what a real Home holds have not been seen.

### Stations, for the remotes

A remote's Apple Music list begins with the stations of Apple Music that are kept on this Mac, and a tap plays one: a place to begin a listening session from, with nothing searched for. It takes helper 0.3.5 or a later one.

```sh
helper stations                                                 # the list, each with its number
helper stations --add 'https://music.apple.com/us/station/…/ra.…' --name 'My Station'
helper stations --remove 1                                      # take one off the list
```

- **The link** is the one Apple Music has for the station. What it ends with, from `ra.` on, does by itself.
- **The name** is what the remotes show. Without `--name` it is "My Station".
- **Only this command changes the list,** which holds 20 at most. A remote has the change the next time it asks, and the helper is not restarted for it.
- **Apple is asked nothing for it,** so the stations are there with Home turned off as well. Music plays the station, and asks Apple for it as it does for one chosen in its own window.
- **The link of your own station stands for you.** The helper keeps it in `stations.json`, in [its folder](#what-it-opens-and-what-it-keeps), gives it to the remotes you paired, and writes it to no log.

That Music starts a station by its link was tried on the Hi-Fi Mac on Dec 25, 2026, while Music played. With Music paused, stopped or closed it was not: [the plan](PLAN.md#a-station-to-begin-with-and-the-pictures-that-stop-music) has it.

## 5. Pair a remote

On the Mac that plays the music:

```sh
"$HOME/Applications/RateCue Remote Helper.app/Contents/MacOS/ratecue-remote-helper" pair
```

Below, `helper` is that same command, by the short name [step 4](#4-allow-what-macos-asks) gives it. It shows a QR code, the same as a line of text, and twelve digits, for two minutes and for one remote.

**These twelve digits pair a remote with the helper, and are others at each pairing.** They are not the passcode of four digits that Music asks for once, at the Mac, [for Up Next](#musics-remotes-for-up-next): a remote is paired, and works, without that one.

The apps read the QR code with the camera, or take the twelve digits typed in, as an Apple TV does. **Type all twelve.** By the last six of them an app knows that it is talking to this Mac, so there is nothing to compare. The first six alone pair too, since an older app has no room for more and an older helper shows no more. The app then shows a check number, and nothing but your own look at it says whether it is the one on this Mac. `remotectl` on another Mac on the same network pairs the same way, built there with step 1:

```sh
cd RateCue-Remote/Helper
swift run remotectl pair 'ratecue-remote://pair?…'    # the line of text from the Hi-Fi Mac
swift run remotectl --paired state
swift run remotectl --paired search take five
```

With the twelve digits in place of the link, `remotectl` finds the helper by itself.

To see the paired remotes, and to remove one:

```sh
helper handsets
helper forget <id>
```

A removed remote's key stops working at once.

**From RateCue's menu.** RateCue 0.9.3 and later have a **RateCue Remote** row in the menu, which does all of this section without Terminal. The row shows whether the helper runs, the paired remotes and which are connected. **Pair a Remote…** opens the pairing in a window, with the QR code and what can be typed instead. **Remove a Remote** removes one, after asking. Up to RateCue 0.11.2 the two are called **Pair a Handset…** and **Remove Handset**. The helper can be stopped, started and restarted from the same place. The row is there when the helper's app is installed, and works with every released helper.

## A Mac without a display

**Once it is set up, the Mac needs no display.** My Hi-Fi Mac has none connected. On Dec 30, 2026 it was restarted like that, with helper 0.4.1, RateCue 0.11.6 and macOS 27.3.1, and this was seen:

| After the start | What was seen |
| --- | --- |
| 72 seconds | The account was logged in, and the helper was ready |
| 74 seconds | The four remotes that had been connected were connected again, by themselves |
| 1 minute 46 seconds | Music, opened at the login, gave its first answer. Until then the remotes said that it was starting |
| 2 to 3 minutes | A remote began a station, and put a song next, which played when its turn came |

Play Next goes by [Music's window](#musics-window-for-play-next). On Jan 1, 2027 it worked with nobody looking at the Mac's screen. With helper 0.4.2 it failed each time the display was asleep: Music does not bring the track up in its window then. Helper 0.4.3 turns the display on first. I tried that the same day, twice, with no display connected: the display had been asleep for three and for four minutes, and each song went in within three seconds and played when its turn came. I have not tried it on a Mac that asks for a password once its display has slept.

**Setting it up takes the Mac's screen,** since macOS and Music ask their questions there. Connect a display for that time, or open the screen on another Mac with [Screen Sharing](https://support.apple.com/guide/mac-help/mh11848/mac).

**Keep it from sleeping.** Turn on **Prevent automatic sleeping when the display is off** in System Settings under **Energy**. On a MacBook it is under **Battery**, **Options**, for when it has its power adapter. Music keeps the Mac awake only while it plays. A Mac that sleeps cannot answer until something wakes it, and whether opening the app does is not known. When it is awake with its screen off, play wakes it fully since helper 0.4.2, and its screen comes on. I tried that on Dec 31, 2026 after a real sleep, once with the Android app and once with an iPhone: the sound came six seconds after play, and half a second after it. On Jan 1, 2027, with helper 0.4.3 and an Apple TV, it came after three seconds. With helper 0.4.1 it did not come at all until I opened the Mac's screen on another device.

**After every restart somebody has to log in.** The helper, RateCue and Music run in your account, so no remote reaches the Mac before that. There are three ways:

- **By hand,** with a display and a keyboard for that moment. Whether Screen Sharing shows another Mac the login window I have not tried.
- **With FileVault on, from another device to begin with.** The disk stays locked until somebody gives the password. Since macOS 26 that can be done with `ssh`, where **Remote Login** is on: `man apple_ssh_and_filevault` has how. By that page it unlocks the disk. It says nothing of opening the desktop, which the helper needs, so count on a login on the Mac's screen after it. I have not tried it.
- **By itself, with FileVault off.** macOS can [log in to an account automatically](https://support.apple.com/en-us/102316): System Settings, **Users & Groups**, **Automatically log in as**. An account that does so is open to whoever stands at the Mac.

**On a Mac that you also work with, do not turn FileVault off for this.** It guards what is on the disk when the Mac is lost or stolen, and a restart is rare. For a Mac that does nothing but play music, and has nothing private on it, [the appliance page](APPLIANCE.md) has the other choice, with what it costs.

**After a power cut the Mac may stay off.** To have it start by itself, look in System Settings under [**Energy**](https://support.apple.com/guide/mac-help/mchlp1168/mac). By the kind of Mac there is **Start up automatically after a power failure**, or **Start up when power is connected** with the choice **After power failure**.

**RateCue opens at the login** once **Launch at Login** is on in its menu. Music can be opened from a remote, with **Open Music**.

## What it opens, and what it keeps

- **One port, 47826,** on the home network, encrypted. Start the helper with `--port` to use another. It answers only this Mac and private addresses, and nothing until a remote has paired.
- **In `~/Library/Application Support/RateCueRemote`,** readable by this account alone: its certificate and key, the list of paired remotes with a hash of each one's key, [the stations kept for them](#stations-for-the-remotes), [the key Music knows the helper by](#musics-remotes-for-up-next), and while it runs its port. The key is in a file and not in the keychain, because a keychain asks the person at the Mac before a changed program may use it, and this Mac has nobody at it.
- **In `~/Library/Logs/RateCueRemote`:** `helper.log` says when remotes connect, pair and are removed, that somebody was refused, that a track was added to a playlist, how many lines of lyrics came for one, and what went wrong. A track is there by its number, and a remote by its id, which `helper handsets` shows beside its name. No title, no key, no search text, and no station's link or name. **Up to helper 0.3.19 it has names of yours:** the Mac's, those of the remotes, and in rare lines the path of your home folder, with your account's name in it. The lines of such a helper stay in the file after an update, so take the names out before you show them to anybody. The helper keeps it under a megabyte, with the megabyte before it in `helper.previous.log`. `launch.log` has whatever was printed before the helper could write its own log, which is normally nothing.
- **It sends search text to Apple's search service.** To find covers it asks the same service, with no account and no identifier:
  - for a track of Apple Music that plays, by its title, artist and album, when it does not know the cover
  - for a track of Apple Music in Up Next, by its artist and album, when a remote shows the list
  - for a track of your own library, by its album's number in Apple's store and by no word of it, when it is in Up Next, and when it plays and streams from the cloud library

  By such a number Apple can tell which album it is. A track that did not come from Apple has none, and nothing is asked for it. The covers of Up Next are asked for since helper 0.3.14, and that of a track from the cloud library that plays since 0.3.16.

  Once [turned on here](#apple-music-for-home), it also asks Apple Music for the listener's Home, in the name of the account Music is signed in to. And it fetches the covers from Apple's image host, `mzstatic.com`, with no account and no identifier: for the tracks above, and for the catalog's songs and albums in a list a remote shows. It makes no other connection out, but for the lyrics and the check for updates below. Whether Home is turned on is kept in `home.json`, in the folder above.
- **It asks LRCLIB for lyrics,** a free service at `lrclib.net`, once you have said on a remote that it may. It sends the title, the artist, the album and the length of the track that Music is on, one of your own library too, and nothing else of the track. It has no account there and sends no identifier. It says which program asks, as LRCLIB requires of every one: `RateCue Remote Helper v<version> (https://github.com/troylefevre65/RateCue-Remote)`, the same line from every Mac that has this helper. The address in it is this project's, and has the name of the project's GitHub account in it, and nothing of you. **The lookup is not anonymous:** LRCLIB sees which tracks are asked for, and the address that the request comes from, as any site does. Its documentation does not say what it keeps of a request. It is asked while that remote has its lyrics open, and for the track that plays alone. What came for a track is good for a day, for every remote, and is kept in the helper's memory alone. A remote that takes its yes back has nothing new looked up, and what the helper has by then it still gives.
- **It changes two things in your Music library.** A remote's star marks the track that plays as a favourite, or takes the mark off, as the star in Music does. And a remote can add the track that plays to one of your own playlists. Both are your account's, so your other devices come to show them. A track of Apple Music that is not in your library is put in your library as it goes into the playlist, because Music adds no other track to a playlist for a program that asks it, and the remote is told that it was. Music does the same when you add such a track to a playlist at the Mac, unless you have turned that off in Music's settings, which the helper does not read. Nothing else in the library is added, removed or edited by the helper. Both were tried against Music on Dec 24, 2026, at one Mac: the star once each way, and a playlist with a track of the library and with one that was not in it.
- **It asks GitHub which releases there are,** to say whether a newer helper or app is out. It asks when a remote's Settings asks or when you run `helper updates`, once a day at most unless told to look now, with no account and no identifier. It downloads nothing and installs nothing. To turn it off: `helper updates --off`, which is kept in `updates.json`, in the folder above.
- **None of these requests says which languages your Mac is set to, or which macOS it has.** Each names the helper as a program, `ratecue-remote-helper`, and the one to LRCLIB the line above. Up to helper 0.3.18 the requests to Apple and to GitHub named the Mac's languages, and those to Apple the versions of the system as well, since macOS adds both where a program does not say otherwise. What Apple's own framework sends for Home is Apple's.

An old phone used as a remote gets no security updates. Keep accounts off it, and if the network allows, put it where it can reach only port 47826 on this Mac.

## Updating

Whether a newer helper is released:

```sh
helper updates          # what the helper found within the last day
helper updates --now    # look now
```

A remote says the same in its Settings. Neither installs anything.

A released helper, in a folder made by [the short way](#the-short-way): `sh Packaging/install-release.sh` in that folder, with no name behind it, takes the newest release. In a clone:

```sh
git pull
sh Packaging/install-release.sh
```

A helper built here:

```sh
git pull
sh Scripts/check.sh
sh Packaging/build-helper.sh
sh Packaging/install.sh
```

The certificate and the paired remotes are kept, so nothing has to pair again. Signed with the same identity, the helper was updated three times on Dec 22 and once on Dec 23, and macOS did not ask its questions again. The first helper signed with the Developer ID, on Dec 23, was another signature to macOS. The releases since carry that one signature, and what macOS had allowed was kept: the access to Music's window, given that evening, was still there after the next release was installed.

## Removing

```sh
sh Packaging/uninstall.sh                       # keeps the certificate and the paired remotes
sh Packaging/uninstall.sh --forget-everything   # removes them too
```

Both stop the helper and take away its app and its launch agent. The second also takes away the two folders named [above](#what-it-opens-and-what-it-keeps), and then nothing of the helper's own is left in this account. What others keep is not touched by either: macOS has the helper in its lists under **Privacy & Security** and in the firewall's, Music has it among [its remotes](#musics-remotes-for-up-next), and what was downloaded to install it is where you put it.

## If something goes wrong

- **`helper status` says no helper is running:** read `~/Library/Logs/RateCueRemote/helper.log`, and `launch.log` beside it. "Could not listen on port 47826" means another program has the port. "A helper is already running for this account" means one is, perhaps started by hand in a terminal.
- **`helper.log` says that the helper's certificate could not be read, "the archive was refused (0)":** a helper up to 0.3.9 made a certificate macOS cannot use, as one new install in 256 did, and cannot start with it. A later helper makes another by itself when it is installed. Nothing is lost by that, since no remote can have been paired yet. [The plan](PLAN.md#hardening-for-a-mac-with-nobody-at-it) has why.
- **The remote says Music is not answering, straight after the install:** macOS's question about Music may be waiting on the Mac's screen. The look at Music that was waiting when it is answered still runs out its ten seconds. The next one finds Music.
- **The remote says Music is starting, for a minute or more:** Music answers nobody while it starts. It took 71 seconds on one Mac, most of them spent waiting for the program of Apple's that keeps Music's pictures, and 4 when Music had been closed for three minutes only. [The plan](PLAN.md#opening-music-from-a-remote) has what was seen. Nothing has to be done.
- **Music falls silent between two tracks and goes on some seconds later:** Apple refused Music a track, and the helper had Music go on. `helper.log` has a line for it that begins `Music did not play track-`. The helper does that from 0.3.17 on, and only where Music's log gives an error as the reason. It has that from RateCue, from 0.11.3 on. Without it Music stays silent, and a tap on play goes on.
- **The remote says that the helper cannot read its list of remotes:** the file is there, and macOS does not let the helper read it. It is `~/Library/Application Support/RateCueRemote/handsets.json`, and it has to belong to your account. Once it can be read, the remotes are let in again by themselves, with nothing paired anew. That is so with helpers after 0.3.18. An older one takes such a file for damaged when it starts, moves it aside, and every remote has to be paired again.
- **The remote or the Mac says that the helper could not write its list of remotes:** the disk may be full. No remote was paired, or the one to be removed is still paired. Do it again once there is room.
- **The remote says that nothing was added, since the library has tracks with this title, artist and album:** they may be other editions of the song, and Music does not say which of them plays. Add it at the Mac, where you see which is which. An older helper, up to 0.3.18, added the first one it found.
- **The remote says macOS did not open Music:** open it at the Mac. `helper.log` has macOS's number for the reason, after "macOS did not open it".
- **The remote says Music is not answering, at other times:** `helper.log` has a line for each question Music left unanswered, such as `Music gave no answer in 10.0 seconds: what is playing.`, and one for each command the helper did not send meanwhile. Music has stopped answering for about a minute and come back by itself. Of what is tapped in that minute, the first command at most reaches Music, when it comes back.
- **The remote shows another album's cover for a track:** with a helper before 0.3.1, a track of Apple Music that was put next has the cover of the track that played when it was put next. Music's own scripting gives that picture, and gives it again whenever the track plays. From 0.3.1 the helper has the cover of such a track from Apple's image host. With a helper before 0.3.4, a track put next before the helper was started again, as by an update, still had Music's picture, and so had a track started at the Mac itself. From 0.3.4 the helper asks Apple's search service for such a track by its title, artist and album. A helper after 0.3.5 asks for the album as well, where the service has the title in other words.
- **The remote shows no picture for a track:** `helper.log` says why, in a line such as `No picture was given for track-3629: Music has none for it.` The picture of a track that has just begun comes about five seconds in, and about 15 seconds in for a track of your library that Music streams from the cloud: Music is not asked sooner, since asking it then has stopped it answering for a minute. A track Music stopped answering over is not asked about for ten minutes.
- **The remote says Music goes on with what it was playing, after a station was chosen:** that station is on already. Music does not say which station it plays, so the helper waited 15 seconds for a change.
- **A track of a playlist plays, and Music stops after it:** that is how Music takes its command for a track of a playlist. The playlist's first track plays the playlist on, and so does the playlist chosen whole. [The protocol](PROTOCOL.md#what-plays-from-these-lists) has what plays from each list.
- **A playlist goes past some of its tracks:** Music does not play a track whose tick is off in the library, or one it has no file for. `remotectl direct playlist <id> --count`, on this Mac, says how many there are and at which places, with no title, and plays nothing.
- **The remote says Music has no file for that track:** Music holds the track as a file and the file is gone. Nothing was sent to Music, and what was playing goes on.
- **Music quit just after the passcode for Up Next was typed:** its OK was pressed with Return or Enter, which Music 1.7.3 does not survive. Open Music again. It knows the helper, and nothing has to be typed again: [Music's remotes, for Up Next](#musics-remotes-for-up-next) has it.
- **The remote says Music is showing a message on the Mac's screen:** Music has put up an alert of its own, and plays nothing until it is answered at the Mac. The helper sends it nothing that plays meanwhile, because Music keeps what it is sent and acts on all of it when the alert closes. Seen once, on Dec 24, 2026: Music was sent three choices behind such an alert and played none, and when the alert was closed nearly two hours later it acted on all of them at once and began to play. What the alert said was not seen, and the helper does not read it. `remotectl direct alert`, on this Mac, says whether the helper sees one, and asks Music nothing.
- **A choice is taken and nothing plays, with Music open,** through a helper released before that check, which is every one up to `helper-0.2.0-9216039`: look at the Mac's screen for an alert in Music.
- **The remote says Music has not let the helper control it:** System Settings, Privacy & Security, Automation, and turn on Music under RateCue Remote Helper.
- **The remote plays, pauses and searches, and shows a dash where the format belongs:** that is RateCue's part, and the helper's is in order. Look at RateCue in the Mac's menu bar. If it is not there, open RateCue. If it shows no format while a track plays, turn on **Monitor Apple Music** in its menu, which is off when RateCue is new, and see in System Settings, Privacy & Security, Automation, that Music is turned on under RateCue. With RateCue open, and up to its 0.11.4, a remote says "Unknown source format" behind a tap on the dash while monitoring is off or not allowed, as it does for a second or so at the start of any track. With RateCue not open it says that RateCue is not running.
- **The setup says that Play Next or Up Next is not set up:** a remote works without them, and the install is in order. Each can be [given later](#4-allow-what-macos-asks). A helper up to 0.3.19 names Apple Music's Home there too, which [Apple gives no Mac yet](#apple-music-for-home). It needs nothing from you.
- **The remote says macOS has not let the helper use Music's window:** the steps under [Music's window, for Play Next](#musics-window-for-play-next).
- **The remote says macOS is keeping the helper from Music's window:** macOS's question about RateCue Remote Helper and Music is likely on the Mac's screen. Answer it, and change Music to **Always** for the helper, which is step 4 there.
- **The remote says Apple Music's Home is off at the Mac:** nothing has to be done. [Apple gives this helper no Home yet](#apple-music-for-home), and a search needs none of it.
- **The remote says macOS has not yet said whether the helper may use Apple Music:** macOS's question is likely on the Mac's screen. Answer it there.
- **The remote says macOS has not let the helper use Apple Music:** it was refused at the Mac. System Settings, Privacy & Security, Media & Apple Music, and turn on RateCue Remote Helper.
- **The remote says Apple does not know this helper yet:** it says so in plain words after its words for searching, and a search needs none of it. Apple's token service has not given the helper what says which developer asks. For a helper its developer released, the developer registers its identifier at Apple's developer site with MusicKit turned on, and the helper then gets Home by itself: it asks Apple afresh each time a remote asks, and is not restarted for it. `helper home --check` asks Apple now and says what it answers, and `helper.log` has MusicKit's own words for a refusal. A helper built and signed on this Mac is told the same for good: Home takes the helper as its developer released it.
- **The remote says Apple Music did not answer, or gave no Home:** `helper.log` has why, in a line that begins `No Home was given:`, or `Home was given with what is kept at the Mac alone` where stations are kept here. The helper asks Apple again after 15 seconds, at the next time a remote asks.
- **The remote cannot find the helper:** System Settings, Privacy & Security, Local Network, and turn on RateCue Remote Helper. Or pair with the link, which holds the address.
- **A remote that was paired says that the helper cannot be reached:** what to look at on the device itself, a VPN among it, is on the page of its app, for [Android](Android/INSTALL.md#if-the-helper-cannot-be-reached) and for [iPhone, iPad and Apple TV](Apple/README.md#if-the-helper-cannot-be-reached).
- **Nothing plays and the remote says Music is not responding:** in Music itself, play any track of your library, then stop it. See [the M1 record](Trials/M1/README.md#a-state-music-does-not-come-out-of).
