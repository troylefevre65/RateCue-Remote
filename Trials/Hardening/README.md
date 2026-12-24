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

## With a phone on Dec 22: answers that went missing

On Dec 22, 2026 the helper was [installed on the Hi-Fi Mac](../../PLAN.md#m3-the-network), started by its launch agent, and a phone was paired with it. In the phone's first hour it was told twice that Music was not answering, pictures it asked for took ten seconds, and once Music took nine commands in under four seconds, 25 seconds and more after they were tapped and after the phone had gone. What follows was found on that Mac the same morning: macOS 27.3, Music 1.7.3, RateCue 0.9.2 changing the device's format, the helper 0.2.0 of `main`.

### What was seen

- **Taps that reached Music late, 9:15 to 9:16.** The phone connected at 9:15:04, and Music took `play` three seconds later and two skips at 9:15:20.7 and 9:15:21.2. The phone left at 9:15:47 and was back two seconds later. In the 20 seconds of that connection the helper sent it one thing, the answer to its hello at 9:15:52: Music is not answering. The phone left again at 9:16:09. From 9:16:13.2 to 9:16:16.9, with no client connected, Music took two skips, a pause and six `back` commands.
- **Looks that took ten seconds, 9:37,** in [the phone's own log](../../PLAN.md#for-the-helper-from-the-phones-first-morning-with-it): three times the state came without its track and had it back a quarter of a second later, and a picture asked for meanwhile was answered after ten seconds.
- **The same, made to happen, 9:39 to 9:40.** An album was chosen through the helper, two `next` were sent 0.43 seconds apart, and the picture was asked for, as the phone asks. Each was answered within 1.3 seconds. Seven seconds later the helper stopped hearing from Music: its log has `Music did not answer when asked what is playing.` at 9:40:14 and `Music answers again, 30 seconds after the first question it left unanswered.` at 9:40:34. The helper's process was sampled through it.

### Two things were behind it

**The helper asked Music from a thread that changed, and answers went missing.**

- **The code said that Music is talked to on the main thread, and it was not.** The helper ended its start with `dispatchMain()`, which parks the main thread and gives the main queue to whichever thread of the pool is free. The sample shows the main thread parked for all of its 51 seconds and the queue served by several threads. That queue spent 68% of the time inside one call or another to Music, nearly all of it waiting for a reply.
- **Music was not what kept it waiting.** In those 30 seconds Music's main thread went on logging the track's progress, and every 2.5 seconds it refused, on time, the Apple Events of another program on that Mac that it does not allow. It logged no reply sent late when the 30 seconds were over.
- **One question at a time went unanswered,** not Music as a whole. A look at Music puts about eleven questions. In the looks of 9:37 the first two, the player's state and the volume, were answered, and one about the track was not: so the state came without its track.
- **Side by side, it is the thread.** The helper with the changes below was built twice, once serving its main queue from the main thread and once as before, and both looked at the same playing Music once a second for eight minutes from 10:28:34. The one built as before left 13 looks unanswered, each for ten seconds: about one in every 25 it began. The one on the main thread made some 500 looks in those eight minutes and lost none. In 66 seconds of the first one's process sampled, nearly all the waiting for Music, 29 seconds of 32, was on one thread of the pool, and three looks went unanswered in that time. The calls that were answered ran on other threads.
- **A changing thread is not all it takes.** A small program that put the helper's own question to Music from the pool's threads, with no network and no timers beside it, lost none of almost 700, over 450 changes of thread. It had made its script on the main thread, before giving the queue to the pool, and no later question ran there. The helper makes its script at the first call to Music, on whichever thread has the queue then. Whether the thread that loses answers is that one was not looked into. Apple's documentation allows `NSAppleScript` on the main thread only.

**Music itself stops answering, for about a minute.**

- **From 10:04:53 to 10:06:00 Music answered nobody.** It was paused. Its main thread logged `Assertion failure: (trackInstance != nullptr)` twice, and then nothing for 67 seconds. In the second it came back it logged the two notices about the network it owed, and 76 replies to senders that were no longer waiting. The helper, by then on the main thread, logged three looks unanswered, and the small program sixteen questions in a row.
- **It is the length of [the minute on Dec 21](#a-music-that-took-a-minute-to-open),** 66 seconds, when Music had just been opened.
- **What sets it off is not known.** The small program had sent `pause` to the paused Music a quarter of a second before, and had asked for the picture straight after, and Music answered both. It sent that pair ten more times in the two minutes that followed, and `pause` 40 times, and Music stayed awake.
- **When Music comes back it acts on everything it was sent meanwhile, at once.** A command sent to a silent Music is not lost. It is late.

### Why the taps came late

The helper asks Music one thing at a time, from one queue. A question that gets no answer holds the queue for ten seconds.

- **Every request was followed by a look at Music before the next request had its turn,** and by two more shortly after. With answers going missing, each tap waited for the looks of the taps before it.
- **A tap waited without limit, and was sent whenever its turn came,** also when the remote that sent it had gone. That is the burst at 9:16:13.
- **A question about the track that went unanswered was taken for a Music with no track.** The script caught every error at that place. So the remote saw the track go and come back, and the helper's log had nothing.
- **The log said that Music had not answered and not what it had been asked,** and nothing of what a remote had asked for.

### What was changed

- **Music is asked from the main thread,** which now runs its own loop and serves the main queue. A call from any other thread fails without Music being asked.
- **A command is sent to Music within five seconds of reaching the helper, or not at all.** `transport`, `musicVolume` and `play` are meant. One that has waited longer is answered `musicTimeout`.
- **While Music is not answering it is sent nothing but the question about what is playing.** Everything else is answered `musicTimeout` at once, and the first look Music answers lets requests through again. So what Music acts on when it comes back is, at most, the one command that found it silent.
- **No more than one look at Music waits in the queue,** and a request is no longer followed by a look of its own before the next request's turn.
- **A question the scripts leave unanswered is passed on as such,** from the four places that caught it with the errors they expect. So is macOS not letting the helper ask.
- **The log names each question Music was slow over or left unanswered,** and each command that was not sent: `Music gave no answer in 10.0 seconds: what is playing.`, `Music was slow, 3.1 seconds: the picture.`, `Music is not answering. Not sent: next track.`
- **`install.sh` waits for a running helper to end before it starts the new one.** Replacing a running helper for the first time, it failed with `Bootstrap failed: 5: Input/output error` and left no helper running.

### What was checked

- **141 tests pass,** six of them new: a silent Music is sent nothing but the look and the client is told at once; a command that has waited too long is not sent; five taps at once do not wait for each other's looks; the slow and the unanswered are reported with what was asked. The third fails with the looks as they were.
- **The run of 9:39 again, twice over, at 10:00,** with the first change alone installed: two rounds of two skips and the pictures, 45 seconds apart. Every command was answered within 0.6 seconds and the helper's log has no question slow or unanswered. Two copies of the small program asked alongside once a second, one from the main thread and one from the pool: 82 and 83 questions, the slowest 0.4 seconds.
- **The comparison above,** with every change in both builds.
- **An update over a running helper,** at 10:24, with the changed `install.sh`: the helper was running again within three seconds. macOS did not ask its three questions again at either update that morning: the firewall let the phone in as an application it knew, and Music answered the first look.

### Not known, and not done

- **A real Music that is silent, with the changes.** They were tried against the stand-in. Music cannot be made to stop answering on request, and holding it still by a signal, as on Dec 21, stops what is playing, and the listener was using it.
- **What makes Music stop for a minute,** and whether a look at Music that comes with a command has to do with it.
- **The picture of an earlier track under a new track's name,** the first thing in [the phone's list](../../PLAN.md#for-the-helper-from-the-phones-first-morning-with-it), was not looked into.
- **A state that keeps its track through one look that fails,** which that list asks for. Such a look now says `musicNotAnswering`, where it said nothing. The state is still without its track while that lasts, as was decided on Dec 21.
- **Hours.** The longest the changed helper has looked at a playing Music is the eight minutes of the comparison.
- **One run of the small program did harm.** From 10:04:44 it sent `pause` with every ninth question, to a Music that was paused when it began. The owner started Music from the phone meanwhile, and it was paused three times, at 10:07:29, 10:07:35 and 10:07:44. Those pauses in Music's log and in the phone's are that program's.

## Play Next and the keyboard, Dec 23

[`play-next-keyboard-2026-12-23.txt`](play-next-keyboard-2026-12-23.txt) is an extract of the Hi-Fi Mac's log for the 1.2 seconds in which the helper had Music in front to choose Play Next, at 19:36:38 that evening, with the owner typing in another program. Each key press is there with the process it was delivered to. Three went to Music, and the third was the Space bar, which paused it. Titles, track identifiers and picture addresses are left out. [The plan](../../PLAN.md#for-the-helper-from-the-night-of-dec-23) has the rest of that night, and [the protocol](../../PROTOCOL.md#play-next) what the helper does about the keyboard since.

## Not run

- **Any of it with the helper started by its launch agent.** On the Hi-Fi Mac it was started by hand.
- **Real sleep.** `held-still.sh` stops the helper and not the network under it.
- **A Music that is slow to open, with the change.** The change was tried on a Music held still by a signal, which is a stand-in for it.
- **A listener that fails,** which nothing here brings about.
- **`soak.sh` with Music playing,** when the helper asks Music a question a second, and for hours.
