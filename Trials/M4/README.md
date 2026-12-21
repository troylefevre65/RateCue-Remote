# M4: the Hi-Fi

The record of milestone M4 of the [plan](../../PLAN.md#m4-the-hi-fi), as far as it has gone: the play sequence on the Hi-Fi Mac, with the DAC and with RateCue switching. Chosen tracks were played from search results, and each was left to play for 20 seconds while RateCue's status was read.

**The milestone is not ended.** It ends when the owner has listened and said what was heard. Nothing on this page is an account of what was heard: it is what Music, RateCue, the audio device and their logs said. [What to listen for](#what-to-listen-for) is at the end.

Run on Dec 21, 2026 between 11:35 AM and 12:08 PM on the Hi-Fi Mac: a Mac mini, macOS 27.3 (26C62), Music 1.7.3, playing through a USB converter into a DAC, with RateCue 0.9.2 set to change the device's format. RateCue's settings were as the listener keeps them: its switcher on, matching the bit depth, switching 150 ms ahead of a track change, pausing Music while the device switches, and switching for the stream Music steps up to. Everything was done with `remotectl trial run`, which talks to Music through its scripting interface with no helper between. The 20 chosen tracks are the ones M1 played on the development Mac, from [the same plan](../M1/plan-tracks.json).

## In short

| Question | Answer | Runs |
| --- | --- | --- |
| Is the chosen track reached? | Yes, by title and album, to the letter. | 19 of 20 in the first run, 20 of 20 in the second, 9 of 9 in the two short ones |
| Is a wrong track left playing? | No. One sequence was ended early by a fault of the tool's own, since corrected. | All 48 that played were still the chosen track, and playing, at the end of the listening time |
| Does Music act on every skip? | Yes. | 333 skips, none sent twice |
| Is a skipped track heard, by its position? | No. | Every skipped track was still at position 0 when Music left it |
| Does the device end in the track's format? | Yes. | 48 of 48, across 36 changes of the device's format |
| Is the device ready before the track sounds? | Mostly. Otherwise it changes as the track begins, and is silent for 0.7 s. | Ready in 10 of 13 items that needed a change in the first run and 11 of 15 in the second |
| Is another album heard first? | It played for 3.7 s twice in the first run. The sequence now stops it at once. | Stopped 0.83 s after it started in the link test, its position still at 0. It did not happen in the second run |
| How long from the choice to sound? | Half a second longer than the same track took on the development Mac. | 2.3 to 31.0 s in the second run |
| Is the library changed, or Music's volume? | No. | 28 tracks, 0 streams, 13 playlists and a volume of 100 before and after each run |

## What was run

| | When | What | Code |
| --- | --- | --- | --- |
| Pilot | 11:35:05 to 11:36:24 AM | 3 chosen tracks, 20 s each | As M2 left it, with the trial's new record |
| First run | 11:37:09 to 11:46:41 AM | 20 chosen tracks, 20 s each | The same |
| Link test | 11:56:26 to 11:57:45 AM | 6 chosen tracks, 4 s each, with the wait after the link cut from 1 s to 0.1 s | With M3 and the two corrections below |
| Second run | 11:58:22 AM to 12:08:15 PM | 20 chosen tracks, 20 s each | The same as the link test |

**The code as committed has more than these runs had:** the hardening made on the development Mac the same morning, which came to `main` while they were running. The corrections sit on top of it and the tests pass together. A run of that code on the Hi-Fi Mac is still to be made.

The records are [`record-pilot.json`](record-pilot.json), [`record-tracks.json`](record-tracks.json), [`record-link.json`](record-link.json) and [`record-tracks-2.json`](record-tracks-2.json). Each has, for every item, what the sequence did and a timeline of what RateCue's status showed: the track's format, its certainty, the device's format, and RateCue's own line about its switcher.

**Where each figure comes from.**

- **What the sequence did, and its times:** the record. The sequence looks at Music every 0.1 s.
- **The times of commands:** Music's own log, to the millisecond.
- **When the device changed:** the system's log of the audio device, which has a line when the device stops and one when it starts again, with the sample rate it starts in. The status RateCue writes is not used for times: it is rewritten when something changes and about every 2.25 seconds besides, so it can show a change late.
- **Why RateCue changed it:** RateCue's session log, read every 15 seconds during the runs because it keeps only its last 100 lines. Its times are to the second.

## The two runs of 20

| | First run | Second run |
| --- | --- | --- |
| Played as chosen, by title and album | 19 of 20 | 20 of 20 |
| Skips, each acted on and none sent twice | 145 | 153 |
| Still the chosen track and playing after the listening time | 19 of 19, at 19.7 to 20.7 s | 20 of 20, at 19.6 to 20.7 s |
| Answers other than "playing" while listening, asked once a second | 0 | 0 |
| Positions that went back | 0 | 0 |
| The device ended in the track's format | 19 of 19 | 20 of 20 |
| Items in which the device's format changed | 13 | 15 |
| From the play command to sound | 1.50 to 29.79 s, 4.44 s in the middle | 1.22 to 29.95 s, 6.26 s in the middle |
| From the first command to sound | 2.59 to 30.90 s, 5.62 s in the middle | 2.33 to 31.04 s, 7.36 s in the middle |
| Over the target of 5 s and a second a skip | 3 | 2 |
| Play sent more than once, and Music then started | 4 | 6 |
| The link handed over twice | 2 | 0 |
| Looks that missed Music while it ran | Not counted. One ended the twentieth item. | 2, both followed |

- **The formats,** as RateCue confirmed them from Music's decoder. First run: six at 44.1 kHz / 16-bit, six at 44.1 kHz / 24-bit, four at 192 kHz / 24-bit, one each at 176.4 kHz / 24-bit, 96 kHz / 24-bit and 48 kHz lossy. Second run: seven at 44.1 kHz / 16-bit, six at 44.1 kHz / 24-bit, four at 192 kHz / 24-bit, two at 96 kHz / 24-bit and one at 176.4 kHz / 24-bit.
- **Against the development Mac,** item by item, from the first command to sound: 0.55 s longer in the middle over the 18 tracks both played in the first run, and 0.57 s over 19 in the second. The differences run from 1.5 s shorter to 6.1 s longer. The middle of each run is not a fair comparison, since the runs did not play the same 19.
- **Over the target.** First run: 7.76 s for 2 skips, and the two where the link was handed over twice, 15.16 s for 10 skips and 13.21 s for 8. Second run: 9.52 s for the same track of 2 skips, and 8.46 s for 3 skips where play was sent twice. That track's position did not move for 5 to 6 seconds after the last skip, where all but two of the others took 1 to 2.
- **A skip took 0.6 to 1.0 s** in the items of 8 skips or more, as the time from the play command to sound divided by the skips. The same sum gives 0.55 to 0.87 s in M1.

## The device

A change of the device's format stops the device and starts it again. Over the four runs it changed 36 times.

- **A change of sample rate left the device silent for 0.68 to 0.70 s,** 25 times.
- **A change of bit depth alone, for 0.18 to 0.24 s,** 11 times.
- **Once a track's position was moving, the device did not stop again** before the trial paused Music, in any of the 48 that played, except in the changes described next.

RateCue's log says on what occasion it changed the device.

### On a skip

RateCue saw the skip in Music's log and wrote the format of the track skipped to, 0 to 25 ms after Music logged the skip. Its lines read `Preparing 192 kHz / 24-bit for the track skipped to, 25 ms after Music logged the skip…`.

- **The device's last change was of this kind in 10 of the 13 items of the first run, and in 11 of the 15 of the second.**
- **The device was running again in the track's format before the track's position moved:** 0.6 to 27.9 s before in the first run, 2.3 s in the middle, and 0.65 to 26.9 s in the second, 3.5 s in the middle.
- **So nothing of the chosen track went to a device in another format.** The device was running during some of the skips, by its own log, in whatever format it then had. The skipped tracks' positions say nothing of them was played.

### As the track begins

When RateCue had not prepared the format on a skip, it wrote it from the decoder's report: `Switching to 44.1 kHz / 24-bit from decoder evidence…`. That report comes when the track starts.

- **3 items of the first run, 4 of the second and 2 of the link test.** Eight of the nine were tracks of 1, 2 or 3 skips, and the ninth was the track of 17 skips below. Not every track of few skips went this way: others of 2 and 3 skips were prepared on a skip.
- **The device stopped within a quarter of a second of the track's first movement:** between 0.15 s before the sequence first saw the position move and 0.25 s after.
- **It was then silent for 0.7 s,** or 0.2 s in the one change of bit depth alone, and started again in the track's format.
- **RateCue does not pause Music for a change of this kind.** Whether the track loses those 0.7 s or waits for them was not measured.
- **A track started by hand in Music is in the same position,** by RateCue's design: nothing is known of its format until the decoder reports it. That was not tried here. What the skips add is that RateCue often learns the format on the way.

### Two changes in one item

Three times the device changed twice in an item.

- **The track of 17 skips, in the first run,** below.
- **The first of the two where another album started.** RateCue set the device for that album, then for the chosen one.
- **A track of 10 skips, in the second run.** RateCue prepared 48 kHz for a track on the way, 4.1 s before the last skip, and Core Audio refused its next write. On the last skip it prepared the chosen track's 44.1 kHz, and the device was running in it 0.65 s before the position moved.

### The 17 skips

The chosen track was the eighteenth of a six-disc set of 107. It has now been seen in three formats.

- **M1, on the development Mac:** 48 kHz / 24-bit.
- **The first run:** RateCue prepared 96 kHz / 24-bit on the first skip. On the next it tried again, and Core Audio refused the write: `Predicted switch did not complete: Core Audio rejected the format write.` The chosen track then began in a lossy stream at 48 kHz, and RateCue changed the device to 48 kHz as it began. After 20 seconds the track was still lossy and the device at 48 kHz.
- **The second run:** 96 kHz / 24-bit, with the device ready almost 9 seconds before the track's position moved.

Whether Music goes on to a better stream later in a track was not watched.

### What else RateCue logged

| RateCue's line | First run | Second run |
| --- | --- | --- |
| `Holding current playback through transient Music observation failure` | 77 | 79 |
| `Music could not be read (Apple event -1728)` | 9 | 5 |
| `The predicted track change did not happen` | 4 | 3 |
| `Predicted switch did not complete: Core Audio rejected the format write` | 1 | 1 |
| `Music process lookup came back empty` | 4 | 4 |
| `Automatic panel read: Music's Now Playing view is missing or ambiguous` | 162 | 169 |

- **None of these left the device in a wrong format at the end of an item.**
- **The last line** is there twice in the 47 minutes of the listener's own playing before the trials. Whether the link, the skips or the short plays bring it on was not looked into.

## Music is not running

The twentieth sequence of the first run ended 2.6 s in with "Music is not running", after the first of its 9 skips. Music was running, as it had been for a week.

- **The cause** is the system's list of running applications, which the tool asked before every command. It left Music out for one look. RateCue's log has the same thing, `Music process lookup came back empty`, four times during the run.
- **What it would have meant in the helper:** the second track of the album left playing, and the handset told that Music is not running. The trial pauses Music after an error, so here it was paused.
- **The correction:** a look that finds no Music is checked against the process found before, by asking the kernel what that process is. RateCue does the same. The record now counts the looks that missed Music.
- **In the second run two looks missed Music.** Both were followed, and all 20 played.

## Another album first

Twice in the first run, on two items running, the link had not taken when play was sent, and Music started the album its page still showed.

- **It played for 3.7 s each time,** by Music's log: from the start of its playback to the stop that began the second try. The sequence as M1 left it waits three seconds after the second link before it stops Music.
- **RateCue set the device for it** the first time, from the decoder's report, which is how it is known that the other album was being decoded and not only announced.
- **The correction:** the other album is stopped at once, when Music first says it is playing, which is before its position moves.
- **The link test** cut the wait after the link to 0.1 s to bring this about. In all 6 items play had to be sent twice, and in one Music started the other album. It was stopped 0.83 s after Music started it, with its position still at 0. All 6 then played as chosen.
- **In the second run it did not happen.**

## The helper on this Mac

The helper itself was started once, as M2 left it, listening on 127.0.0.1.

- Through it the state had what a handset shows: the playing track, RateCue's confirmed format, the device's format and that RateCue switches it, and the next track's format.
- A search of the catalog and an album's tracks were answered, and a volume of 60 was refused.
- It sent Music four questions in all, while the listener's own music played, and RateCue's log has no line from those seconds.
- No track was played through it here. The trials talk to Music directly, with the same play sequence.

## Not tried

- **What is heard.** No account of it is in this record.
- **A play through the helper,** the helper installed with its launch agent, and a paired remote on another Mac, which is what ends M3.
- **An album from its top across a change of format.** The one item with no skips needed no change.
- **More than 20 seconds of a track,** and so a track that begins in a lesser stream and goes on in a better one.
- **A choice made as a track ends,** when RateCue may be about to pause Music for a change of its own.
- **A whole session of listening with the helper asking Music once a second.**
- **Music's window closed, hidden or on another desktop.**
- The same on another day.

## What it means for the plan

- **The skips hold on the device.** 333 skips, each acted on, none heard by its position, and they are how RateCue learns the format before the track sounds.
- **Two corrections were made to the sequence's surroundings,** both tested from this record and both met again on the device: Music is followed across a look that misses it, and another album is stopped at once.
- **A track of few skips can begin as the device changes,** with 0.7 s of silence at its very start. It was so for 3 of 13 changes in the first run and 4 of 15 in the second. Whether that is heard, and whether anything should be done about it in the remote or in RateCue, is for the listening test and the owner.
- **The targets of 5 s and a second a skip were missed by 3 of 19 and 2 of 20,** and a chosen track takes half a second longer here than on the development Mac.

## What to listen for

The milestone ends on the owner's account of these. Items of the plan can be played again by number on the Hi-Fi Mac. The command takes Music over and replaces its queue, so it is for when nothing else is playing:

```sh
cd Helper
swift run -c release remotectl trial run ../Trials/M1/plan-tracks.json /tmp/listen.json --items 4,5,14,15
```

- **The start of a track that changes the device as it begins.** Items 5 and 15 did in both runs of 20, each after the item before it in the plan. Items 4 and 14 were ready ahead both times. So the four above are two of each kind, in turn. Which way an item goes depends on the format the one before leaves the device in, and on whether RateCue prepared it on a skip.
- **The skips.** Whether anything is heard while tracks are passed. Item 17 passes 48.
- **Another album starting.** Adding `--settle 0.1` brought it about in one item of six in the link test.
