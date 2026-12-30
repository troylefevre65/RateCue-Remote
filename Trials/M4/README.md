# M4: the Hi-Fi

The record of milestone M4 of the [plan](../../PLAN.md#m4-the-hi-fi), as far as it has gone: the play sequence on the Hi-Fi Mac, with the DAC and with RateCue switching. Chosen tracks were played from search results, and each was left to play for 20 seconds while RateCue's status was read.

**The milestone is not ended.** It ends when the owner has listened and said what was heard. Nothing on this page is an account of what was heard: it is what Music, RateCue, the audio device and their logs said. [What to listen for](#what-to-listen-for) is at the end.

Run on Dec 21, 2026 between 11:35 AM and 12:35 PM on the Hi-Fi Mac: a Mac mini, macOS 27.3 (26C62), Music 1.7.3, playing through a USB converter into a DAC, with RateCue 0.9.2 set to change the device's format. RateCue's settings were as the listener keeps them: its switcher on, matching the bit depth, switching 150 ms ahead of a track change, pausing Music while the device switches, and switching for the stream Music steps up to. Everything was done with `remotectl trial run`, which talks to Music through its scripting interface with no helper between. The 20 chosen tracks are the ones M1 played on the development Mac, from [the same plan](../M1/plan-tracks.json).

## In short

Five runs, 69 sequences in all.

| Question | Answer | Runs |
| --- | --- | --- |
| Is the chosen track reached? | Yes, by title and album, to the letter. | 68 of 69. One was ended early by a fault of the tool's own, since corrected |
| Does it then play? | Not always. Twice a request of Music's own failed, Music paused itself on the chosen track, and the sequence reported it. | 66 of 68, the two in the third run |
| Is a wrong track left playing? | No. | All 66 that played were still the chosen track, and playing, at the end of the listening time |
| Does Music act on every skip? | Yes. | 486 skips, none sent twice |
| Is a skipped track heard, by its position? | No. | Every skipped track was still at position 0 when Music left it |
| Does the device end in the track's format? | Yes. | 66 of 66, across 52 changes of the device's format |
| Is the device ready before the track sounds? | Mostly. Otherwise it changes as the track begins, the device is silent for 0.7 s, and the track waits for it. | Ready in 10 of 13 items that needed a change in the first run, 11 of 15 in the second and 9 of 13 in the third |
| Does the device change in the middle of a track? | Once, 8.4 s in, when Music went from a lossy stream to the lossless one. | 1 of 66 |
| Is another album heard first? | It played for 3.7 s twice in the first run. The sequence now stops it at once. | Stopped 0.83 s after it started in the link test, its position still at 0. It did not happen in the second or third run |
| How long from the choice to sound? | Half a second longer than the same track took on the development Mac. | 2.3 to 31.0 s in the second run |
| Is the library changed, or Music's volume? | No. | 28 tracks, 0 streams, 13 playlists and a volume of 100 before and after each run |

## What was run

| | When | What | Code |
| --- | --- | --- | --- |
| Pilot | 11:35:05 to 11:36:24 AM | 3 chosen tracks, 20 s each | As M2 left it, with the trial's new record |
| First run | 11:37:09 to 11:46:41 AM | 20 chosen tracks, 20 s each | The same |
| Link test | 11:56:26 to 11:57:45 AM | 6 chosen tracks, 4 s each, with the wait after the link cut from 1 s to 0.1 s | With M3 and the two corrections below |
| Second run | 11:58:22 AM to 12:08:15 PM | 20 chosen tracks, 20 s each | The same as the link test |
| Third run | 12:25:00 to 12:35:10 PM | 20 chosen tracks, 20 s each | As committed: the hardening of the same morning, and the two corrections |

**The third run is of the code as committed.** The hardening made on the development Mac the same morning came to `main` while the first runs were playing. The corrections sit on top of it, and the third run played the two together.

The records are [`record-pilot.json`](record-pilot.json), [`record-tracks.json`](record-tracks.json), [`record-link.json`](record-link.json), [`record-tracks-2.json`](record-tracks-2.json) and [`record-tracks-3.json`](record-tracks-3.json). Each has, for every item, what the sequence did and a timeline of what RateCue's status showed: the track's format, its certainty, the device's format, and RateCue's own line about its switcher.

**Where each figure comes from.**

- **What the sequence did, and its times:** the record. The sequence looks at Music every 0.1 s.
- **The times of commands:** Music's own log, to the millisecond.
- **When the device changed:** the system's log of the audio device, which has a line when the device stops and one when it starts again, with the sample rate it starts in. The status RateCue writes is not used for times: it is rewritten when something changes and about every 2.25 seconds besides, so it can show a change late.
- **Why RateCue changed it:** RateCue's session log, read every 15 seconds during the runs because it keeps only its last 100 lines. Its times are to the second.

The logs are kept with the record, and two tools work its figures out from them: [the logs and the tools](#the-logs-and-the-tools).

## The three runs of 20

| | First run | Second run | Third run |
| --- | --- | --- | --- |
| The chosen track reached, by title and album | 19 of 20 | 20 of 20 | 20 of 20 |
| Played as chosen | 19 | 20 | 18 |
| Skips, each acted on and none sent twice | 145 | 153 | 153 |
| Still the chosen track and playing after the listening time | 19 of 19, at 19.7 to 20.7 s | 20 of 20, at 19.6 to 20.7 s | 18 of 18, at 19.2 to 20.5 s |
| Answers other than "playing" while a track that played was listened to, asked once a second | 0 | 0 | 0 |
| Positions that went back | 0 | 0 | 0 |
| The device ended in the track's format | 19 of 19 | 20 of 20 | 18 of 18 |
| Items that played in which the device's format changed | 13 | 15 | 13 |
| From the play command to sound | 1.50 to 29.79 s, 4.44 s in the middle | 1.22 to 29.95 s, 6.26 s in the middle | 1.44 to 14.04 s, 5.31 s in the middle |
| From the first command to sound | 2.59 to 30.90 s, 5.62 s in the middle | 2.33 to 31.04 s, 7.36 s in the middle | 2.53 to 15.14 s, 6.41 s in the middle |
| Over the target of 5 s and a second a skip | 3 | 2 | 1 |
| Play sent more than once, and Music then started | 4 | 6 | 6 |
| The link handed over twice | 2 | 0 | 0 |
| Looks that missed Music while it ran | Not counted. One ended the twentieth item. | 2, both followed | 1, followed |

- **The one not reached** is the first run's twentieth, [below](#music-is-not-running). **The two that did not play** are the third run's sixteenth and seventeenth, [below](#music-pauses-itself). The track of 48 skips is one of them, which is why the third run's longest times are shorter.
- **The formats,** as RateCue confirmed them from Music's decoder. First run: six at 44.1 kHz / 16-bit, six at 44.1 kHz / 24-bit, four at 192 kHz / 24-bit, one each at 176.4 kHz / 24-bit, 96 kHz / 24-bit and 48 kHz lossy. Second run: seven at 44.1 kHz / 16-bit, six at 44.1 kHz / 24-bit, four at 192 kHz / 24-bit, two at 96 kHz / 24-bit and one at 176.4 kHz / 24-bit. Third run: six, five, four, two and one of the same.
- **Against the development Mac,** item by item, from the first command to sound: 0.55 s longer in the middle over the 18 tracks both played in the first run, 0.57 s over 19 in the second and 0.53 s over 17 in the third. The differences run from 1.5 s shorter to 6.1 s longer. The middle of each run is not a fair comparison, since the runs did not play the same tracks.
- **Over the target.** First run: 7.76 s for 2 skips, and the two where the link was handed over twice, 15.16 s for 10 skips and 13.21 s for 8. Second run: 9.52 s for the same track of 2 skips, and 8.46 s for 3 skips where play was sent twice. Third run: 8.31 s for that track of 2 skips again, with play sent twice. In the first two runs its position did not move for 5 to 6 seconds after the last skip, where all but two of the others took 1 to 2.
- **A skip took 0.6 to 1.0 s** in the items of 8 skips or more, as the time from the play command to sound divided by the skips. The same sum gives 0.55 to 0.87 s in M1.

## The device

A change of the device's format stops the device and starts it again. Over the five runs it changed 52 times.

- **A change of sample rate left the device silent for 0.68 to 0.71 s,** 35 times.
- **A change of bit depth alone, for 0.18 to 0.24 s,** 17 times.
- **Once a track's position was moving, the device did not stop again** before the trial paused Music, in any of the 66 that played, except in the changes described next.

RateCue's log says on what occasion it changed the device.

### On a skip

RateCue saw the skip in Music's log and wrote the format of the track skipped to, 0 to 25 ms after Music logged the skip. Its lines read `Preparing 192 kHz / 24-bit for the track skipped to, 25 ms after Music logged the skip…`.

- **The device's last change was of this kind in 10 of the 13 items of the first run, 11 of the 15 of the second and 9 of the 13 of the third.**
- **The device was running again in the track's format before the track's position moved:** 0.6 to 27.9 s before in the first run, 2.3 s in the middle, 0.65 to 26.9 s in the second, 3.5 s in the middle, and 0.55 to 10.0 s in the third, 4.2 s in the middle.
- **So nothing of the chosen track went to a device in another format.** The device was running during some of the skips, by its own log, in whatever format it then had. The skipped tracks' positions say nothing of them was played.

### As the track begins

When RateCue had not prepared the format on a skip, it wrote it from the decoder's report: `Switching to 44.1 kHz / 24-bit from decoder evidence…`. That report comes when the track starts.

- **3 items of the first run, 4 of the second, 4 of the third and 2 of the link test.** Eleven of the thirteen were tracks of 1, 2 or 3 skips. The others were of 4 skips, and the 17 skips below. Not every track of few skips went this way: others of 2 and 3 skips were prepared on a skip. The track of 1 skip went this way in all three runs.
- **The device stopped within a quarter of a second of the track's first movement:** between 0.15 s before the sequence first saw the position move and 0.25 s after.
- **It was then silent for 0.7 s,** or 0.2 s in the two changes of bit depth alone, and started again in the track's format.
- **The track waits for the device, by its position.** Over the pilot and the three runs of 20, after the listening time, the 51 tracks whose device did not stop for a change of sample rate once they had begun stood at 20.2 to 20.7 s, 20.5 s in the middle. The 8 whose device stopped for 0.7 s as they began stood at 19.65 to 19.9 s: 0.6 to 0.8 s behind. So the 0.7 s is not cut from the track. RateCue does not pause Music for a change of this kind, and Music was never seen as anything but playing.
- **A track started by hand in Music is in the same position,** by RateCue's design: nothing is known of its format until the decoder reports it. That was not tried here. What the skips add is that RateCue often learns the format on the way.

### In the middle of a track

Once, in the third run. The track of 2 skips that had been slow to start in the first two runs started in 1.8 s this time, in a lossy stream at 48 kHz.

- **As it began,** RateCue changed the device from 44.1 kHz to 48 kHz, from the decoder's report.
- **8.4 s after its position first moved,** Music went on to the stream at 176.4 kHz / 24-bit, and RateCue changed the device again: `Switching to 176.4 kHz / 24-bit from decoder evidence…`. The device was silent for 0.71 s.
- **The track waited both times:** after the listening time it stood at 19.2 s, 1.3 s behind the others.
- **This is RateCue's switch for the stream Music steps up to,** which the listener keeps on. Neither is of the remote's making: Music chooses the stream, and RateCue follows it.

### Two changes in one item

Four times the device changed twice in an item. One is the track just described.

- **The track of 17 skips, in the first run,** below.
- **The first of the two where another album started.** RateCue set the device for that album, then for the chosen one.
- **A track of 10 skips, in the second run.** RateCue prepared 48 kHz for a track on the way, 4.1 s before the last skip, and Core Audio refused its next write. On the last skip it prepared the chosen track's 44.1 kHz, and the device was running in it 0.65 s before the position moved.

### The 17 skips

The chosen track was the eighteenth of a six-disc set of 107. It has now been seen in three formats.

- **M1, on the development Mac:** 48 kHz / 24-bit.
- **The first run:** RateCue prepared 96 kHz / 24-bit on the first skip. On the next it tried again, and Core Audio refused the write: `Predicted switch did not complete: Core Audio rejected the format write.` The chosen track then began in a lossy stream at 48 kHz, and RateCue changed the device to 48 kHz as it began. After 20 seconds the track was still lossy and the device at 48 kHz.
- **The second and third runs:** 96 kHz / 24-bit, with the device ready 9 and 10 seconds before the track's position moved.

Whether Music goes on to a better stream later in a track was not watched.

### What else RateCue logged

| RateCue's line | First run | Second run | Third run |
| --- | --- | --- | --- |
| `Holding current playback through transient Music observation failure` | 77 | 79 | 73 |
| `Music could not be read (Apple event -1728)` | 9 | 5 | 10 |
| `The predicted track change did not happen` | 4 | 3 | 3 |
| `Predicted switch did not complete: Core Audio rejected the format write` | 1 | 1 | 0 |
| `Music process lookup came back empty` | 4 | 4 | 0 |
| `Automatic panel read: Music's Now Playing view is missing or ambiguous` | 159 | 166 | 167 |

- **None of these left the device in a wrong format at the end of an item.**
- **The last line** is there twice in the 47 minutes of the listener's own playing before the trials. Whether the link, the skips or the short plays bring it on was not looked into.

## Music is not running

The twentieth sequence of the first run ended 2.6 s in with "Music is not running", after the first of its 9 skips. Music was running, as it had been for a week.

- **The cause** is the system's list of running applications, which the tool asked before every command. It left Music out for one look. RateCue's log has the same thing, `Music process lookup came back empty`, four times during the run.
- **What it would have meant in the helper:** the second track of the album left playing, and the handset told that Music is not running. The trial pauses Music after an error, so here it was paused.
- **The correction:** a look that finds no Music is checked against the process found before, by asking the kernel what that process is. RateCue does the same. The record now counts the looks that missed Music.
- **In the second run two looks missed Music, and in the third one.** All three were followed, and the sequences went on.
- **The hardening added a second look,** made by AppleScript before every command. It did not say that Music was not running at any time in the third run.

## Music pauses itself

In the third run two items running reached the chosen track and did not play it. Music had paused itself. Neither RateCue nor the sequence sent a pause: Music's log has no pause command there.

- **The first, a track of 6 skips.** 2.7 s after play was sent, Apple's store answered one of Music's requests with an HTTP 500, for the track the third skip had reached. Music's log: `Asset failed to load`, then `Stopping playback for a first item or unrecoverable asset loading error`, then `Pausing for an error in Solo playback`. The three skips left were acted on all the same, and the chosen track was reached, paused, at position 0.
- **The second, the track of 48 skips,** 71 seconds later. All 48 skips were acted on. Then a request of Music's for the chosen track failed, `The network connection was lost`, and 7.3 s after the last skip Music gave up and paused in the same way.
- **What the sequence did:** it waited its 10 seconds for the position to move and reported `noSound`, with the chosen track as what Music was left on. That is what a handset would be told. The trial then found Music paused on the chosen track at position 0, both times.
- **The item after them played,** 26 seconds after the second.
- **It did not happen in the other four runs.** Music's log has `Pausing for an error` twice between 11:35 AM and 12:35 PM, and these are the two.
- **Not known:** whether Apple's service and the network failed by themselves, or whether the runs had a part in it. They had sent more than 400 skips in the hour before, each of which starts Music loading a track.
- **Not tried:** sending play again. A sequence that finds Music paused at position 0 on the chosen track does not do so today.

## Another album first

Twice in the first run, on two items running, the link had not taken when play was sent, and Music started the album its page still showed.

- **It played for 3.7 s each time,** by Music's log: from the start of its playback to the stop that began the second try. The sequence as M1 left it waits three seconds after the second link before it stops Music.
- **RateCue set the device for it** the first time, from the decoder's report, which is how it is known that the other album was being decoded and not only announced.
- **The correction:** the other album is stopped at once, when Music first says it is playing, which is before its position moves.
- **The link test** cut the wait after the link to 0.1 s to bring this about. In all 6 items play had to be sent twice, and in one Music started the other album. It was stopped 0.83 s after Music started it, with its position still at 0. All 6 then played as chosen.
- **In the second and third runs it did not happen.**

## The helper on this Mac

The helper itself was started once, as M2 left it, listening on 127.0.0.1.

- Through it the state had what a handset shows: the playing track, RateCue's confirmed format, the device's format and that RateCue switches it, and the next track's format.
- A search of the catalog and an album's tracks were answered, and a volume of 60 was refused.
- It sent Music four questions in all, while the listener's own music played, and RateCue's log has no line from those seconds.
- No track was played through it here. The trials talk to Music directly, with the same play sequence.

## The logs and the tools

The logs the figures were taken from are in [`logs`](logs). Two tools in [`tools`](tools) work the figures out from them and from the records, so that a figure on this page can be checked, and the same can be done for a run on another day.

| File | What it is |
| --- | --- |
| [`logs/system-1135-1208.txt`](logs/system-1135-1208.txt) | The system's log from 11:35 AM to 12:08 PM, cut down to Music's commands and the audio device's stops and starts: the pilot, the first run, the link test and the second run |
| [`logs/system-1225-1235.txt`](logs/system-1225-1235.txt) | The same for the third run |
| [`logs/ratecue-pilot-and-first-run.json`](logs/ratecue-pilot-and-first-run.json), [`logs/ratecue-link-test-and-second-run.json`](logs/ratecue-link-test-and-second-run.json), [`logs/ratecue-third-run.json`](logs/ratecue-third-run.json) | RateCue's session log over the same minutes, as a list of its lines |
| [`logs/music-pauses.txt`](logs/music-pauses.txt) | Music's lines about the two times it paused itself |
| [`tools/device_timing.py`](tools/device_timing.py) | When the device changed, against each item's last skip and the first movement of its position: the figures of [The device](#the-device) |
| [`tools/summarise.py`](tools/summarise.py) | The counts and times of a record, RateCue's lines counted, and each track against M1: the tables of [The three runs of 20](#the-three-runs-of-20) and [What else RateCue logged](#what-else-ratecue-logged) |

Both tools need only Python 3, and with no arguments they go over the runs of this page:

```sh
python3 Trials/M4/tools/summarise.py
python3 Trials/M4/tools/device_timing.py
```

Each takes other records and logs by name. `--help` says how.

**The system's log** was cut down with a command of this shape, once for each stretch, after its runs had ended:

```sh
log show --start "2026-12-21 11:35:00" --end "2026-12-21 12:08:30" --info --debug --style compact --predicate '
  (process == "coreaudiod" AND (eventMessage CONTAINS "HALS_IOEngine2::StartIO"
    OR eventMessage CONTAINS "HALS_IOEngine2::StopIO" OR eventMessage CONTAINS "_StartIO("
    OR eventMessage CONTAINS "IO Stopped Context" OR eventMessage CONTAINS "Created node -Output"))
  OR (process == "Music" AND (eventMessage CONTAINS "cmd>"
    OR eventMessage CONTAINS "Creating AudioQueue with format"))'
```

- **`--info --debug` is needed.** The lines are not at the level `log show` gives by default.
- **Its output is kept as `.txt`.** The repository leaves files named `.log` out.
- **It was not run while a track played.** It keeps the Mac busy for up to a minute, and the times it reports are the system's, so nothing is lost by waiting.

What its lines say:

| Line | Meaning |
| --- | --- |
| Music, `cmd> skipNext command`, `cmd> play command`, `cmd> stop command`, `cmd> pause command` | A command reached Music, to the millisecond |
| Music, `Creating AudioQueue with format:'qlac' … sampleRate:` | Music made a decoder for a track. `qlac` is lossless and `qaac` lossy |
| coreaudiod, `IO Stopped Context 246 after N frames` | The device stopped |
| coreaudiod, `_StartIO(100) succeeded on Context 246` | The device is running again |
| coreaudiod, `Created node -Output … sample rate = X`, straight after a stop | The stop was for a change of format, and X is the new sample rate |

- **Context 246 was Music's output on the DAC that day.** The number can differ on another day. The tool takes the context with the most stops unless it is told another.
- **A stop with no such line after it** is a stop with no change of format, as when Music is paused or stopped. The tool lists those within an item apart from the changes of format. None came once a track's position was moving.

**RateCue's log** was read with `RateCue app logs` every 12 to 15 seconds during the runs, and the readings were joined where they overlap.

- **Its times are to the second,** so the tools use it for what RateCue did and why, and the system's log for when.
- **The first 20 seconds of the link test are not in it.** The first reading did not reach back that far.

**Where a tool and this page differ.** `summarise.py` gives 144 skips for the first run, and this page 145. The one skip of the item that ended early is in Music's log and not in the record, which is all that tool reads.

## Not tried

- **What is heard.** No account of it is in this record.
- **A play through the helper,** the helper installed with its launch agent, and a paired remote. All three were seen since, as [M3](../../PLAN.md#how-m3-ended) has it.
- **An album from its top across a change of format.** The one item with no skips needed no change.
- **More than 20 seconds of a track.** A track that begins in a lesser stream and goes on in a better one was seen once, by chance, and cannot be brought about at will.
- **A choice made as a track ends,** when RateCue may be about to pause Music for a change of its own.
- **A whole session of listening with the helper asking Music once a second.**
- **Music's window closed, hidden or on another desktop.**
- The same on another day.

## What it means for the plan

- **The skips hold on the device.** 486 skips, each acted on, none heard by its position, and they are how RateCue learns the format before the track sounds.
- **Two corrections were made to the sequence's surroundings,** both tested from this record and both met again on the device: Music is followed across a look that misses it, and another album is stopped at once.
- **The hardening and the corrections ran together on the device,** in the third run, and neither got in the other's way.
- **A track of few skips can begin as the device changes.** The device is silent for 0.7 s at the track's very start and the track waits for it. It was so for 3 of 13 items in the first run, 4 of 15 in the second and 4 of 13 in the third. Whether that is heard, and whether anything should be done about it in the remote or in RateCue, is for the listening test and the owner.
- **Music can pause itself when a request of its own fails.** The sequence reports it and leaves nothing wrong playing. Whether it should send play once more before it gives up is a decision to make: it was not tried.
- **The targets of 5 s and a second a skip were missed by 3 of 19, 2 of 20 and 1 of 18,** and a chosen track takes half a second longer here than on the development Mac.

## What to listen for

The milestone ends on the owner's account of these. Items of the plan can be played again by number on the Hi-Fi Mac. The command takes Music over and replaces its queue, so it is for when nothing else is playing:

```sh
cd Helper
swift run -c release remotectl trial run ../Trials/M1/plan-tracks.json /tmp/listen.json --items 4,5,14,15
```

- **The start of a track that changes the device as it begins.** Item 15 did in all three runs of 20, and item 5 in the first two, each after the item before it in the plan. Items 4 and 14 were ready ahead every time. So the four above are two of each kind, in turn. Which way an item goes depends on the format the one before leaves the device in, and on whether RateCue prepared it on a skip.
- **The skips.** Whether anything is heard while tracks are passed. Item 17 passes 48.
- **Another album starting.** Adding `--settle 0.1` brought it about in one item of six in the link test.
