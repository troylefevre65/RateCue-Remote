# Repeat my results

What my pages and films say was seen on my Mac, with my DAC and my devices. This page is for whoever wants to see the same with their own, and to tell others what came out.

You need a Mac with Apple silicon, an Apple Music subscription, [RateCue](https://github.com/troylefevre65/RateCue) and [the helper](INSTALL.md), and a phone or tablet with [the app](Android/INSTALL.md).

## What is real and what is made up

| In my films, pictures and pages | |
| --- | --- |
| The DAC's lights, where the film says "Real footage" | Real, filmed, at their real speed |
| Every other DAC, Mac and amplifier in the films | Drawn |
| Times, rates and counts | Measured on one Mac and one DAC, on the day that stands beside them |
| Phones, tablets and televisions | Drawn, or pictures from an emulator or a simulator, unless a page says that it was a real one |
| The music on their screens, with its covers and lyrics | **Made up for this project.** If a real song or album has the same name, that is chance |
| Six songs | Real, and named so that you can find them: [the list](https://github.com/troylefevre65/RateCue/blob/main/REPEAT-THE-TEST.md#every-change-between-the-rates) |

So use your own music. The names of songs, artists and albums are all you need from me. This project gives you no audio, no cover and no lyrics of real music.

## Four things to repeat

**Turn the amplifier down first.** Do each one several times, since one try says little about the next.

### 1. The DAC follows the track

[Repeat this test](https://github.com/troylefevre65/RateCue/blob/main/REPEAT-THE-TEST.md), on RateCue's pages, has the songs, the settings, the steps and all 80 changes that I filmed.

### 2. From a tap to the sound

1. Search for a song of Apple Music in the app.
2. Film the phone and record the sound of the room in one take, and tap the song.
3. Count from the tap to the first sound. That recording has the music in it, so keep it to yourself.

On my Mac it took about four seconds. Your connection and your Mac have a part in it.

### 3. A Mac with no display comes back by itself

1. Set the Mac up as [the installation page](INSTALL.md#a-mac-without-a-display) says, and leave the app open on a remote.
2. Restart the Mac, and touch nothing but the login if yours asks for one.
3. Note when the app is connected again, and when a tap plays music.

On my Mac, which logs in by itself, the helper was ready after 72 seconds and the remotes were back after 74. Music gave its first answer after 1 minute 46 seconds.

### 4. Music on a Mac that slept

Helper 0.4.1 had a fault here, and 0.4.2 mends it.

1. Pause the music and close the app on every device.
2. At the Mac's own display, choose **Sleep** from the Apple menu, and wait a minute. While its screen is shared a Mac does not sleep fully.
3. Open the app and tap **Play** once.
4. Wait a minute, and note whether there is sound and whether the song's time moves.

On my Mac, with helper 0.4.2, the Mac's screen came on with the tap, and the sound came six seconds later with the Android app and half a second later with an iPhone, one try each. With 0.4.1 the app said that the song played, the time stood still, and there was no sound until the Mac was woken fully from elsewhere. `pmset -g log` in Terminal says when the Mac slept and woke. A `DarkWake` is a wake with the screen off.

## Tell what came out

A result that is not like mine is worth as much as one that is. Open [an issue](https://github.com/troylefevre65/RateCue-Remote/issues) with:

- the Mac's model and its version of macOS, and the versions of Music, RateCue, the helper and the app;
- your DAC, and how it is connected;
- how often you tried, and what came out each time, the failed tries too;
- for a song, its title, artist, album and format. Editions differ, so the album matters.

**Please leave these out:**

- album covers, lyrics and recordings of the music, which are not yours or mine to publish. Take the sound out of a film before you share it;
- names of people and devices, addresses, serial numbers and pairing codes;
- a log as it is. Copy the lines that matter and read them first: macOS's logs can name what you play.

One Mac and one DAC are what I have. What you find with others is what I cannot find out alone.
