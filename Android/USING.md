# Using RateCue Remote on Android

For whoever has the app on a phone or a tablet and has paired it with the Mac. If you have not done that yet, start with [putting the app on a phone](INSTALL.md).

The Mac plays the music, and the app is its remote. So the Mac has to be awake, with your account logged in, and the phone has to be on the same home network. **The app has no volume control.** Set the loudness at your amplifier or DAC.

![Four phones side by side: what plays, with its format 96 kHz / 24-bit in green, a search for the word light, the list of what comes next, and a track of a station that Music turns down to 32%.](pictures/phone.jpg)

*What plays, a search, what comes next, and a track that Music turns down. Every song, artist and cover here is made up.*

## Find something and play it

1. Tap the arrow at the top left, which leads to the library. On a tablet held sideways the library is there already, beside what plays.
2. Choose at the foot where to look: **Apple Music**, **Library** for what is in your own, or **Playlists**.
3. Type a song, an album or an artist into the field at the top. For Apple Music, choose **Songs**, **Albums** or **Artists** under it.
4. Tap a song, and it plays. An album or a playlist opens first: **Play album** or **Play playlist** plays it from its top, **Shuffle** plays a playlist in random order, and a tap on a track begins there. An artist opens on a list of albums.

The bar at the foot says how it is going, or why it did not work. On a phone, tap the bar to go back to Now Playing, the screen with the cover.

Now Playing has the controls at its foot. A quick sweep to the left across the cover goes on to the next track, and one to the right goes back. The marks at either side of the format are shuffle and repeat.

An album of your own library has no button to play it. Each of its tracks plays by itself, with nothing lined up after it.

## Have a song play next

Tap the three dots at the end of a song's line, and then **Play next**. The song comes right after the one that plays, and what was playing goes on after it. Music comes to the front on the Mac for a second or two.

**While a station plays, the app may ask you first,** since the music then gets louder at once. Turn your amplifier down before you tap **Put it next**.

The Mac wants [a permission for this](../INSTALL.md#musics-window-for-play-next), once.

## See what comes next

The line that begins **Up Next:** names the next track. It is at the top of the screen, or under the track's names on a tablet held sideways. Tap it to see the whole list, and tap it again to put the list away. The list is there to look at, and cannot be changed from the app.

If the line says "not set up yet", [four digits typed in Music](INSTALL.md#4-up-next-once-for-each-mac) set it up, once for each Mac.

## Read the format

Under the cover are the sample rate and bit depth of what plays, as RateCue reads them on the Mac.

| What you see | What it means |
| --- | --- |
| `96 kHz / 24-bit` in green | RateCue has confirmed it. |
| `≈96 kHz / 24-bit` in amber | It is an estimate. |
| `↓58%` after it, in violet | Music turns this track down to 58% by itself, as it does with loud tracks of a station. |
| A triangle before it | Your DAC is at another format than the track. |
| `No format` | RateCue has none. [Here is what to look at](INSTALL.md#if-no-format-is-shown). |

The line below it tells of the mastering, where that stands out: **Loudness war** for a track that was made as loud as it goes, **Dynamic master** for one with plenty of difference between quiet and loud. "14.3 of 16 bits" is what is left of a track's bits once Music has turned it down. That is arithmetic, and not measured.

Tap the format for the rest: how sure RateCue is, the format of the next track and of your DAC, and whether the DAC matches the track.

## Mark a favorite, or add to a playlist

Tap the cover. The star and **Add to a playlist** come in the place of the controls, and another tap on the cover brings the controls back.

- **The star** marks the track as a favorite in Music. Another tap takes the mark off.
- **Add to a playlist** shows your playlists. Tap the one that is to have the track.

Nothing else that the app does changes your library. With either of the two, a track of Apple Music that was not in your library is put there.

## Lyrics

A tablet has them, and so does a phone that folds, once it is opened out. Other phones do not yet. Tap **Lyrics** under the track's names. The first time, the app asks whether your Mac may get them from LRCLIB, a free service on the web, and says what LRCLIB is told.

The line that is sung is bright. Tap a line to have the music go on from there. Not every song has lyrics, and some have them without their times. Under the last line it says whose they are.

## Leave it standing

For a phone or a tablet on a stand, open Settings with the mark at the top right, and turn on **Presentation Mode**. The screen then stays on while music plays, and for five minutes after. Once nobody has touched it for fifteen seconds, it shows what plays and nothing else. Any touch brings the controls back, and does no more than that. Leave the charger plugged in.

## If you have two Macs

The app is paired with one Mac at a time. To go to another one, open Settings, tap **Pair with another helper**, and scan the code that the other Mac shows. It takes the first one's place. To come back, pair with the first Mac again, with a new code from there. That Mac then lists this remote twice, which does no harm. You can remove the older one there, in RateCue's menu: **RateCue Remote**, then **Remove a Remote**.

## When something is not right

| The app says | What to do |
| --- | --- |
| The helper cannot be reached | [Four things to look at](INSTALL.md#if-the-helper-cannot-be-reached). The app goes on looking by itself. |
| Music is not open on the Mac | Tap **Open Music**. Music can take a minute or more until it answers. |
| Music came to this track and does not play it | Tap play or next, which goes on to the track after it. |
| Apple Music's Home is off at the Mac, or Apple does not know this helper yet | Nothing. Apple's own picks for you would stand there, and a search needs none of them. |

A song that is dimmed says under its title what is the matter with it.

For anything else, [write a report](https://github.com/troylefevre65/RateCue-Remote/issues/new/choose). Everybody can read it, so leave out your name, your addresses and what is in your library. Without an account at GitHub, or with something that is not for everybody, [the notes say where to write](../BETA-NOTES.md#when-something-is-wrong).

[The app's own page](README.md) has all of this in detail, and why it is as it is.
