# RateCue Remote: putting the app on a phone or tablet

The app is not in Google's Play Store. It comes as one file from this project's releases, and you put it on the device by hand, which takes a few minutes. Android asks for leave once, because the file does not come from a store.

This page is for whoever has not installed an app from a file before. **The steps were followed on my own tablet,** with Android 16, and on emulated devices with Android 6, 15 and 17. My phone got the app over a USB cable instead. On yours Android may word a step a little differently. [What was seen](#what-was-seen) says more.

The app is a remote and does nothing alone. It controls Apple Music on a Mac that runs the helper, and shows the format that RateCue reads there. [Getting it](../README.md#getting-it) has where both are to be had, and [the helper's own page](../INSTALL.md) how the helper is installed.

![A tablet and a phone with the app, both at the same track. Each shows its cover and its format, 96 kHz / 24-bit, in green. The tablet has a search of Apple Music beside it.](pictures/devices.jpg)

*The app on a tablet and on a phone. Every song, artist and cover here is made up. [More pictures](README.md#how-it-looks).*

## What you need

- **An Android phone or tablet with Android 6.0 or later,** on the same home network as the Mac. An old one kept as a remote is what the app is made for. Settings, About phone says which Android it has.
- **The Mac that plays the music, with the helper running.** Take the newest helper and the newest app. An older one works too, and [lacks some things](#with-an-older-helper-ratecue-or-app).
- **RateCue on the same Mac, for the format.** Open Music there, then RateCue, and turn on **Monitor Apple Music** in RateCue's menu: it is off when RateCue is new. macOS asks whether RateCue may control Music, and it needs a yes. Then play a track. Once RateCue's menu shows its format, the app does too, and [if it does not](#if-no-format-is-shown) there are four things to look at. Without RateCue the app controls Music all the same, and has no format.
- **Nothing else.** No account, no Google services and no computer. A camera helps with the pairing, and where there is none the Mac has digits to type instead.

## 1. Download the file, on the phone

1. In the phone's browser, open [the app's releases](https://github.com/troylefevre65/RateCue-Remote/releases?q=apk). If this page is open on a computer, point the phone's camera at this code, which has that address, and tap what comes up:

   <img src="releases-qr.svg" width="205" alt="A QR code with the address of the app's releases">

2. The newest is the first. Its name is "App" with a version and a build number, as in "App 0.4.3 (build 20)". At the end of its text tap **Assets**, which opens the list of its files.
3. Tap the file whose name begins `RateCue-Remote-Android` and ends in `.apk`. The others there are its checksum and the project's source.
4. The browser may say that the file might be harmful. It says so of every app that comes as a file. Tap **Download anyway**.

A phone with Android 7.0 or older may show the page and refuse the file. [If the file does not come](#if-the-file-does-not-come) has what helps.

That address leaves out the releases whose names begin "Helper", which are for the Mac. [The whole list](https://github.com/troylefevre65/RateCue-Remote/releases) has them too, and a Helper release may well stand first there.

## 2. Install it

1. Open the downloaded file: tap **Open** where the browser says the download is done. That goes away after a few seconds. The file is then in the browser's menu, under **Downloads**, and in the phone's Files app.
2. Android now asks for leave, once. Which words it uses depends on its age.
   - **Android 8 and later.** It says that for your security the phone is not allowed to install unknown apps from this source. Tap **Settings** and turn on **Allow from this source**. Android 15 and 16 then ask by themselves what the next step has. Where nothing comes, go back, and if there is still no question, open the downloaded file again. The source is the browser or the Files app, whichever opened the file, and no other app is given anything.
   - **Android 6 and 7.** It says **Install blocked**. Tap **Settings**, and under Security turn on **Unknown sources**, and answer **OK** to the warning. Go back and open the downloaded file again.
3. Android asks whether to install the app. Tap **Install**.
4. On a phone with Google's Play Store, **Google Play Protect** may now say "App scan recommended", since it has not seen this app before. **Scan app** sends the file to Google and says there what came of it. On my tablet that took less than half a minute, and "This app looks safe" had **Install** to go on with. To do without the scan, tap **More details**, and then **Install without scanning** at the end of what opens.
5. When it says **App installed**, tap **Open**.

**Later the app is in the list of all apps,** as RateCue Remote. A swipe up on the home screen opens that list, and on an older phone the button with the dots at the bottom does. Not every home screen puts a new app's icon among its own. To have it there, hold the icon in the list and drag it out. In the row at the bottom some devices show an app of their own choosing, which changes by itself, so an icon that was there may be gone the next time.

**"Google Play Store has stopped"** came on my old phone, which has Android 7.0, whenever a newer version of the app was put on it. It is Google's program that stops there, and not this app. Tap **Close app**. The app is installed all the same.

A newer phone or tablet of Samsung's refuses such a file until its **Auto Blocker** is off. [If Android refuses](#if-android-refuses) has where that is.

The leave can be taken back afterwards, at the same switch. The app goes on working without it, and it is wanted again only to install an update.

**If a question is left before it is answered,** as by a tap on a link in it, Android says **App not installed**. Nothing is wrong then: open the downloaded file again. Play Protect has other words on other phones, as that it does not know the app's developer. Where it offers **Install anyway**, sometimes under **More details**, that goes on.

## 3. Pair it with the Mac

The app opens on "This remote is not paired". That screen names the two apps that the Mac needs, and has the address of the page with both. With them on the Mac it goes on here:

1. On the Mac, open RateCue's menu and choose **RateCue Remote**, then **Pair a Remote…**. Without RateCue, run this in Terminal, in full, since the helper is not a command the Mac knows by a short name:

   ```sh
   "$HOME/Applications/RateCue Remote Helper.app/Contents/MacOS/ratecue-remote-helper" pair
   ```

   Either shows a QR code and twelve digits. Both are good for two minutes and for one remote.
2. In the app, tap **Pair with the helper**.
3. Tap **Scan the QR code**, let the app use the camera, and point it at the code with the phone held upright. Nothing more is asked.
4. Without a camera, type **all twelve digits** and tap **Pair**. Nothing more is asked: the app knows by them which Mac shows them. A Mac that shows six has [an older helper or RateCue](#with-an-older-helper-ratecue-or-app), and it takes two steps more.

The app now says "Connected to" and the Mac's name, and shows what plays there. The arrow at the top left opens the library, where **Search Apple Music** comes first. The mark at the top right opens Settings. [Using the app](USING.md) goes on from here, on one short page.

**"Apple Music's Home is off at the Mac"** or **"Apple does not know this helper yet"** is what the app says where Apple Music is searched, at the end of the list, while nothing is searched for. With every Mac it is one of the two for now, and nothing is wrong at the Mac or at the phone. The words are about Apple Music's Home, which Apple does not give this helper yet. A search needs none of it: type what to look for, and tap a song to play it.

[The helper's page](../INSTALL.md#5-pair-a-remote) has the Mac's side of the pairing, and what to allow on the Mac when the first remote connects.

## 4. Up Next, once for each Mac

Under "Connected to" the app names the track that comes next, after the words "Up Next:". A tap on that line opens the list of what is queued, in the picture's place, and a second tap puts it away. On a tablet that has the library beside the picture, the line is under the track's names.

Music gives its list to the remotes it knows and to nobody else. Until it knows the helper, the line says "not set up yet". That is mended once at each Mac, for every phone and tablet paired with it. **It takes four digits, which are typed in Music, and they are not the twelve of the pairing.** The app is paired by then, and controls Music without them.

1. In the app, tap the line, and then **Show the passcode**. Four digits come up. They count for five minutes, and the app offers others after that.
2. On the Mac, select **RateCue Remote** below **Devices** in Music's sidebar, and type them there. **Do not press Return or Enter after them:** Music 1.7.3 quits when its OK is pressed with a key. When Music says "Your Remote is now able to control Music.", click **OK** with the mouse.

The list then comes by itself. If Music has quit all the same, open it again: it had taken the remote before, and asks for no digits.

## 5. For a tablet on a stand

In the app's Settings turn on **Presentation Mode**. The screen then stays on while Music plays, and [shows what plays alone](USING.md#leave-it-standing) once nobody has touched it for a while. It is off as the app comes. **Leave the charger plugged in,** since a screen that is lit uses the battery.

The first time, Android puts a note of its own over it, "Viewing full screen". Tap **Got it**, and it does not come again.

**Keep the screen on,** just above it in Settings, is for another case: with it the screen stays on for as long as the app is open, whether Music plays or not.

## If the helper cannot be reached

**"The helper cannot be reached. Looking for it…"** is what the app says while it finds nobody. It goes on looking by itself, and it is back as soon as the Mac is.

1. See that the phone is on the home network's Wi-Fi, and not on a guest network or on mobile data.
2. See that the Mac is awake and that the helper runs there. RateCue's menu says so in its **RateCue Remote** row.
3. **See whether a VPN is on.** The phone shows a small key at the top of its screen then. A VPN can take what is meant for the Mac along with everything else, and the app says so. Many VPN apps have a setting that leaves the home network alone. In Proton VPN it is [**LAN connections**](https://protonvpn.com/support/lan-connections), and in Mullvad [**Local network sharing**](https://mullvad.net/en/help/using-mullvad-vpn-on-android). Turn it on, or turn the VPN off while you use the remote.
4. **Turn the phone's Wi-Fi off and on again,** and if that does not help, start the phone again. Try this first when a browser on the phone opens nothing either.

**"The pairing can no longer be read"** has nothing to do with the Mac. The phone's own key store did not open the pairing as the app started. The pairing may still be there, so close the app in the list of recent apps first, and open it again. If it says the same then, pair it again.

## If no format is shown

The app shows the format that RateCue reads at the Mac, and works out none of its own. Where RateCue has none, the app has "No format" there, or a dash. The pairing is not at fault then, and the controls work as before. At the Mac:

1. See that a track plays. RateCue gives a format while one does.
2. See that RateCue is open, and that **Monitor Apple Music** is on in its menu.
3. See that RateCue may control Music: in System Settings, under **Privacy & Security**, **Automation**, Music is on under RateCue.
4. See what RateCue's own menu shows, for that is what the app shows. Where it has no format either, [RateCue's guide](https://github.com/troylefevre65/RateCue/blob/main/INSTALL.md) goes on from here.

## Updating

The app fetches nothing and installs nothing by itself. Its Settings has a group, **Updates**, which says whether a newer app or a newer helper is released, and **Look for updates now** asks the Mac to look again.

To update, download the newer file and install it as above. While there is a newer one, that group has **Open the newer app's page**, which opens the page with the file in the phone's browser. Android asks whether to update the app that is there, and Play Protect may ask about its scan again. There is no leave to give where it was left on, and the pairing is kept.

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

The Mac still lists the remote. The **RateCue Remote** row of RateCue's menu there lists the paired remotes, and **Remove a Remote** removes one. In Terminal the same command as for pairing, with `handsets` in the place of `pair`, shows each with its identifier, and with `forget` and that identifier removes it, as [the helper's page](../INSTALL.md#5-pair-a-remote) has it.

## What the app is allowed

- **The network,** to reach the helper on the home network. It connects to nothing else, and to nothing outside the home network. **Open the newer app's page** hands an address to the phone's browser, and it is the browser that goes there.
- **The camera,** asked for when a QR code is first to be read, and never needed.
- **Nothing more.** It has no Google services, no advertising and no analytics, and nothing of it is backed up to an account.

An old phone kept as a remote gets no security updates any more. [The helper's page](../INSTALL.md#what-it-opens-and-what-it-keeps) says what follows from that.

## Checking the file

Nobody has to. For whoever wants to:

- **The file's SHA-256** is in the release's text and in the `.sha256` file beside it.
- **Every released app is signed with one key,** made for this project and kept out of the repository. The SHA-256 of its certificate is `f89b29140d11ab8a2f684046f8dd2c3811cef4c2db30b962120503812718ca7a`. On a computer with the Android SDK, `apksigner verify --print-certs` and the file's name prints the certificate a file is signed with.
- **A released app is built from the commit its release is tagged on,** with [`make-release.sh`](make-release.sh). Settings in the app has that commit as "App's commit".

## With an older helper, RateCue or app

The app works with helper 0.3.4 and later. These need newer ones:

| For this | Helper | And |
| --- | --- | --- |
| Up Next | 0.3.8 | |
| The button that opens Music on the Mac | 0.3.13 | |
| The explicit songs in a search, and a cover for every line of Up Next | 0.3.14 | |
| How far Music turns a station's track down or up | 0.3.14 | RateCue 0.11.0 |
| Whether the DAC has the track's own format | 0.3.15 | RateCue 0.11.1 |
| That the app says so when Music does not play a track it has come to | 0.3.17 | App 0.3.1 |
| A pairing by typed digits with nothing to choose and nothing to compare | 0.3.17 | App 0.3.1 |
| How every track was mastered | 0.3.18 | RateCue 0.11.4 |
| Lyrics on a tablet | 0.3.19 | App 0.4.0 |

**A Mac that shows six digits** has a helper up to 0.3.16, or an older RateCue, and shows a check number beside them. An app up to 0.3.0 takes six too, the first six of the twelve. Choose the Mac in the list the app shows, type the six digits and tap **Pair**. The app then shows a check number, and the Mac shows one too, under that name. **It is not the code you typed,** though it has six digits as well. When the two check numbers are the same, tap **It is the same**. When they are not, nothing is kept, and the code is used up: start a new pairing at the Mac.

**App 0.2.4 and the ones before it** can take a phone with an Android older than 14 off its whole network as they find the helper: the phone says that it has Wi-Fi, and nothing gets out of it. It happened to a phone with Android 7.0 on Dec 26, 2026. Turn the Wi-Fi off and on again, or start the phone again, and put a later app on it.

**App 0.2.3 and the ones before it** say to run `ratecue-remote-helper pair` on the Mac, which Terminal does not know. [Step 1 of the pairing](#3-pair-it-with-the-mac) is how it goes.

## What was seen

- **The whole way, from the browser to Now Playing,** on Dec 26, 2026, with App 0.2.3 on an emulated tablet with Android 15, Chrome and Google's Play Store, and an update from a downloaded file there after it.
- **The same way on my own tablet,** with Android 16, on Dec 29, 2026: App 0.4.3 over the version before it, through the tablet's own browser, up to the app that was connected again by the pairing it had.
- **From the downloaded file on,** on emulated phones with Android 6 and Android 17. On the one with Android 6 its own browser refused the file, and Firefox brought it.
- **Each release since,** installed over the one before on emulated devices, and over a USB cable on my phone with Android 7.0 and, up to App 0.4.2, on my tablet. The pairing was kept each time.
- **Not seen yet:** the steps of this page on a phone that is not emulated, or on any such device that has never had the app. The leave as Android 8 to 14 ask for it, Chrome on a phone with Android 7.0, and Samsung's Auto Blocker.

[The record of every installation](TRIALS.md#every-installation) has the times and the files.
