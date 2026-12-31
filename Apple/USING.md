# Using RateCue Remote on iPhone, iPad and Apple TV

For whoever has the app on one of the three and has paired it with the Mac. If you have not done that yet, start with [how it gets onto a device](README.md#how-it-gets-onto-a-device) and [pairing a remote](../INSTALL.md#5-pair-a-remote).

The Mac plays the music, and the app is its remote. So the Mac has to be awake, with your account logged in, and your device has to be on the same home network. **The app has no volume control.** Set the loudness at your amplifier or DAC.

![Four iPhones side by side: a search for the word light, what plays, with its format 96 kHz / 24-bit in green, the list of what comes next, and the question before a song put next makes the music louder.](Screenshots/iphone.jpg)

*A search, what plays, what comes next, and a question the app may ask first. Every song, artist and cover here is made up.*

## Find something and play it

1. Go to the library. On an iPhone, tap **Library** at the top left. On an iPad it is there already, beside what plays or above it. An Apple TV has it in the tabs across the top.
2. Choose where to look: **Apple Music**, **Library** for what is in your own, or **Playlists**.
3. Type a song, an album or an artist into the field at the top. For Apple Music, choose **Songs**, **Albums** or **Artists** under it.
4. Tap a song, or click it with the Apple TV's remote, and it plays. An album or a playlist opens first: **Play album** or **Play** plays it from its top, **Shuffle** plays a playlist in random order, and a tap on a track begins there. An artist opens on a list of albums.

The app says how it is going, or why it did not work. An iPhone says it in the bar at the foot of the library. Tap that bar to go back to Now Playing, the page with the cover.

Now Playing has the controls. A quick sweep to the left across the cover goes on to the next track, and one to the right goes back. The marks at either side of the format are shuffle and repeat. On an Apple TV they are in the second row, and the Play/Pause button of its remote works on every page.

An album of your own library has no button to play it. Each of its tracks plays by itself, with nothing lined up after it.

## Have a song play next

- **On an iPhone or an iPad,** tap the three dots at the end of the song's line, and then **Play next**. Or slide the line to the right.
- **On an Apple TV,** hold the click on the song until its menu is there, and choose **Play next**.

The song comes right after the one that plays, and what was playing goes on after it. Music comes to the front on the Mac for a second or two.

**While a station plays, the app may ask you first,** since the music then gets louder at once. Turn your amplifier down before you choose **Put it next**.

The Mac wants [a permission for this](../INSTALL.md#musics-window-for-play-next), once.

## See what comes next

**Up Next** names the next track. It is at the foot of Now Playing, and on an Apple TV in the second row of buttons. Choose it to see the whole list, and choose it again to put the list away. The list is there to look at, and cannot be changed from the app.

If it says "not set up yet", [four digits typed in Music](../INSTALL.md#musics-remotes-for-up-next) set it up, once for each Mac.

## Read the format

Between the cover and the track's names are the sample rate and bit depth of what plays, as RateCue reads them on the Mac. An Apple TV has them under the names.

| What you see | What it means |
| --- | --- |
| `96 kHz / 24-bit` in green | RateCue has confirmed it. |
| `≈96 kHz / 24-bit` in amber | It is an estimate. |
| `↓58%` after it, in violet | Music turns this track down to 58% by itself, as it does with loud tracks of a station. |
| A red triangle before it | Your DAC is at another format than the track. |
| A quiet "not equal" sign before it | Your DAC is at another format, and RateCue has it so on purpose. |
| `No format` | RateCue has none. [Here is what to look at](../INSTALL.md#if-something-goes-wrong). |

The line below it tells of the mastering, where that stands out: **Loudness war** for a track that was made as loud as it goes, **Dynamic master** for one with plenty of difference between quiet and loud. "14.3 of 16 bits" is what is left of a track's bits once Music has turned it down. That is arithmetic, and not measured.

Tap the format for the rest: how sure RateCue is, the format of the next track and of your DAC, and whether the DAC matches the track. An Apple TV has that beside the format at any time.

## Mark a favorite, or add to a playlist

Tap the cover. On an Apple TV, click the star in the second row of buttons. The star and **Add to a playlist** come up, and the same again puts them away.

- **The star** marks the track as a favorite in Music. Another tap takes the mark off.
- **Add to a playlist** shows your playlists. Choose the one that is to have the track.

Nothing else that the app does changes your library. With either of the two, a track of Apple Music that was not in your library is put there.

## Lyrics

An iPad and an Apple TV have them, and an iPhone does not yet. Tap **Lyrics** beside **Up Next**. On an Apple TV it is the speech bubble beside the star. The first time, the app asks whether your Mac may get them from LRCLIB, a free service on the web, and says what LRCLIB is told.

The line that is sung is bright. Tap a line to have the music go on from there. On an Apple TV, go up or down to a line and click it, or go left to the controls. Not every song has lyrics, and some have them without their times. Under the last line it says whose the words are: they belong to their writers and publishers, and not to this project.

## Leave it standing

For a television, or an iPad or iPhone on a stand, open Settings and turn on **Presentation Mode**. Settings is one of the Apple TV's tabs. On an iPhone or an iPad it is the mark at the top right.

The screen then stays on while music plays, and for five minutes after. Once nobody has touched the device or its remote for fifteen seconds, it shows what plays and nothing else. Any touch or press brings the controls back. Leave the charger of an iPhone or an iPad plugged in.

## When something is not right

| The app says | What to do |
| --- | --- |
| The helper cannot be reached | [Four things to look at](README.md#if-the-helper-cannot-be-reached). The app goes on looking by itself. |
| Music is not open on the Mac | Choose **Open Music**. Music can take a minute or more until it answers. |
| Music came to this track and does not play it | Choose play or next, which goes on to the track after it. |
| Apple Music's Home is off at the Mac, or Apple does not know this helper yet | Nothing. Apple's own picks for you would stand there, and a search needs none of them. |

A song that is dimmed says under its title what is the matter with it.

For anything else, [write a report](https://github.com/troylefevre65/RateCue-Remote/issues/new/choose). Everybody can read it, so leave out your name, your addresses and what is in your library.

[The app's own page](README.md) has all of this in detail, and why it is as it is.
