# RateCue Remote: putting the app on a phone

The app is not in Google's Play Store. It comes as one file from this project's releases and is put on the phone by hand, which takes a few minutes. Android asks for leave once, because the file does not come from a store.

This is written from Dec 25 to 27, 2026, for version 0.2.0 and later, for somebody who has not installed an app from a file before. **It was followed on emulated devices alone, and on no phone or tablet yet:** from the browser on with Android 15, Chrome and Google's Play Store, and from the downloaded file on with Android 6 and Android 17. [What was seen](#what-was-seen) says which of the phone's words below were read from a screen and which were not.

The app is a remote and does nothing alone. It controls Apple Music on a Mac that runs the helper, and shows the format that RateCue reads there. [Getting it](../README.md#getting-it) has where both are to be had, and [the helper's own page](../INSTALL.md) how the helper is installed.

![A tablet and a phone with the app, both at the same track. Each shows its cover and its format, 96 kHz / 24-bit, in green. The tablet has a search of Apple Music beside it.](pictures/devices.jpg)

*The app on a tablet and on a phone. Every song, artist and cover here is made up. [More pictures](README.md#how-it-looks).*

## What you need

- **An Android phone or tablet with Android 6.0 or later,** on the same home network as the Mac. An old one kept as a remote is what the app is made for. Settings, About phone says which Android it has.
- **The Mac that plays the music, with the helper running.** Helper 0.3.4 or later has everything the app asks for except [Up Next](#4-up-next-once-for-each-mac), which needs helper 0.3.8 or later, the button that opens Music on the Mac, which needs helper 0.3.13 or later, and the explicit songs in a search and a cover for every line of Up Next, which need helper 0.3.14 or later. How far Music turns a station's track down or up needs RateCue 0.11.0 or later besides. Whether the DAC has the track's own format needs helper 0.3.15 or later and RateCue 0.11.1 or later. Two things need helper 0.3.17 or later and App 0.3.1 or later: that the app says so when Music does not play a track it has come to, and a pairing by typed digits with nothing to choose and nothing to compare. How every track was mastered needs helper 0.3.18 or later and RateCue 0.11.4 or later. The loudest tracks of a station are called out without them.
- **RateCue on the same Mac, for the format.** Open Music there, then RateCue, and turn on **Monitor Apple Music** in RateCue's menu: it is off when RateCue is new. macOS asks whether RateCue may control Music, and it needs a yes. Then play a track. Once RateCue's menu shows its format, the app does too, and [if it does not](#if-no-format-is-shown) there are four things to look at. Without RateCue the app controls Music all the same, and has no format.
- **Nothing else.** No account, no Google services and no computer. A camera helps with the pairing, and where there is none the Mac has digits to type instead.

## 1. Download the file, on the phone

1. In the phone's browser, open [the app's releases](https://github.com/troylefevre65/RateCue-Remote/releases?q=apk). If this page is open on a computer, point the phone's camera at this code, which has that address, and tap what comes up:

   <img src="releases-qr.svg" width="205" alt="A QR code with the address of the app's releases">

2. The newest is the first. Its name is "App" with a version and a build number, as in "App 0.3.1 (build 15)". At the end of its text tap **Assets**, which opens the list of its files.
3. Tap the file whose name begins `RateCue-Remote-Android` and ends in `.apk`. The others there are its checksum and the project's source.
4. The browser may say that the file might be harmful. It says so of every app that comes as a file. Tap **Download anyway**.

A phone with Android 7.0 or older may show the page and refuse the file. [If the file does not come](#if-the-file-does-not-come) has what helps.

That address leaves out the releases whose names begin "Helper", which are for the Mac. [The whole list](https://github.com/troylefevre65/RateCue-Remote/releases) has them too, and a Helper release may well stand first there.

## 2. Install it

1. Open the downloaded file: tap **Open** where the browser says the download is done. That goes away after a few seconds. The file is then in the browser's menu, under **Downloads**, and in the phone's Files app.
2. Android now asks for leave, once. Which words it uses depends on its age.
   - **Android 8 and later.** It says that for your security the phone is not allowed to install unknown apps from this source. Tap **Settings** and turn on **Allow from this source**. Android 15 then asks by itself what the next step has. Where nothing comes, go back, and if there is still no question, open the downloaded file again. The source is the browser or the Files app, whichever opened the file, and no other app is given anything.
   - **Android 6 and 7.** It says **Install blocked**. Tap **Settings**, and under Security turn on **Unknown sources**, and answer **OK** to the warning. Go back and open the downloaded file again.
3. Android asks whether to install the app. Tap **Install**.
4. On a phone with Google's Play Store, **Google Play Protect** may now say "App scan recommended", since it has not seen this app before. **Scan app** sends the file to Google and says there what came of it. To go on without that, tap **More details**, and then **Install without scanning** at the end of what opens.
5. When it says **App installed**, tap **Open**.

**Later the app is in the list of all apps,** as RateCue Remote. A swipe up on the home screen opens that list, and on an older phone the button with the dots at the bottom does. Not every home screen puts a new app's icon among its own. To have it there, hold the icon in the list and drag it out. In the row at the bottom some devices show an app of their own choosing, which changes by itself, so an icon that was there may be gone the next time.

A newer phone or tablet of Samsung's refuses such a file until its **Auto Blocker** is off. [If Android refuses](#if-android-refuses) has where that is.

The leave can be taken back afterwards, at the same switch. The app goes on working without it, and it is wanted again only to install an update.

**If a question is left before it is answered,** as by a tap on a link in it, Android says **App not installed**. Nothing is wrong then: open the downloaded file again. Play Protect has other words on other phones, as that it does not know the app's developer. Where it offers **Install anyway**, sometimes under **More details**, that goes on.

## 3. Pair it with the Mac

The app opens on "This remote is not paired". From App 0.3.1 on that screen also names the two apps that the Mac needs, and has the address of the page with both. With them on the Mac it goes on here:

1. On the Mac, open the pairing. Where RateCue's menu there has a **RateCue Remote** row, it is in that row: **Pair a Remote…**, or **Pair a Handset…** in an older RateCue. Otherwise run this in Terminal, in full, since the helper is not a command the Mac knows by a short name:

   ```sh
   "$HOME/Applications/RateCue Remote Helper.app/Contents/MacOS/ratecue-remote-helper" pair
   ```

   Either shows a QR code, and digits to type where there is no camera. Both are good for two minutes and for one remote. There are twelve digits. An older helper, up to 0.3.16, or an older RateCue shows six, and a check number beside them.
2. In the app, tap **Pair with the helper**. In App 0.2.3 and the ones before it that screen says to run `ratecue-remote-helper pair`, which Terminal does not know. Step 1 is how it goes.
3. Tap **Scan the QR code**, let the app use the camera, and point it at the code with the phone held upright. Nothing more is asked.
4. Without a camera, type the twelve digits and tap **Pair**. Nothing more is asked: the app knows by them which Mac shows them. That is with App 0.3.1 or later.

   **Where the Mac shows six digits, or the app is 0.3.0 or older,** it takes two steps more. Such an app has room for the first six of the twelve, and they are what it needs. Choose the Mac in the list the app shows, type the six digits and tap **Pair**. The app then shows a check number, and the Mac shows one too, under that name. **It is not the code you typed,** though it has six digits as well. When the two check numbers are the same, tap **It is the same**. When they are not, nothing is kept, and the code is used up: start a new pairing at the Mac.

The app now says "Connected to" and the Mac's name, and shows what plays there. The arrow at the top left opens the library, where **Search Apple Music** comes first. The mark at the top right opens Settings.

**"Apple does not know this helper yet"** is what the app says where Apple Music is searched, while nothing is searched for: under the search field in App 0.1.0, and at the end of the list there in later ones. It is so with every Mac for now, and nothing is wrong at the Mac or at the phone. The words are about Apple Music's Home, which Apple does not give this helper yet. A search needs none of it: type what to look for, and tap a song to play it.

[The helper's page](../INSTALL.md#5-pair-a-remote) has the Mac's side of the pairing, and what to allow on the Mac when the first remote connects.

## 4. Up Next, once for each Mac

Under "Connected to" the app names the track that comes next, after the words "Up Next:". A tap on that line opens the list of what is queued, in the picture's place, and a second tap puts it away. On a tablet that has the library beside the picture, the line is under the track's names. With a helper that does not have Up Next there is no such line, and it comes by itself once the helper is a newer one.

Music gives its list to the remotes it knows and to nobody else. Until it knows the helper, the line says "not set up yet". That is mended once at each Mac, for every phone and tablet paired with it. **It takes four digits, which are typed in Music, and they are not the twelve of the pairing.** The app is paired by then, and controls Music without them.

1. In the app, tap the line, and then **Show the passcode**. Four digits come up. They count for five minutes, and the app offers others after that.
2. On the Mac, select **RateCue Remote** below **Devices** in Music's sidebar, and type them there. **Do not press Return or Enter after them:** Music 1.7.3 quits when its OK is pressed with a key. When Music says "Your Remote is now able to control Music.", click **OK** with the mouse.

The list then comes by itself. If Music has quit all the same, open it again: it had taken the remote before, and asks for no digits.

## 5. For a tablet on a stand

With App 0.3.1 or later a tablet or a phone can stand somewhere and show what plays. In the app's Settings turn on **Presentation Mode**. It is off as the app comes.

The screen then stays on while Music plays, and for five minutes after. Once nobody has touched it for fifteen seconds it shows the picture, the names, the format and the position alone. Any touch brings the rest back, and does nothing else.

The first time, Android puts a note of its own over it, "Viewing full screen". Tap **Got it**, and it does not come again.

**Leave the charger plugged in,** since a screen that is lit uses the battery. **Keep the screen on,** just above it in Settings, is for another case: with it the screen stays on for as long as the app is open, whether Music plays or not.

## If the helper cannot be reached

**"The helper cannot be reached. Looking for it…"** is what the app says while it finds nobody. It goes on looking by itself, and it is back as soon as the Mac is.

1. See that the phone is on the home network's Wi-Fi, and not on a guest network or on mobile data.
2. See that the Mac is awake and that the helper runs there. RateCue's menu says so in its **RateCue Remote** row.
3. **Turn the phone's Wi-Fi off and on again,** and if that does not help, start the phone again. Try this first when a browser on the phone opens nothing either.

The last is for phones with an Android older than 14. With App 0.2.4 and the ones before it, such a phone can lose its whole network as the app finds the helper: it says that it has Wi-Fi, and nothing gets out of it. It happened to a phone with Android 7.0 on Dec 26, 2026. App 0.2.5, of the same day, finds the helper in another way there, so put that one or a later one on such a phone.

## If no format is shown

The app shows the format that RateCue reads at the Mac, and works out none of its own. Where RateCue has none, the app has "No format" there, or a dash. The pairing is not at fault then, and the controls work as before. At the Mac:

1. See that a track plays. RateCue gives a format while one does.
2. See that RateCue is open, and that **Monitor Apple Music** is on in its menu.
3. See that RateCue may control Music: in System Settings, under **Privacy & Security**, **Automation**, Music is on under RateCue.
4. See what RateCue's own menu shows, for that is what the app shows. Where it has no format either, [RateCue's guide](https://github.com/troylefevre65/RateCue/blob/main/INSTALL.md) goes on from here.

## Updating

The app fetches nothing and installs nothing by itself. Its Settings has a group, **Updates**, which says whether a newer app or a newer helper is released, and **Look for updates now** asks the Mac to look again.

To update, download the newer file and install it as above. App 0.2.4 and later have **Open the newer app's page** in that group while there is a newer one, which opens the page with the file in the phone's browser. Android asks whether to update the app that is there, and Play Protect may ask about its scan again. There is no leave to give where it was left on, and the pairing is kept.

## If the file does not come

On a phone with Android 7.0 or older, the browser may say that there are problems with the site's security certificate, or that the connection is not private, as the file is tapped. The page with the releases opens all the same. GitHub keeps the files at another place, whose certificate is of Let's Encrypt's, and Android knows that authority [since 7.1.1](https://letsencrypt.org/docs/certificate-compatibility/). Do not go on past the warning. A browser that brings its own list of authorities gets the file:

- **Firefox,** which Let's Encrypt [recommends](https://letsencrypt.org/2023/07/10/cross-sign-expiration.html) for such phones. If its **Open** does nothing when the file is there, open the file in the phone's own **Downloads** app.
- **Chrome, from version 115 on,** which is [when it took up its own list](https://chromium.googlesource.com/chromium/src/+/main/net/data/ssl/chrome_root_store/faq.md). Where the Play Store has no such update for the phone, use Firefox.

Or download the file on a computer, and copy it into the phone's Downloads folder over the USB cable.

## If Android refuses

- **"Unknown app blocked", on a phone or a tablet of Samsung's.** That is its **Auto Blocker**, which lets in apps from Samsung's store and Google's alone. By [Samsung's page](https://www.samsung.com/us/support/answer/ANS10003636) it is on as sold in devices that came with One UI 6.1.1 or later, and for an app that is safe the page has you turn it off for a while and try again. It is in Settings, under **Security and privacy**, **Auto Blocker**. Turn it on again when the app is installed. An update needs the same: with it on, the page says, an app from elsewhere is not updated. It also stops what a computer sends over the USB cable. None of it was seen here.
- **"App not installed", or that the package conflicts with one that is there.** The phone has a copy of the app that was built on somebody's computer and not released. Remove that copy first, as below. Removing it forgets the pairing, so pair again after.
- **"There was a problem parsing the package."** The phone's Android is older than 6.0, or the download broke off. Download the file again.
- **It installs no app whose developer Google has not registered.** By [Google's announcement](https://developer.android.com/developer-verification), Android phones sold with Google's services were to hold to that from Sept 30, 2026 in Brazil, Indonesia, Singapore and Thailand, and everywhere in 2027. This app's developer is not registered. By the same announcement the phone's settings for developers then have a way to let such an app in, with a day's wait the first time. None of it was seen here, and Google's page says how it stands now.

## Removing it

On the phone: Settings, Apps, RateCue Remote, **Uninstall**. That takes the app and its pairing off the phone.

The Mac still lists the remote. Where RateCue's menu there has a **RateCue Remote** row, it lists the paired remotes, and **Remove a Remote** removes one, or **Remove Handset** in an older RateCue. In Terminal the same command as for pairing, with `handsets` in the place of `pair`, shows each with its identifier, and with `forget` and that identifier removes it, as [the helper's page](../INSTALL.md#5-pair-a-remote) has it.

## What the app is allowed

- **The network,** to reach the helper on the home network. It connects to nothing else, and to nothing outside the home network. **Open the newer app's page** hands an address to the phone's browser, and it is the browser that goes there.
- **The camera,** asked for when a QR code is first to be read, and never needed.
- **Nothing more.** It has no Google services, no advertising and no analytics, and nothing of it is backed up to an account.

An old phone kept as a remote gets no security updates any more. [The helper's page](../INSTALL.md#what-it-opens-and-what-it-keeps) says what follows from that.

## Checking the file

Nobody has to. For who wants to:

- **The file's SHA-256** is in the release's text and in the `.sha256` file beside it.
- **Every released app is signed with one key,** made for this project and kept out of the repository. The SHA-256 of its certificate is `f89b29140d11ab8a2f684046f8dd2c3811cef4c2db30b962120503812718ca7a`. On a computer with the Android SDK, `apksigner verify --print-certs` and the file's name prints the certificate a file is signed with.
- **A released app is built from the commit its release is tagged on,** with [`make-release.sh`](make-release.sh). Settings in the app has that commit as "App's commit".

## What was seen

On Dec 25, 2026, on emulators of Android 6 and of Android 17 without Google's services, with a file built on the PC from commit `2a1e890` and signed with the release key, and with the stand-in for the helper:

- **Android 6:** the file was put into Downloads and opened from the PC, as a tap on it there opens it. That brought "Install blocked", with **Settings**. Security there has **Unknown sources**, and a warning to answer **OK**. The file opened again brought the question, **Install**, "App installed." and **Open**.
- **Android 17:** the file tapped in the Files app brought a warning with **Continue**, then "Install this app?" with **Install**, then "App installed" with **Open**. It did not ask for **Allow from this source**, since the Files app there is the system's own.
- **On both** the app opened unpaired, was paired with the stand-in by a pairing link, and connected. On Android 6 a search of Apple Music brought the stand-in's songs, and Settings had its groups. On Android 17 Settings had the commit the file was built from.
- **Not seen:** any of it on a phone. A download in a browser, and the words Android 8 and later use for a browser's leave, which are given above as Android has had them since 8.0. A phone with Google's Play Store, and what its scanning says of this app. A newer file installed over an older one. The released app against the real helper. No app was released yet when this was seen.
- **Since then:** the first app was released at 09:41 that morning, as `app-0.1.0-e4e8d7a`, with the same code as the file above. The released file itself was installed on the emulator of Android 6 at 12:54 that afternoon, for the trial that follows, and on no phone.
- **A newer file over an older one, at 12:55 that afternoon,** on the emulator of Android 6. The released 0.1.0 was paired with the stand-in by a pairing link. Then a file of 0.1.1, built on the PC from commit `1754d9d` and signed with the release key, was put into Downloads and opened from the PC, as a tap on it there opens it. Android asked "Do you want to install an update to this existing application? Your existing data will not be lost.", with **Install**, and then said "App installed.", with **Open**. The app opened connected, with the pairing it had, and the stand-in was told that 0.1.1 (2) had come in the place of 0.1.0 (1). Settings began with "This remote" and its version. A station kept at the stand-in's Mac stood first on the start page, played at a tap, and a tap on it again was said plainly. The app wrote nothing to the phone's log.
- **The same file on the emulator of Android 17, at 12:58,** installed afresh from the PC: paired by a link, connected, Settings and the start page as on Android 6.
- **Released, at 12:59:** App 0.1.1 (build 2), as `app-0.1.1-44807e8`, with the code of that file.
- **On a phone, at 13:01:** the released file was put on a phone with Android 7.0 from the PC over USB. The phone had a copy that was built on the PC, which was removed first, as [If Android refuses](#if-android-refuses) has it. The app opened with "This remote is not paired" and **Pair with the helper**, and a minute later it was paired with the helper on the Mac and connected, with the version and the commit of the release in its Settings.
- **0.1.2 over the released 0.1.1, at 13:53 that afternoon,** on the emulator of Android 6. The released 0.1.1 was paired with the stand-in by a pairing link. Then a file of 0.1.2, built on the PC from commit `3a8a509` and signed with the release key, was installed over it from the PC. The app opened connected, with the pairing it had, the stand-in was told that 0.1.2 (3) had come in the place of 0.1.1 (2), and the launcher had the app's new icon, which is what 0.1.2 brings. The same file was installed afresh on the emulator of Android 17 a minute later, paired by a link and connected.
- **Released, at 13:56:** App 0.1.2 (build 3), as `app-0.1.2-3c60d53`, with the code of that file.
- **An update on a phone, at 13:57:** the released 0.1.2 was put on a phone with Android 7.0 from the PC over USB, over the released 0.1.1 it had. Android took it as an update: it has the app as first installed at 13:01 and updated at 13:57. The phone was asleep, and the app was not opened from the PC. Google's Play Store on that phone looked at the file as it was installed, by the phone's log, and did not stop it.
- **The app opened on that phone after the update, at 13:59,** with the pairing it had: the helper at the Mac was told of 0.1.2 (3), and nothing was paired anew.
- **0.2.0 over the released 0.1.2, at 17:01 that afternoon,** on the emulator of Android 6. The released 0.1.2 was paired with the stand-in by a pairing link. Then a file of 0.2.0, built on the PC from commit `ad34105` and signed with the release key, was installed over it from the PC. The app opened connected, with the pairing it had, and the stand-in was told that 0.2.0 (4) had come in the place of 0.1.2 (3). Up Next said "not set up yet", its passcode came at a tap, and the list came once the digits were typed at the stand-in. With a stand-in that has no Up Next, as the released helper 0.3.7 has none, there was no line for it, and a song put next was answered as in 0.1.2. When the stand-in had it again the line was there, with nothing done to the app. The app wrote nothing to the phone's log.
- **The same file on a phone, at 17:06:** put on a phone with Android 7.0 from the PC over USB, over the released 0.1.2 it had. Android took it as an update of the app first installed at 13:01, and the installed file has the checksum of the one that was made. The phone was asleep, and the app was not opened from the PC. Looked at there at 17:28, the app was connected by the pairing it had. This file is not a release.
- **And on the emulator of Android 17, at 17:14,** installed afresh from the PC: paired by a link and connected. The line named the track that comes, a tap brought the list, and Settings had 0.2.0 (4) and the commit.
- **A later file of 0.2.0 over that one, at 17:51,** on the same emulator, of commit `ab3df65`, which has the words about Return and Enter. The pairing was kept, the words stood under the digits, the digits brought the list, and Settings had the new commit. This file is not a release either.
- **Released, at 18:01:** App 0.2.0 (build 4), as `app-0.2.0-c85908b`, with the code of that file.
- **On the phone with Android 7.0, at 18:01:** the released 0.2.0 was put there from the PC over USB, over the earlier file of 0.2.0. Android took it as an update of the app first installed at 13:01, and the installed file has the checksum of the released one. The phone was asleep, and the app was not opened from the PC. Looked at there at 18:10, the app was connected by the pairing it had.
- **0.2.1 over the released 0.2.0, at 19:04 that evening,** on an emulated 10-inch tablet with Android 17. The file was built on the PC from commit `9bee26e` and signed with the release key. Android took it as an update of the app installed there at 18:24, and the installed file has the checksum of the one that was made. The app opened connected, with the pairing it had, and Settings had 0.2.1 (5) and the commit.
- **The same file on an emulated 8.7-inch tablet with Android 17, at 19:05,** installed afresh from the PC. The app opened with "This remote is not paired" and **Pair with the helper**, was paired by a link, and connected. On its side it had the library and Now Playing side by side, at Android's usual display size and at the step above it.
- **Released, at 19:07:** App 0.2.1 (build 5), as `app-0.2.1-76c565f`, with the code of that file. The released file was put on both of those emulated tablets a minute later and ran there.
- **0.2.2 over the released 0.2.1, at 22:18 that evening,** on an emulated 8.7-inch tablet with Android 14. The released 0.2.1 had been installed there at 22:12 and paired by the tablet's camera. The file of 0.2.2 was built on the PC from commit `12ea37d` and signed with the release key. The app opened connected, with the pairing it had, and wrote nothing to the tablet's log. At 22:20 the same file went over the released 0.2.0 on the emulator of Android 6, and kept the pairing there and the light look that had been chosen. This file is not a release.
- **The same file on an emulated 8.7-inch tablet with Android 17, at 22:22,** installed afresh from the PC: from "This remote is not paired" through Android's question about the camera, which was open while the tablet was turned, to Now Playing.
- **A later file of 0.2.2 over that one, at 22:38,** on both of those tablets, of commit `909a4ba`, which marks one line alone among songs of one name. The pairing was kept, and Settings had 0.2.2 (6) and the commit. **Afresh on an emulated 8-inch tablet with Android 11, at 22:40,** the same file was paired by the camera with the tablet turned as well. It is not a release either.
- **Released, at 22:51:** App 0.2.2 (build 6), as `app-0.2.2-d660743`, with the code of that file. The released file was put on the emulated tablet with Android 11 two minutes later and ran there.
- **On the phone with Android 7.0, at 22:51:** the released 0.2.2 was put there from the PC over USB, over the released 0.2.0. At the first try the cable's link dropped, and the phone kept 0.2.0 as it was. At the second Android took it as an update of the app first installed at 13:01, and the installed file has the checksum of the released one. Nothing was tapped. Looked at there at 22:58, the app was connected by the pairing it had, and Settings had 0.2.2 (6) and the commit.
- **0.2.3 over 0.2.2, from 00:51 to 00:54 on Dec 26, 2026.** The file was built on the PC from commit `f5bdfa2` and signed with the release key. It went over the released 0.2.2 on the emulator of Android 6 and on emulated small tablets with Android 11 and 17, and over the last trial file of 0.2.2 on one with Android 14. Each opened connected, with the pairing it had. Settings had 0.2.3 (7) and the commit, and the app wrote nothing to the log. **Afresh on the emulator of Android 17, at 00:51,** it was paired by a link and connected. On both emulated phones, and on the tablet with Android 17 held on its side, the code stood in sight while it was typed. This file is not a release.
- **A later file of 0.2.3, at 02:10 that night,** of commit `31289f6`. On the emulator of Android 6 it went over the released 0.2.2 and opened connected, with the pairing it had. On emulated devices with Android 11, 14 and 17 it went over earlier files of 0.2.3 or was installed afresh. It is not a release either.
- **A third file of 0.2.3, at 02:42 that night,** of commit `0caf0c4`, went over the one before on all five of those devices, with Android 6, 11, 14 and 17. Each opened connected, with the pairing it had, and Settings had 0.2.3 (7) and the commit. It is not a release either.
- **A fourth file of 0.2.3, at 03:43 that night,** of commit `1a22a64`, went over earlier files of 0.2.3 on the same five, and each opened connected, with the pairing it had. It is not a release either.
- **That file over the released 0.2.2, from 04:05 to 04:14 that night,** since it is the step an installed app will take. On the emulators of Android 6 and of the 8.7-inch tablet with Android 14 the released 0.2.2 was installed afresh and paired by a link, and the file went over it. Both opened connected, with the pairing they had, and passed all 15 checks of [the second script](README.md#the-app-as-it-is-released-by-its-screens). On Android 6 it was done once more with the light look and "Keep the screen on" chosen in 0.2.2. Both were kept.
- **A fifth file of 0.2.3, at 04:51 that night,** of commit `f441e31`. On the emulator of Android 17, at 05:06, and on an emulated 7-inch tablet with Android 6, at 05:07, it went over the released 0.2.2, which had been installed there afresh and paired by a link. On four others, with Android 6, 11, 14 and 17, it went over earlier files of 0.2.3. Each opened connected, with the pairing it had, and passed all 17 checks that the second script has by now. It is not a release either.
- **A sixth file of 0.2.3, at 05:18 that night,** of commit `63014d6`. On an emulated 8-inch tablet with Android 11 it went over the released 0.2.2, installed there afresh and paired by a link, and on five others over earlier files of 0.2.3. Each opened connected, with the pairing it had. On the emulator of Android 6 it was installed afresh and paired by the typed code. It passed the same 17 checks on all seven. It is not a release either.
- **The newest file of 0.2.3, at 06:02 that morning,** of commit `b71eda3`. On the emulator of Android 7.0, which is the version the owner's phone has, it went over the released 0.2.2, installed there afresh and paired by a link. On the emulator of Android 6 it was installed afresh and paired by a link, and on six others, with Android 6, 11, 14 and 17, it went over earlier files of 0.2.3. All eight opened connected, each update with the pairing it had, and passed the same 17 checks. This file is not a release either.
- **Released, at 10:04 on Dec 26, 2026:** App 0.2.3 (build 7), as `app-0.2.3-6e12ee0`, with the code of that file. The released file itself went over that one on the emulator of Android 7.0, opened connected with the pairing it had, and passed the same 17 checks at 10:07. **It is on the owner's phone since 10:04:53,** at the owner's word, over USB, with nothing tapped: over the released 0.2.2, with the checksum of the released file. Looked at there at 11:27 that day, at the owner's word: woken from sleep, the app had its connection to the helper on the Hi-Fi Mac again in less than five seconds, by the pairing it had, and Settings named App 0.2.3 (7) of `6e12ee0`. [The record](TRIALS.md#dec-26-2026) has the rest.
- **The whole way, from the browser to Now Playing,** from 12:01 to 12:10 on Dec 26, 2026, on an emulated small tablet with Android 15, Chrome and Google's Play Store, with no account signed in. The released 0.2.3 was found by the address above and downloaded, after **Assets** and **Download anyway**. "For your security, your tablet currently isn't allowed to install unknown apps from this source." had **Settings**. As **Allow from this source** was turned on, "Do you want to install this app?" came by itself. This page said until then to go back at that point: that put the question away, and the file had to be opened again. After **Install** came Play Protect's "App scan recommended", with "Play Protect hasn't seen this app before. To protect your device and data, send this app to Google for a security scan." It had **Scan app** and **Don't install app**, and under **More details** also **Install without scanning**, which was tapped. "App installed." had **Open**, and what was installed has the checksum of the released file. The app was let use the camera, read the stand-in's code with it, and was paired and connected in less than a second.
- **An update from a downloaded file, at 12:14 that day,** on the same tablet. The released 0.2.2 had been downloaded, installed and paired a minute before. The released 0.2.3 was opened from Chrome's list of downloads. No leave was asked for. "Do you want to update this app?" had **Update**, Play Protect asked as before, and the app opened connected, with the pairing it had. In between, a tap on Play Protect's link to its help had ended one installation with "App not installed.", and the file opened again went on without a question.
- **An old phone and the file, from 12:26 to 12:30 that day,** on the emulator of Android 6, with a trial file of the app that called itself 0.2.1 and was paired. That Android's own browser said "There are problems with the security certificate for this site." when the released file was asked for. By its log it had found no authority it trusts, and it was closed by a fault of its own when the warning was passed. Firefox 128 brought the file, with the checksum of the released one. Its **Open** did nothing there. From the phone's **Downloads** app came the question about an update, and the app opened connected, with the pairing it had.
- **From the app's own Settings to the newer app, from 12:23 to 12:25 that day,** on the tablet with Android 15, with the same trial file. The stand-in named the released 0.2.3 as the newest. **Open the newer app's page** opened its page in Chrome, and from there it went on as above, to the app connected by the pairing it had.
- **Released, at 15:39 on Dec 26, 2026:** App 0.2.4 (build 8), as `app-0.2.4-49d65ad`, with the code of a file built at `2fd8705` a quarter of an hour before. The released file went over that one on emulated devices with Android 6, 7.0 and 17, opened connected with the pairing it had, and passed all 18 checks of the second script on each by 15:43. **It is on the owner's phone since 15:42:00,** at the owner's word, over USB, with nothing tapped: over the released 0.2.3, with the checksum of the released file. Android has it as an update of the app first installed at 13:01 the day before.
- **On a tablet that is not emulated, at 16:00 on Dec 26, 2026:** the released 0.2.4 was put on the owner's tablet, an 8.7-inch one with Android 16, at the owner's word, over USB, with nothing tapped. The installed file has the checksum of the released one. The owner paired it at 16:05 by the typed code, which came to nothing at the check number, and a minute later by the QR code, and it connected at once.
- **0.2.5 over 0.2.4, from 16:32 to 16:58 that day.** Three files were built on the PC and signed with the release key, the last of them from commit `d5fd1c9`. They went over files of 0.2.4 and over one another on six emulated devices, with Android 6, 7.0, 11, 14, 16 and 17. Each opened connected, with the pairing it had, and passed the 18 checks of the second script. None of them is a release.
- **Released, at 17:03 on Dec 26, 2026:** App 0.2.5 (build 9), as `app-0.2.5-5636530`, with the code of the last of those files. The released file went over that one on emulated devices with Android 6, 7.0 and 16, opened connected with the pairing it had, and passed all 18 checks on each from 17:10 to 17:14. **It is on the owner's tablet since 17:03:30 and on the owner's phone since 17:03:50,** at the owner's word, over USB, with nothing tapped: over the released 0.2.4, with the checksum of the released file. The app was in front on the tablet, and an update closes it. Opened again, it was connected at 17:04 by the pairing it had. The phone was asleep before and after.
- **Released, at 18:11 on Dec 26, 2026:** App 0.2.6 (build 10), as `app-0.2.6-fe14af5`, with the code of a file built at `a0aaf43` a quarter of an hour before. That one had passed the 18 checks on six emulated devices, with Android 6, 7.0, 11, 14, 16 and 17, from 17:59 to 18:06. The released file went over it on three of them, with Android 6, 7.0 and 16, opened connected with the pairing it had, and passed all 18 checks on each from 18:12 to 18:15. **It is on the owner's tablet since 18:12:08 and on the owner's phone since 18:12:27,** at the owner's word, over USB, with nothing tapped: over the released 0.2.5, with the checksum of the released file. The tablet had its own home screen in front, and the phone was asleep before and after.
- **Released, at 19:00 on Dec 26, 2026:** App 0.2.7 (build 11), as `app-0.2.7-bb60d6a`, with the code of a file built at `3439b90` twenty minutes before. That one had passed the 19 checks on six emulated devices, with Android 6, 7.0, 11, 14, 16 and 17, from 18:40 to 18:49. The released file went over it on three of them, with Android 6, 7.0 and 16, opened connected with the pairing it had, and passed all 19 checks on each from 19:02 to 19:06. **It is on the owner's tablet since 19:00:56 and on the owner's phone since 19:01:15,** at the owner's word, over USB, with nothing tapped from the PC: over the released 0.2.6, with the checksum of the released file. Both were awake, with their own home screens in front. Opened there within the next minute, each was connected by the pairing it had.
- **Released, at 22:08 on Dec 26, 2026:** App 0.2.8 (build 12), as `app-0.2.8-fbcc346`, with the code of a file built at `a4bff10` five minutes before. That one had passed the 19 checks on three emulated devices, with Android 7.0, 16 and 17, from 22:03 to 22:06. The released file went over it on the same three, opened connected with the pairing it had, and passed all 19 checks on each from 22:09 to 22:12. **It is on the owner's tablet since 22:09:02 and on the owner's phone since 22:09:22,** at the owner's word, over USB, with nothing tapped from the PC: over the released 0.2.7, with the checksum of the released file. The app was in front on the tablet, and an update closes it. The phone was asleep a few seconds after. Opened there by the owner two minutes later, the app was connected by the pairing it had, with the track, its cover, the format and the line of Up Next.
- **Released, at 23:53 on Dec 26, 2026:** App 0.2.9 (build 13), as `app-0.2.9-1ecd0c2`, with the code of a file built at `b87078f` nine minutes before. That one went over the released 0.2.8 on three emulated devices, with Android 7.0, 16 and 17, opened connected with the pairing it had, and passed the 19 checks on each from 23:44 to 23:47. The released file went over it on the same three and passed all 19 checks on each from 23:54 to 23:57. **It is on the owner's tablet since 23:53:24 and on the owner's phone since 23:53:42,** at the owner's word, over USB, with nothing tapped from the PC: over the released 0.2.8, with the checksum of the released file. The tablet was awake, with its own home screen in front half a minute after, and the phone was asleep.
- **Released, at 11:54 on Dec 27, 2026:** App 0.3.0 (build 14), as `app-0.3.0-8c51c6b`, with the code of a file built at `886380d` ten hours before. That one went over the released 0.2.9 on four emulated devices, with Android 6.0, 7.0, 16 and 17, opened connected with the pairing it had, and passed the 19 checks on each from 01:57 to 02:09. The released file went over the released 0.2.9 on two of them, with Android 7.0 and 17, and over the one before it with Android 16, and passed all 19 checks on each from 11:55 to 11:59. **It is on the owner's tablet since 11:54:29 and on the owner's phone since 11:54:48,** at the owner's word, over USB, with nothing tapped from the PC: over the released 0.2.9, with the checksum of the released file. Both were asleep. Opened on the phone by the owner by 12:01, the app was connected by the pairing it had, with the track, its cover, the format, the level and the line of Up Next.
- **Released, at 18:14 on Dec 27, 2026:** App 0.3.1 (build 15), as `app-0.3.1-e2a595b`, with the code of a file built at `497eddf` twenty minutes before. That one went over the released 0.3.0 on three emulated devices, with Android 7.0, 16 and 17, opened connected, and passed the 19 checks on each from 17:53 to 17:58. The released file went over the released 0.3.0 on the same three, opened connected, and passed all 19 checks on each from 18:16 to 18:20. **It is on the owner's tablet since 18:14:45 and on the owner's phone since 18:15:05,** at the owner's word, over USB, with nothing tapped from the PC: over the released 0.3.0, with the checksum of the released file. Both were asleep. Opened on the tablet by the owner at 20:55, the app was connected within seven seconds by the pairing it had, with the track, its cover, the format, the level and the line of Up Next. Its icon was in the list of all apps and on no page of the home screen, since it had come there over USB.
- **Still not seen:** the steps above followed on a phone or a tablet that is not emulated. What Play Protect says after **Scan app**, which was not tapped. The leave as Android 8 to 14 ask for it, Chrome on a phone with Android 7.0, and Samsung's Auto Blocker.
