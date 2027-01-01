# The pictures of the app

They show the app as it runs, to whoever comes upon the project. Each is several captures of the app, put into frames that are drawn here and are no maker's.

| Picture | What is on it | Where it is shown |
| --- | --- | --- |
| `devices.jpg` | A tablet and a phone at the same moment of the same track | [The install guide](../INSTALL.md) |
| `phone.jpg` | The format and what is behind it, a search of Apple Music, Up Next, and a track of the loudness war | [How it looks](../README.md#how-it-looks) |
| `tablet.jpg` | The library beside what plays, Presentation Mode, and a small tablet upright | [On a tablet](../README.md#on-a-tablet) |
| `lyrics.jpg` | The words of a song, on a tablet that lies on its side and on a small one upright | [Lyrics, on a tablet](../README.md#lyrics-on-a-tablet) |

- **The music on them is made up.** No album, no artist and no title in [`music.json`](music.json) is anybody's, and the [covers](covers) were drawn for it. A picture that everybody can see is not to have a real album's cover on it, nor anything of the owner's library. The words of the songs are the stand-in's own, written for it, and the page has a line that says so.
- **The numbers are made up too:** the formats, how loud a track was mastered, and how far Music turns it down. They show what the app says of such a track. Nobody measured them.
- **The app on them is App 0.4.0,** released at 16:20 on Dec 28, 2026, and the pictures were taken anew with it. App 0.4.1 came out an hour later. It mends how long sentences are shown, and none of the pictures has one. **They hold for App 0.4.6 too,** by a look on Dec 31, 2026 at every change to the screens since: those are of a phone on its side, of a narrow window beside another app, of the pairing screen, and of what stands under the last line of the lyrics. [The record](../TRIALS.md#dec-28-2026) says what differs from those of App 0.3.2: the button for the lyrics, on the tablets, and nothing on the phone. The app ran on an emulated phone and an emulated large tablet, both with Android 17, and on an emulated 8.7-inch one with Android 16, with [the stand-in](../README.md#trying-it-without-a-mac) in the helper's place.
- **The ground is that of [the pictures of the apps for iPhone, iPad and Apple TV](../../Apple/README.md#how-it-looks),** so that all of them look like one family. Those are taken on the development Mac, and with the music of this folder as well: a script there reads `music.json` and draws the covers. So a change of either is said to its session.
- **[The front page](../../README.md) has both apps on one picture,** all at the same second of "First Light". The development Mac puts it together. Its Android phone and tablet are two plain captures that the PC takes for it. The phone's is the same since App 0.3.1, and the tablet's has the button for the lyrics since App 0.4.0. The script's part `front-page` takes them, as `first-light-phone.png` and `first-light-tablet.png`.
- **A new cover has plain letters:** each `<text>` with its place, size, weight, slant, spacing and colour in its own attributes. The script on the development Mac draws the letters by itself, and a `<tspan>`, a `transform` or a style on a group round them would not come through.

## Taking them again

A release that changes one of these screens wants new pictures. A script takes them in between five and six minutes. It needs PowerShell 7, Node 22 or later, and Edge or Chrome. The commands are for the folder `Android`.

1. **Start the stand-in with this music.** Its covers are drawn first:

   ```sh
   ./gradlew :standin:installDist
   node pictures/render.js covers build/covers
   standin/build/install/standin/bin/standin --name "Living Room" --no-window --commands build/commands.txt --music pictures/music.json --covers build/covers
   ```

2. **Start three emulators, each with the released app:** a phone of 1080 by 2400, a tablet of 2560 by 1600 that lies on its side, and a small one of 800 by 1340 at 213 dpi. For each run `adb -s NAME reverse tcp:47826 tcp:47826`, type `pair 127.0.0.1` to the stand-in, and hand the link over [as with any emulator](../README.md#trying-it-without-a-mac). Give them a minute after their start: once, half a minute after it, the bar at the top had two satellites where the Wi-Fi's sign belongs. The script sets the bar itself: the clock, a full battery, one sign for the Wi-Fi. It puts the notices that stand on an emulator away for two hours, since Android's own had a gear beside the clock on Dec 28, 2026, whatever the bar was told.
3. **Take the captures.** The script taps its way through the app, puts the captures together, and writes the four pictures into this folder. `-Only` takes some of its parts alone: `phone`, `tablet`, `small-tablet`, `lyrics`, `devices`, `front-page`, `compose`.

   ```sh
   pwsh pictures/take-pictures.ps1 -Commands build/commands.txt -Phone emulator-5554 -Tablet emulator-5556 -SmallTablet emulator-5558
   ```

4. **Look at them before they are committed.** The script knows that a screen had the track on it, and not how it looks. The words that describe the pictures, on the pages that show them, have to fit as well.
