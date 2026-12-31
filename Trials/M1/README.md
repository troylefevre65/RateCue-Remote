# M1: what Music will do

The record of milestone M1 of the [plan](../../PLAN.md#m1-find-out-what-music-will-do): 20 albums and 20 chosen tracks played from search results, and the questions the design hung on.

Run on Dec 21, 2026 between 9:45 and 10:15 AM on the development Mac: a MacBook Air playing through its own speakers, macOS 27.3 (26C62), Music 1.7.3, RateCue 0.9.2. Everything was done with `remotectl`, which talks to Music through its scripting interface, and with short scripts for the questions `remotectl` has no command for. No Accessibility access was used. Nothing here was tried on the Hi-Fi Mac or with a DAC.

**This is what was found that day.** The skips have been overtaken since: from Dec 26, 2026 the helper has Music go [straight to a chosen track](../../PLAN.md#straight-to-a-chosen-track) of an album, and skips only where that does not work.

## In short

| Question | Answer | Runs |
| --- | --- | --- |
| Does an album from a search result play? | Yes, once play is sent again while the album's page loads. | 17 of 20 with play sent once. Then 20 of 20 albums started with play sent again. |
| Does a chosen track play? | Yes. The track reached was the chosen one every time. | 20 of 20 reached it. 19 of 20 played. One reached it and did not sound within 10 s. |
| Does Music act on every skip? | Yes. | 153 of 153, none sent twice |
| Is a skipped track heard? | No. | 0 of 153: every skipped track was still at position 0 when Music left it |
| Do the titles match? | Yes, to the letter. | 37 of 37 titles and 37 of 37 albums |
| Does RateCue confirm the format? | Yes. | 36 of 36 that played, within about half a second of the sequence ending |
| Is the library changed? | No. | 28 tracks, 0 streams, 13 playlists before and after each run |
| Is Music's volume changed? | Not by the sequence. One probe of mine changed it: see [Mute](#mute-and-musics-volume). | 100 before and after each run |
| Can a skipped track be hidden by muting? | No, and there was nothing to hide. | See [Mute](#mute-and-musics-volume) |
| Can one track be played with no skips? | Not from the catalog. From the library, yes. | See [Addressing a track](#addressing-a-track) |
| Do the helper's questions disturb RateCue? | Not in 45 seconds of one question a second. | 0 lines in RateCue's log, as in the 45 seconds without |

## The sequence, as it stands after M1

1. Hand Music a `music://` link to the album, built from the album's number. No name is needed in it.
2. Wait 1 second.
3. Send stop.
4. Send play. If Music is not playing within 1.5 seconds, send play again, for up to 10 seconds.
5. Check that the album Music reports is the chosen one.
6. For a chosen track, send one skip, wait until Music's track has changed, and repeat. A skip Music has not acted on in 3 seconds is sent once more.
7. Check that the title Music reports is the chosen one.
8. Wait until the position moves. Music says "playing" before any sound, with the position at 0.

It sends Music nothing else. The code is [`PlaySequence.swift`](../../Helper/Sources/RemoteCore/PlaySequence.swift), and its tests run it against a stand-in for Music that behaves as Music did here.

## Albums

[`plan-albums.json`](plan-albums.json) and [`record-albums.json`](record-albums.json). 9:56:55 to 9:59:33 AM. Each album played for 3 seconds.

This run used the sequence as first written, which sent play once.

- **17 of 20 played** from their first track.
- **3 did not start:** Blue, Beethoven's Symphonies Nos. 5 and 7, and ENCORE. Music stayed stopped for the 10 seconds allowed. Each played when tried again afterwards, the first with a 3 second wait after the link and all three with the changed sequence.
- **From the play command to sound:** 1.03 to 2.26 s, 1.42 s in the middle. Music reported "playing" 0.32 to 0.84 s after the command.
- **From the tap to sound:** 2.09 to 3.35 s, 2.48 s in the middle. One second of that is the wait after the link.
- **RateCue** showed a confirmed format for all 17: seven at 48 kHz Dolby Atmos, six at 48 kHz / 24-bit, two at 44.1 kHz / 16-bit and two at 44.1 kHz / 24-bit. Those are RateCue's readings on this Mac's speakers and were not checked against anything.

**What the three showed.** Until Music has loaded an album's page, play does nothing, and with Music stopped nothing else plays in its place. How long the page takes varies. The sequence now sends play again until Music starts.

## Chosen tracks

[`plan-tracks.json`](plan-tracks.json) and [`record-tracks.json`](record-tracks.json). 10:01:14 to 10:05:10 AM. Each track played for 3 seconds. This run used the changed sequence.

- **20 of 20 reached the chosen track,** by title and album, to the letter.
- **19 of 20 played.** The other, the last track of a 13-track album after 12 skips, was current and its position stayed at 0 for the 10 seconds allowed. Played again twice afterwards, it sounded 7.5 and 7.9 s after the play command. Why it did not the first time is not known.
- **Play was sent twice in 8 of the 20.** All 8 started. This is the case that failed three albums in the run before.
- **153 skips, each acted on.** None was sent twice.
- **No skipped track was heard.** Each was still at position 0 when Music left it.
- **About half a second a skip.** 17 skips took 10.6 s from the play command to sound, and 48 took 26.2 s.
- **From the tap to sound:** 2.34 s for a single with no skips, 5.62 s in the middle, 27.30 s for the 48 skips.
- **Albums of more than one disc** were counted through correctly: track 18 of a 107-track, six-disc set, track 49 of a three-disc set, and three more.
- **RateCue** showed a confirmed format for all 19 that played.

The first trials of the morning sent two skips 0.4 and 0.6 seconds apart on a timer. These wait for Music instead, which is what the [specification](../../SPECIFICATION.md#4-playing-a-search-result) asks.

## What else was found

### Mute and Music's volume

- **Setting `mute` puts Music's volume at 0, and clearing it does not bring the volume back.** `mute` itself reads false throughout. Seen twice. The volume had to be set to 100 again by hand.
- **With its volume at 0, Music does not start.** Link, stop and play left it stopped with no current track, 4 and 8 seconds on. Seen twice, once by accident and once on purpose.
- **So mute is out.** The sequence never touches `mute` or the volume, and a test holds it to that. There was also nothing to hide: no skipped track was heard.
- **The accident.** My first probe of `mute` ended on an error after setting it, and left Music's volume at 0 from 9:53:26 to 9:53:58 AM with nothing playing. RateCue logged both the 0% and the return to full scale.

### A state Music does not come out of

Twice Music ended up "paused" with no current track, and from then on a link, stop and play did nothing: stop left it "paused", and the albums that had just played did not start.

- **What led to it:** telling Music to play an Apple Music playlist from the library that reported 0 tracks, and, the second time, a link to a radio station followed by play.
- **What ended it:** telling Music to play a track of the library directly. It played, stop then left Music "stopped", and albums played again. Twice of twice.
- **What it cost here:** the link probes run while Music was in this state told nothing and were run again.

The helper has to notice this state and say so, and must not be the cause of it.

### Links that are not albums

- **An artist's page:** nothing played, and Music stayed well. Once, with a link built from the search service's own artist number.
- **A catalog playlist:** nothing played, and Music stayed well. Once, with a playlist identifier I recalled and did not check, so this may say nothing.
- **A radio station:** nothing played, and Music was left in the state above. Once, with an identifier I recalled and did not check. On Dec 25, 2026, on the Hi-Fi Mac, the link of a real station [played it by itself](../../PLAN.md#a-station-to-begin-with-and-the-pictures-that-stop-music), and a stop and a play sent after such a link started nothing.

### The library

- **A library track plays directly,** with no link and no skips: sound within 0.6 and 0.8 s, and the track was the chosen one. Twice of twice.
- **Music's own `search` works on the library:** a word from a track's title found 13 tracks, that track among them.
- **A playlist of the listener's plays directly** from its first track: once, a playlist of 129 tracks.
- **An Apple Music playlist in the library** reported 0 tracks and did not play, as above. The other three were not tried.

No title from the library is in this record or in the files beside it.

### Addressing a track

- A catalog track Music is playing has a database identifier, and Music can be asked for it again by that. The tracks beside it on the album cannot: Music had no object for the next three numbers.
- Music keeps catalog tracks in a source called "Scripting". Its one playlist lists no tracks.
- So there is still no "play track 3 of" for a catalog album. With every skip acted on and none heard, the skips stand.
- Shortcuts was not tried. A shortcut has to be added in the Shortcuts app by hand, and the skips left no need.

### When the album ends

Music stopped, with no current track, five seconds after the last track of an album ended. Once. The last track was reached with six skips and moved to five seconds before its end.

### RateCue while the helper asks questions

One track played for 90 seconds. For 45 nothing was asked of Music, and for the next 45 `remotectl now` was run once a second. RateCue's session log has no line from either half.

RateCue does write `Holding current playback through transient Music observation failure` and `Music could not be read (Apple event -1728)`, and it wrote them here in the seconds when Music was stopped, started or skipped: three times during six skips. Those follow the commands, not the questions.

### Smaller things

- **Music gives artwork for a catalog track:** one picture, PNG, with its data readable.
- **A link does not bring Music to the front.**
- **Music's window was full screen** throughout. A closed or hidden window was not tried.
- **Paused, a link and then play with no stop** went on with the paused track, not the linked album. Once.

## Mistakes of mine in the run

- The `mute` probe above, which left Music's volume at 0 for 32 seconds.
- One album number typed from memory was another album's, which played for two seconds.
- Two link probes were first run while Music was in the state it does not come out of.

## Not tried

- The Hi-Fi Mac, the DAC, and RateCue switching the device while the sequence skips.
- Whether anything is heard that the position does not show. No one listened for it.
- A track the search service says cannot be streamed, and an album whose order in Music differs from the service's.
- Music's window closed, hidden or on another desktop.
- The other three Apple Music playlists in the library, and verified links to a playlist and a station. A station's was tried on Dec 25, 2026.
- Another store's country, and a title that differs in form between the service and Music. All 37 matched to the letter.
- The same run on another day, on another network.

## What it means for the plan

- **The skips stand.** A chosen track from the catalog is reached by skipping, checked by title. That was so until Dec 26, 2026: see the top of this page.
- **The mute decision falls away.** There is nothing to hide and `mute` cannot be used.
- **Play is sent until Music starts.**
- **The helper needs two checks it did not have:** Music's volume at 0, where Music will not start, and the state Music does not come out of.
- **Stations and Apple Music playlists are left out** until what happened here is understood. Stations are in since Dec 25, 2026.
