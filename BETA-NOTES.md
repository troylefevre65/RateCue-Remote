# RateCue Remote: the first beta

**What to know before you try it**

> **A draft of Dec 29, 2026. The beta is not out.** [BETA.md](BETA.md) has what it waits for. This note is taken away then, and so are those below that begin "To fill in".

RateCue Remote controls Apple Music on the Mac that feeds your hi-fi, from an Android phone or tablet. From your chair you search Apple Music, play what you find, see what comes next, and see the sample rate and bit depth of what plays, as RateCue reads them on the Mac. It is free and its source is open. It has no account, no advertising and no analytics.

I made it for my own hi-fi, and it has run on my two Macs and nowhere else. On yours some things may go differently. Finding them is what this beta is for.

## What you need

- **A Mac that plays your music,** with Apple silicon and macOS 15 or later. It has been tried with macOS 27.3 and 27.3.1 alone. The account that runs Music has to stay logged in. Once it is set up, [the Mac needs no display](INSTALL.md#a-mac-without-a-display).
- **An Apple Music subscription,** to play what a search finds.
- **An Android phone or tablet** with Android 6.0 or later, on the same home network as the Mac. An old one will do.

**There is no app for iPhone, iPad or Apple TV that you could install yet.** [It is being made](Apple/README.md), and so far it is on my own devices alone. Whoever knows Xcode can [build it from its source](Apple/README.md#how-it-gets-onto-a-device), with an Apple Account of their own, which nobody has tried yet.

**In three cases it does not work as it should yet:**

- **Your Apple Music account is of another country than the United States.** The helper searches the store of the United States. An album may be missing there, or may not play for you.
- **Music on your Mac is not in English.** Play Next does not work then, since the helper finds it in Music's menu by its English name. The rest has not been tried in another language.
- **Your Mac has an Intel processor.** There is no helper to download for it.

## What belongs together

These are the versions that are planned. The app's Settings shows its own version and the helper's, and says when a newer one is out.

> *To fill in when all of them have been tried together:* "These were tried together." stands in the place of the first sentence then.

| Piece | Runs on | Version |
| --- | --- | --- |
| RateCue | The Mac | [0.11.6](https://github.com/troylefevre65/RateCue/releases/tag/v0.11.6) |
| RateCue Remote Helper | The Mac | [0.4.3](https://github.com/troylefevre65/RateCue-Remote/releases/tag/helper-0.4.3-3835800), which [its guide](INSTALL.md#the-short-way) gets by itself |
| RateCue Remote, the app | The phone or tablet | [0.4.6 (build 23)](https://github.com/troylefevre65/RateCue-Remote/releases/tag/app-0.4.6-fdf210b) |

## Setting it up

Go in this order, and sit at the Mac for the first two: macOS asks its questions on the Mac's screen.

1. **RateCue, on the Mac.** [Download it](https://github.com/troylefevre65/RateCue#get-the-preview), move it to Applications and open it. Open Music, turn on **Monitor Apple Music** in RateCue's menu, and say yes when macOS asks whether RateCue may control Music. Play a track, and the menu bar shows its format. Without RateCue the remote controls Music all the same, and shows no format.
2. **The helper, on the Mac.** [Three commands in Terminal](INSTALL.md#the-short-way) install it. Stay until they have ended, and say yes to [what macOS asks](INSTALL.md#4-allow-what-macos-asks). Without that the app does not find the Mac, or cannot control Music. Keep the folder that the commands make, since the helper is removed from there.
3. **The app, on the phone or tablet.** [Its page](Android/INSTALL.md) goes through every tap. The app comes as a file and not from a store, so Android asks once for your leave.
4. **Pair the two.** In RateCue's menu choose **RateCue Remote**, then **Pair a Remote…**. In the app tap **Pair with the helper**, and point the camera at the code on the Mac, or type **all twelve** of its digits. By the last six the app knows that it is your Mac that answers. Where you left RateCue out, [Terminal shows the code](INSTALL.md#5-pair-a-remote).

**From here on, [using the app](Android/USING.md) is one short page:** how you find something and play it, what the colors and signs at the format mean, and where the star is.

Two more things are set up once for each Mac, and both can wait:

- **Up Next,** the list of what Music plays next. [Four digits typed in Music](Android/INSTALL.md#4-up-next-once-for-each-mac) do it. Click Music's OK with the mouse, since Music 1.7.3 quits when Return is pressed there. Until this is done, a playlist begun at a track further down stops after that track.
- **Play Next,** which puts a song after the one that plays. macOS wants [a permission given by hand](INSTALL.md#musics-window-for-play-next) for it.

**What is easily missed on the Mac:**

- **Lossless has to be on in Music.** It is in Music's settings under **Playback**: turn on **Lossless audio**, and set **Streaming** to **Lossless** or **High Resolution Lossless**. At **High Quality** it stays lossy. For songs that you have downloaded in Music, **Download** is the one that counts. [Apple's manual](https://support.apple.com/guide/music/playback-settings-musdf855a1b/mac) names them all. Until both are right every track of Apple Music plays in a lossy stream, and `lossy` is what the app and RateCue show.
- **RateCue leaves your DAC as it is until you say otherwise.** At first it only shows the format. To have the DAC follow each track, choose it in RateCue's menu under **Select Output Device** and turn on **MIDI Setup Switcher (Beta)**. That works with a DAC on USB or Thunderbolt, while Music alone plays to it. Each change is a moment of silence. It has been tried with one DAC so far, on one Mac. On some Macs Music keeps the next track ready in [a second player](https://github.com/troylefevre65/RateCue/blob/main/MUSIC-BEHAVIOR.md#5-two-players), as it did on my MacBook Air, and no DAC has been tried there. If you use LosslessSwitcher, quit it first, or each undoes what the other sets.
- **Is your account on the Mac not an administrator's?** Then RateCue cannot confirm a format, and every one stays an estimate, with `≈` before it. Its menu offers [a small log helper](https://github.com/troylefevre65/RateCue/blob/main/INSTALL.md#the-log-helper-for-an-account-that-is-not-an-administrator), which puts that right. For everybody, the tracks that Music had queued before RateCue was opened are estimates.
- **RateCue does not open by itself after a restart** unless **Launch at Login** is on in its menu. The helper does, as soon as you are logged in. Before that no remote reaches the Mac: [what a restart takes](INSTALL.md#a-mac-without-a-display) is worth knowing before the first one.
- **A Mac that sleeps may not answer at once.** Music keeps the Mac awake while it plays. After that it goes to sleep as its settings say. Whether opening the app wakes it is not known. Mine is on Wi-Fi with **Wake for network access** on. It woke by itself again and again with its screen off, and the app was connected again by itself, until the next short sleep. **Play then wakes the Mac fully, and its screen comes on:** that takes helper 0.4.2 or newer, since with an older one the music stayed silent. Once, after a long pause, the sound took six seconds. A tap just as the Mac goes to sleep can be lost. The app says so some seconds later: if nothing has changed once it is connected, tap again. To have the Mac there at any time, turn on **Prevent automatic sleeping when the display is off** in System Settings under **Energy**. On a MacBook the same is under **Battery**, **Options**, for when it has its power adapter.

**And on the phone or tablet:** a VPN can keep the app from the Mac. [The app's page](Android/INSTALL.md#if-the-helper-cannot-be-reached) says what to do about it.

## Before you turn it up

**The loudness is set at your amplifier or DAC.** The app has no volume control. Two things that it can do make the music louder at once, and it asks before each. Turn the amplifier or the DAC down before you say yes.

- **Music's volume set to 100%,** which the app offers where Music's own volume is lower. Pause the music first. If Music's volume is the only one you have, say no, and leave it where the music is comfortable.
- **A song put next while a station plays.** Music turns most of a station's tracks down, and a song put next ends that for the track that plays too.

**Do not count on being asked.** What you play after a station can be louder than the station was, and nothing asks then.

## What it cannot do yet

- **Show Apple Music's Home,** the page of what Apple picked for you. Where it would be, the app says that Home is off at the Mac, or that Apple does not know this helper yet. Nothing is wrong at your Mac, and a search needs none of it.
- **Change Up Next.** You can look at the list, and put a song next.
- **Play an album of your own library through.** Its tracks play one at a time. An album of Apple Music plays through, and so does a playlist.
- **Show lyrics on a phone.** They are on a tablet, and on a phone that folds once it is opened out. Not every song has any, and some have the words without their times. No line is marked then as it is sung.
- **Keep everything open as a phone that folds is opened out.** Up Next, the star, the words about the format and the ways to play a song close then, and a tap brings each back. I have seen this on an emulated phone alone.
- **Choose an AirPlay speaker,** or say in a search which format a song has.

Two things may look like faults and are none. Play Next brings Music to the front on the Mac for a second or two. And Music can take a minute or more to start, and answers nobody until it has.

**As a track begins, its title can be there a second before its format.** Until then the format of the track before still stands beside it.

**An album may not start.** Music does not always take the album that it is handed. The helper hands it over once more then, and in my trials that was enough each time. Should it fail twice, Music plays the album whose page it still had open. The app says so at once, and names the track that plays and its album. Tap your choice again then.

**One is a fault, and stays in this beta:**

- **A Mac's clock that was fast and is set back.** The position and the lyrics in the app then run ahead of the music by as much. Go to another app and come back, and they are right again. In a night on my Mac the clock was never out by more than a few thousandths of a second, so you may never see it.

**RateCue can miss a change of format.** I know eight cases, all from trials with a made-up DAC and a made-up Music. None was seen with the real Music.

- **Six take taps or clicks within about a second of each other:** a skip and a move along the new track, three skips in a row, a step back in a track's last moments.
- **The seventh takes a Music that answers slowly all the time.** RateCue gives it half a second for seven questions. On my Mac they take about a tenth of a second (ten minutes on Dec 29, 2026, with macOS 27.3.1).
- **The eighth takes a Music that gives no answer for a second and a half** just as a track begins. Nobody has to touch anything for it. With RateCue's **Switch Ahead of Track Change** on, at 150, 300 or 500 ms, it did not come about. My own Music often leaves one of RateCue's looks without an answer as a track begins. In 47 minutes on Dec 29, 2026, with RateCue 0.11.6 and that option at 150 ms, the DAC had the track's format at each of 13 changes of track.

The music plays on. In six of the eight the DAC is left at another format than the track's, and RateCue's menu shows that, or shows the track's format as not confirmed. Where taps or clicks brought it about, or Music's silence as a track began, that lasts for the one track: in each of those five cases the next track set the DAC right again. With a Music that is slow all the time, no track is set. In the other two the DAC ends up right: it is set once more than it had to be, or only the confirmation is missing. [RateCue's guide](https://github.com/troylefevre65/RateCue/blob/main/DEVELOPER-ENGINEER.md#a-made-up-device) has them all under "Known failures". If you meet one of them with your own Music, please [report it](#when-something-is-wrong): it would be the first time.

**One more I know from reading the code, and have not seen.** It takes RateCue's **Switch Ahead of Track Change** on, and two tracks in a row that Music plays from a file, such as bought ones or your own. If you start the first again about ten seconds before it ends, the second is the shorter one, and you then put a streamed song next, RateCue can expect the end too early. The DAC would then change in the middle of the track, and change back about four seconds later. With Switch Ahead off it does not come about. [What is known of it](https://github.com/troylefevre65/RateCue/issues/160) is on a page of its own.

**Music with two players is not qualified.** On some Macs Music keeps the next track ready in a second player. RateCue's reading of the format was worked out on such a Mac, a MacBook Air that played through its own speakers. No DAC has been switched there, and the trials with a made-up DAC have one player, as Music has on the Mac with my DAC. So on such a Mac the DAC may not follow each track as it does on mine.

[What waits until after the beta](BETA.md#what-waits-until-after-the-beta) is the whole list.

## What leaves your home

The app talks to the helper on your Mac and to nothing else. The helper answers on your home network alone, encrypted, and only the remotes that you paired. It sends this out to the web:

- **To Apple's search service,** what you search for. To find a cover it also sends the title, artist and album of the Apple Music track that plays, and the artist and album of one that comes next. Of a track of your own library it sends its album's number in Apple's store, and no words. The covers come from Apple's servers too. No account goes with any of it.
- **To Apple Music,** where Home is turned on at the Mac, the question for it, in the name of the account that Music is signed in to. Apple gives this helper none yet. [The Mac's guide](INSTALL.md#apple-music-for-home) says how Home is turned off.
- **To LRCLIB,** a free service for lyrics, once you have said yes to it on a tablet: the title, artist, album and length of the track that plays, one of your own library too. LRCLIB sees which tracks are asked for, and the internet address that asks. Each tablet asks you once, and your yes counts for that tablet alone. **Lyrics from LRCLIB** in its Settings takes it back. Nothing new is looked up for that tablet then, and what the Mac has looked up within the last day is shown all the same.
- **To GitHub,** the question which releases are out, once a day at most unless you ask it to look now.

In your music library it changes two things, and each only at your tap: the star of the track that plays, and a playlist that you add this track to. With either, a track of Apple Music that was not in your library is put there, and it stays there even where the playlist did not take it. Where the app says that it could not see whether a track was added, look into the playlist before you try again. [What it opens, and what it keeps](INSTALL.md#what-it-opens-and-what-it-keeps) has more, and how the question to GitHub is turned off.

## When something is wrong

Look here first: [the list for the Mac](INSTALL.md#if-something-goes-wrong), and for the app [if the helper cannot be reached](Android/INSTALL.md#if-the-helper-cannot-be-reached) and [if no format is shown](Android/INSTALL.md#if-no-format-is-shown).

Then [write a report](https://github.com/troylefevre65/RateCue-Remote/issues/new/choose). It takes an account at GitHub, and the form asks for what is needed. **Everybody can read it,** so leave out your name, your addresses and what is in your library. Read the lines of the helper's log too before you send them. A helper up to 0.3.19 wrote the names of your Mac and of your remotes into it, and now and then the path of your home folder, and those lines stay there after an update.

Without an account at GitHub, or for something that is not for everybody, write to RateCue at ratecue@icloud.com. Only I read that mail, and an answer can take some days.

**Report one of these at once.** The beta is not done while one is open:

- The music stops, does not start or gets louder, and you had not asked for it.
- Another song plays than the one you tapped, or it comes late or twice.
- The app shows a format that is not so, or the DAC is set to one that it should not have.
- RateCue sets a DAC that you had not chosen, or goes on setting one after you turned that off.
- Something in your library changed, and you had not asked for it.
- A pairing is lost, or the app closes by itself.
- One of the three pieces cannot be installed, updated or connected again as its guide has it.

Small things are welcome too, such as words that do not tell you what to do.

**Two things are reported [privately](https://github.com/troylefevre65/RateCue-Remote/security/advisories/new),** and not as above, since the report itself can give something away:

- Somebody got in who is not paired, or could.
- Something left your Mac that [this page](#what-leaves-your-home) does not name, or that you had not said yes to.

[Reporting something private](.github/SECURITY.md) says what helps.

## Taking it off again

- **The helper:** `sh Packaging/uninstall.sh`, in the folder that it was installed from. That keeps the pairings and your stations for a later install. With `--forget-everything` after it they go as well, and so does the log: every phone and tablet has to be paired again then. [Removing](INSTALL.md#removing) has what stays behind.
- **The app:** in the phone's Settings under Apps, choose RateCue Remote, then **Uninstall**.
- **RateCue:** [its guide](https://github.com/troylefevre65/RateCue/blob/main/INSTALL.md#uninstalling) has how.
