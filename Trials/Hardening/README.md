# Hardening: the helper on a Mac with nobody at it

The scripts that tried the helper as an appliance, and what they gave on the development Mac. [The plan](../../PLAN.md#hardening-for-a-mac-with-nobody-at-it) says what was found and what was changed. This page is for running the same again. They were run on the Hi-Fi Mac the same afternoon, and [what they gave there](#what-they-gave-on-the-hi-fi-mac) is below.

Run on Dec 21, 2026 on a MacBook Air playing through its own speakers, macOS 27.3, Music 1.7.3, with the helper started by hand for that Mac only.

## The scripts

Each watches a helper that is already running, and none starts one. They take the programs from the installed app, or from `RATECUE_REMOTE_BIN` when that is set:

```sh
export RATECUE_REMOTE_BIN="$(cd Helper && swift build -c release --show-bin-path)"
"$RATECUE_REMOTE_BIN/ratecue-remote-helper" run --this-mac-only    # in another window
sh Trials/Hardening/soak.sh 20
```

| Script | What it does | Sound | Leaves behind |
| --- | --- | --- | --- |
| [`stress.sh`](stress.sh) | A new connection for each of many "pause" commands, with the helper's memory after each batch. Run it with Music not playing. | None | Nothing |
| [`soak.sh`](soak.sh) | One client connected throughout, a state request every ten seconds, and the helper's memory, processor time and open files each minute. | None | Nothing |
| [`held-still.sh`](held-still.sh) | Holds the helper still with a client connected, as sleep holds it, and lets it go. | None | Nothing |
| [`two-clients.sh`](two-clients.sh) | Two clients watch while a third chooses an album. | About 3 s | Music stopped |
| [`music-quit.sh`](music-quit.sh) | Quits Music under the helper, asks the helper to play, opens Music again and chooses an album. | About 3 s | Music open and stopped |

What a run writes goes to a folder under the temporary directory, or to `RATECUE_REMOTE_OUT`.

**As written here, three of the five have been run:** `stress.sh`, `soak.sh` and `held-still.sh`, each briefly, after the runs below. `two-clients.sh` and `music-quit.sh` were made from the scripts that produced the results below by changing where they find the programs and where they write. They have been checked for syntax and not run in this form.

**On the Hi-Fi Mac all five were run as written.**

## What they gave on the development Mac

| Run | Result |
| --- | --- |
| 900 connections, three batches of 300, Music stopped | None failed. Memory 27, 26 and 23 MB after each batch, as Activity Monitor counts it, and 40 MB resident. About 17 ms of processor a connection. |
| Twenty minutes, Music stopped | [`record-soak.txt`](record-soak.txt). None of 120 requests failed. Memory 19 MB at every minute, 34.1 to 34.4 MB resident, 27 open files throughout, 2.15 s of processor: 0.18% of a core. |
| Held still for 60 seconds | The helper logged `The helper was not running for 60 seconds. 2 connections kept, to be checked.` The client stayed connected and was told of the next change. |
| Two clients watching | Both were told the album was playing. |
| Music quit and opened again | The client was told Music was not running. Asked to play, the helper answered `musicNotRunning` and Music stayed closed. An album chosen 6 seconds after Music opened played. |

Before the changes the plan describes, the same run of Music quitting showed two faults: for a moment the client was told Music was "not responding", and an album chosen 12 seconds after Music opened was reported as failed while Music went on to play it.

## What they gave on the Hi-Fi Mac

Run on Dec 21, 2026 between 1:51 and 2:24 PM on a Mac mini playing through a DAC, macOS 27.3, Music 1.7.3, with RateCue 0.9.2 changing the device's format. The helper was 0.2.0, built there from `main` and started by hand for that Mac only. In every run of the two scripts that make sound but the first, a further client watched, to put a time on each event.

| Run | Result |
| --- | --- |
| 900 connections, three batches of 300, Music stopped | None failed. Memory 19 MB before, and 31, 30 and 30 MB after each batch, as Activity Monitor counts it. 32.3 to 32.5 MB resident. About 21 ms of processor a connection, and 26 open files before and after. |
| Twenty minutes, Music stopped | [`record-soak-hi-fi.txt`](record-soak-hi-fi.txt). None of 120 requests failed. 27 open files throughout, and 2.77 s of processor: 0.23% of a core. Memory fell from 26 to 22 MB, and from 30.6 to 19.5 MB resident: the run came straight after the 900 connections. The tests of the change below were built and run on the same Mac between its eighth minute and its fifteenth. |
| Held still for 60 seconds | The helper logged `The helper was not running for 60 seconds. 1 connection kept, to be checked.` The client stayed connected, and a new one was answered. |
| Two clients watching, twice | Both were told the album was playing, both times. The second time both were told of the pause within a second. The first time neither was told of it in the 3.5 seconds they went on watching. |
| Music quit and opened again, twice | Both times the client was told Music was not running, the helper answered `musicNotRunning` when asked to play, and Music stayed closed. The second time the album chosen 6 seconds after Music opened played, and the client was told of it and of the pause. The first time nothing played: see below. |

The library had 28 tracks, 0 streams and 13 playlists before and after, and Music's volume stayed at 100.

### A Music that took a minute to open

The first time Music was quit it had been running for a week. Opened again, it answered nothing for 66 seconds.

- **Music's own log** is busy for two seconds after the launch, has eleven lines in the 56 seconds that follow, and then thousands. RateCue could not read Music from 1:53:12 to 1:54:18 PM.
- **The client already watching was told** `musicNotAnswering`, 11 seconds after Music was opened.
- **A new client was not answered.** The album chosen 6 seconds after Music opened, and the pause after it, each ended after 10 seconds with `The helper did not answer in time`. So nothing played, and that run made no sound.
- **Why:** the first thing the helper tells a client is to be no more than two seconds old, so with nothing that fresh it reads Music again before it answers. While Music does not answer, that read waits its ten seconds behind the reads already waiting, and the client gives up at ten.
- **The helper answered at once** when next asked, 16 seconds after Music had come to life.
- **It was seen once.** Three minutes later Music was quit and opened again, and answered in 2 seconds. Whether the minute belongs to a Music that has run for a week is not known.
- **What it would have meant:** on a Mac with nobody at it Music is opened at login, and a remote picked up in such a minute would not connect and would not be told why.
- **Changed since:** a client that says hello waits three seconds at most for Music. Then it is told that Music is not answering, and is sent what Music says when it does answer. The helper's log now has a line when Music stops answering and one when it answers again.
- **The change was tried on the same Mac** with Music held still by a signal for 28 seconds while it was stopped, which makes no sound. Each of three new clients was answered in 3.2 seconds with `musicNotAnswering`. The client already watching was told the same with the first of them. A pause sent meanwhile was answered `musicTimeout` after 13.5 seconds. The watching client was told how Music stood 0.3 seconds after Music was let go, and a new client was then answered at once.

### The pause that was not passed on

In the first run of `two-clients.sh` the pause reached Music at 1:51:19 PM and both clients watched for 3.5 seconds more without being told.

- **Music was changing streams.** The album had begun in a lossy stream at 48 kHz, and Music made its decoders for the lossless one at 176.4 kHz two seconds before the pause and again within a third of a second after it. RateCue logged a failed reading of Music in that second.
- **In the second run** the album began in the lossless stream, and both clients were told of the pause within a second.
- **Not known:** whether Music went on answering "playing", or did not answer. The helper's log says nothing of its looks at Music.

## Not run

- **Any of it with the helper started by its launch agent.** On the Hi-Fi Mac it was started by hand.
- **Real sleep.** `held-still.sh` stops the helper and not the network under it.
- **A Music that is slow to open, with the change.** The change was tried on a Music held still by a signal, which is a stand-in for it.
- **A listener that fails,** which nothing here brings about.
- **`soak.sh` with Music playing,** when the helper asks Music a question a second, and for hours.
