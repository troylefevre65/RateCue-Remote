# RateCue Remote: development and test plan

The [specification](SPECIFICATION.md) says what the product must do, and the [protocol](PROTOCOL.md) what passes between its pieces. This page says what is known so far, the order of the work, how it is tested, what could go wrong, and what the owner still has to decide.

Written on Dec 21, 2026. Milestones M1 and M2 were run the same day, and M3 as far as one Mac can take it: the helper listens on the home network, encrypted, is found there, and pairs. On Dec 22 the helper was installed on the Hi-Fi Mac with its launch agent, and the phone with the Android app paired with it there, the first device other than the helper's own Mac to connect to one. The app's library, which is M6, was begun the same day at the owner's asking, and on the phone it has read its lists from that helper.

## What this rests on

One morning of trials on the development Mac: a MacBook Air playing through its own speakers, macOS 27.3, Music 1.7.3, RateCue 0.9.2, on Dec 21, 2026 between 9:19 and 9:23 AM. Everything was done with Music's scripting interface from a script, with macOS having allowed the script to control Music. No Accessibility access was used. Eight short plays were made.

**Music's scripting dictionary**, read from the file inside Music:

- It has `play`, `pause`, `playpause`, `stop`, `next track`, `back track`, `previous track`, `fast forward`, `rewind`, and the properties `player position`, `player state`, `sound volume`, `mute`, `shuffle enabled` and `song repeat`.
- Its `search` command searches a playlist of the library. Nothing in it searches the catalog or plays a catalog track by its identifier.
- `open location` is described as opening "an iTunes Store or audio stream URL".

**Apple's public search service** (`itunes.apple.com/search`), with no key and no account:

- Three searches, all answered. Each result had the track's and the album's identifiers, the track number, a `music.apple.com` link and whether the track can be streamed.

**Making Music play a result:**

- **An `https://` link does harm.** Handed one for a catalog track, Music took it for an audio stream, added it to the library as a stream named after the album's identifier, and stood paused on it. Once, and the entry was deleted afterwards.
- **A `music://` link alone plays nothing.** In 5 readings of 5, Music stayed stopped with no current track after the link.
- **Link, then stop, then play, plays the linked album from its first track.** 7 runs of 7, over 3 albums. In 5 the link named a track of the album and in 2 it was the link of the song's own page. In every one Music played the first track of the album, not the track named. Music reported that it was playing within a quarter of a second of the command in the 5 runs where that was timed.
- **Play does nothing while a track is playing.** With a track playing, a link and then play left that track playing. Stop and then play started the linked album. Once.
- **The wait after the link** was 6 seconds once, 3 seconds five times and 1 second once. All worked.
- **A chosen track was reached by skipping.** Play, then `next track` twice, 0.4 and 0.6 seconds apart, landed on the third track of an album. Once. Music gave the position as 0.0 before each skip.
- **A pause sent straight after play came too early.** Music had not started, and went on to play.
- **A catalog album's tracks cannot be addressed.** Asked for its current playlist while a catalog album was current, Music answered with an error, so there is no "play track 3 of" for it.
- **Music gave track number 0 for every catalog track,** and the class `URL track`. What plays has to be checked by title and album.

**RateCue during the trials:**

- Its session log has the line `Device matches the track format`, which it writes for a format Music's decoder confirmed, at 9:19:52 and 9:22:05 among others.
- Twice, in the second where the trial script paused Music, it logged `Holding current playback through transient Music observation failure`. Whether the script's own questions to Music caused that was not looked into.

### What M1 added

Later the same morning, 20 albums and 20 chosen tracks were played from search results with `remotectl`. [The M1 record](Trials/M1/README.md) has every run and count. In short:

- **Albums:** 17 of 20 played with play sent once. The other three had not finished loading their page, where play does nothing. With play sent again until Music starts, all 20 albums of the next run started.
- **Chosen tracks:** 20 of 20 reached the chosen track, checked by title. 19 played, and one stayed at position 0 for the 10 seconds allowed and played when tried again.
- **Skips:** 153 sent one at a time, each acted on, and no skipped track was heard: each was still at position 0 when Music left it.
- **RateCue** confirmed a format for all 36 that played, and its log showed nothing while Music was asked a question a second for 45 seconds.
- **The library and Music's volume** were the same after each run as before.
- **`mute` cannot be used.** Setting it puts Music's volume at 0, clearing it does not bring the volume back, and with its volume at 0 Music does not start.
- **Music can be left in a state it does not come out of:** "paused" with no current track, with every later play doing nothing. A library playlist of Apple Music's that reported 0 tracks led to it, and so did a link to a radio station. Playing a library track directly ended it.
- **The library plays directly:** a track, a search result and one of the listener's playlists, with no link and no skips.
- **When the album ended, Music stopped.**

**Not tried:**

- The Hi-Fi Mac, the DAC, and RateCue's switching while the helper skips.
- Whether anything is heard that Music's position does not show.
- A track that cannot be streamed, and an album whose order in Music differs from the search service's.
- Music's window closed, hidden or on another desktop.
- Verified links to a playlist and a station.
- Anything on a network. Every part of the protocol.

### What M4 added

The same day on the Hi-Fi Mac, between 11:35 AM and 12:35 PM: a Mac mini playing through a DAC, with RateCue 0.9.2 changing the device's format. The 20 chosen tracks of M1 were played three times over with `remotectl`, and two shorter runs were made besides. [The M4 record](Trials/M4/README.md) has every run and count, with the logs it was taken from and the tools that work its figures out. In short:

- **The sequence holds on the device.** 68 of 69 sequences reached the chosen track, checked by title and album. The one that did not was ended by a fault of the tool's own, since corrected.
- **Skips:** 486 sent one at a time, each acted on, and no skipped track was heard, by its position.
- **RateCue learns the format from the skips.** It sees each skip in Music's log and sets the device for the track skipped to, within 25 ms. In 30 of the 41 items that needed a change over the three runs of 20, the device was running in the track's format before the track's position moved.
- **In the other 11 the device changed as the track began.** RateCue then has the format from Music's decoder, which reports when the track starts. A change of sample rate leaves the device silent for 0.7 s, and a change of bit depth alone for 0.2 s. The track waits for the device, by its position: nothing is cut from it. Nine of the eleven were tracks of one or two skips.
- **A track's format is Music's choice at the time.** One track was 48 kHz / 24-bit in M1, in a lossy stream at 48 kHz in one run here, and 96 kHz / 24-bit in two. Another began in a lossy stream and went on to the lossless one 8.4 s in, and RateCue changed the device a second time, in the middle of the track.
- **Music can pause itself on the chosen track.** Twice in one run a request of Music's own failed, once with an error from Apple's store and once with a lost connection, and Music paused with the chosen track current at position 0. The sequence reported that the track did not sound. This is not the state Music does not come out of: the chosen track was current, and the choice after the two played.
- **The system's list of running applications can leave Music out** for one look while it plays. That ended one sequence with "Music is not running". A look that finds no Music is now checked against the process found before, by asking the kernel what that process is.
- **Another album can start** when play is sent before the link has taken. It played for 3.7 s twice in the first run. The sequence now stops it at once, before its position moves.
- **A chosen track takes half a second longer** than the same track took on the development Mac: 2.3 to 31.0 s from the first command to sound, with 6 of 57 over the target of 5 s and a second a skip.
- **The library and Music's volume** were the same after each run as before.

**Not tried:**

- What is heard. That is the owner's listening, which ends M4.
- A play through the helper on the Hi-Fi Mac, the helper installed there, and a paired remote.
- An album from its top across a change of format, and more than 20 seconds of a track.
- A whole session of listening with the helper asking Music once a second.
- Sending play again to a Music that has paused itself.

## Development plan

Each milestone ends when its last line is true. A milestone that finds its approach does not hold goes back to the owner, not on to the next.

### M0. Organize

The four documents, the layout and the decisions.

Ends when the owner has made the first three [decisions](#decisions-for-the-owner), which was on Dec 21, 2026, and the project has a repository.

### M1. Find out what Music will do

A command-line tool on the development Mac, `remotectl`, that talks to Music directly. No network, no helper process. It settles the unknowns the design hangs on, and writes down each result with its count.

- The play sequence as the specification wants it: one skip at a time, waiting for Music's track to change, checking title and album.
- Whether the first track is heard, and whether `mute` hides it.
- Library search, and playing a library track and a playlist directly.
- Playlist, artist and station links.
- Artwork: what Music gives for a catalog track.
- The effect on RateCue: its readings with the tool asking Music once a second, against without.
- One look for a route that plays a single track with no skips. Shortcuts' Music actions are the candidate. If none is found in a day, the skips stand.

Ends when 20 albums and 20 chosen tracks have been played from search results with the outcome of each recorded, and the owner has seen the record.

**Run on Dec 21, 2026.** [The record](Trials/M1/README.md) is written. Shortcuts was not tried: the skips left no need. The milestone ends when the owner has seen the record.

### M2. The helper, on one Mac

The helper proper: it reads Music and RateCue's status, searches, runs the play sequence, and answers the whole protocol to `remotectl` over a connection to its own Mac only.

Ends when every request and event in the protocol works from `remotectl` on the development Mac, and the check script passes.

**Run on Dec 21, 2026**, on the development Mac with Music 1.7.3 and RateCue 0.9.2.

- **Every request was sent to the real Music through the helper:** the state, each transport command, a search of the catalog for songs and for albums, an album's tracks, the playlists, a search of the library, a chosen catalog track, a library track, the current track's picture, and the volume, where 60 was refused and 100 accepted.
- **Every event was seen:** the state after a change, each stage of a play sequence, and the goodbye when the helper stopped.
- **80 tests pass.** 65 are from records. 15 run the helper over a real connection on the Mac with a stand-in for Music, among them the refusals: a wrong token, a request before `hello`, a connection that does not name the protocol, and one that looks like a web page.
- **The helper listened on 127.0.0.1 only,** and its file of port and token was readable by its own account alone.
- **At rest,** with one client connected and Music stopped, the release build used 0.04 s of processor in 30 s, about 0.1% of a core. Its memory was 19 MB by the footprint Activity Monitor shows and 30.7 MB resident, against a target of 30.
- **Two things the first live run showed, both changed:** the state lagged a pause by up to a second, so Music is now looked at again 0.4 s after each command; and the next track's format was given while Music was stopped, so it is now given only while Music plays.

Not tried in M2: the helper left running for hours, two real clients at once, Music quit or restarted under it, the Mac asleep and awake, and the checks for Music's volume at 0 and for the state it does not come out of against the real Music. Those two are tested against the stand-in only: bringing them about on purpose is what M1 did by accident. Two clients, Music quit and reopened, and a stand-in for sleep were tried later the same day: see [Hardening](#hardening-for-a-mac-with-nobody-at-it).

### M3. The network

Bonjour, the certificate, pairing, tokens, the list of handsets, and the launch agent with its install and uninstall scripts.

Ends when `remotectl` on the development Mac, paired, controls Music on the Hi-Fi Mac, and an unpaired one gets nothing.

**Built and run on Dec 21, 2026, on the development Mac alone.** The Hi-Fi Mac's part was begun the next day and is under it. The milestone is not ended.

- **The helper listened on every interface, port 47826, over TLS,** with a certificate of its own that it made with the system's `openssl` and keeps in files only its account can read. The system's `openssl` and `curl` both completed a handshake with it.
- **`remotectl` found it by Bonjour,** by the first 16 digits of its certificate's SHA-256.
- **Pairing by the typed code:** `remotectl` found the helper, paired, and showed the same check number as the Mac, 6 digits of 6.
- **Pairing by the link the QR code holds:** `remotectl` connected to the Mac's network address, accepted only the certificate the link named, and paired.
- **As a paired client, over the network address:** the state, a transport command and a search were answered. The four requests of the person at the Mac were refused.
- **Removed at the Mac, the client was refused** at its next connection.
- **105 tests pass.** 78 are from records, among them the pairing window, the list of handsets and which addresses are served. 27 run the helper over a real encrypted connection with a stand-in for Music, among them a pairing used twice, five wrong codes, the Mac's own token used from elsewhere, a client that expects another certificate, and a handset removed while connected.
- **Packaged:** `Packaging/build-helper.sh` makes the helper a small background app, and `Packaging/install.sh` writes its launch agent. The build was run. The install was run only with `--dry-run`.

**Installed on the Hi-Fi Mac on Dec 22, 2026,** by a session there, following [the installation guide](INSTALL.md) as written: version 0.2.0 from `main`, on macOS 27.3 with the firewall on, in an administrator's account, with Music open and stopped.

- **Built and installed without trouble.** `build-helper.sh` signed the app with RateCue's identity, which that Mac has. `install.sh` was run with `--dry-run` and then for real, and a second later the helper was listening on port 47826 with no handset paired. `launch.log` stayed empty. The check of step 1 was not run again: the tree was the one that passed its 135 tests on that Mac the day before.
- **macOS asked three times, on the screen, and each was allowed.** Nothing was silently refused, which [risk 7](#risks) had left open.
  - **The local network,** as the helper started, at 9:09:47. By 9:11 macOS had it down as allowed. A Bonjour browse on that Mac showed the helper with its port and its `id`. What another device sees is for the phone's side to say, in [M5](#m5-the-android-app-transport-and-format).
  - **Control of Music,** when the first client said hello, at 9:10:31, and not before: the helper looks at Music only while a client is connected. It was answered four seconds later. That client and the next were each told after three seconds that Music was not answering, as [the hardening change](#hardening-for-a-mac-with-nobody-at-it) has it. The look that was waiting when the answer came still ran out its ten seconds. The next client, at 9:10:56, was given Music's state.
  - **Incoming connections,** from the firewall, at the first connection to the Mac's network address, at 9:10:57, which was 70 seconds after the helper began to listen. It was answered in six seconds and the firewall then listed the helper as allowed. That connection came from the Mac itself, with `nc`, which reported the port open while the question was still on the screen.
- **macOS registered the launch agent as a background item,** under the helper's name. It ignored the agent's `AssociatedBundleIdentifiers`, because the signing identity has no team.
- **A phone paired, 57 seconds after `ratecue-remote-helper pair`,** from 9:12:22 to 9:13:19: the HTC One A9 of [M5](#m5-the-android-app-transport-and-format) with the Android app, which said hello as 0.1.0 in the same second and was listed as connected. It is the first device other than a helper's own Mac to connect to one. The helper's log does not say whether it paired by the QR code or by the typed code. The owner, who paired it, says it was the QR code: the phone's camera read the code the helper drew in the terminal. That is the QR code read by a camera, which this milestone had still to see.
- **The phone said hello seven times in the eleven minutes from the pairing,** to 9:24, leaving and coming back between.
- **Twice of those seven it was told that Music was not answering,** at 9:15:52 and 9:16:34: the helper's look at Music had taken more than three seconds. No look ran out its ten. Music was playing the first time and paused the second. Asked directly at 9:23, Music gave its state and the track's picture in 0.2 seconds each. What held the looks was found the same morning: [answers from Music were going missing in the helper](Trials/Hardening/README.md#with-a-phone-on-dec-22-answers-that-went-missing), and it has been changed.

Not done, and why the milestone is open:

- **`remotectl` on the development Mac, paired with the helper on the Hi-Fi Mac** and controlling Music there, which is how the milestone is worded. The paired remote so far is the phone.
- **A paired remote seen, from the Mac's side, to control Music.** The helper's log records who connects and not what they ask. Music took play, next, pause and back commands between 9:15 and 9:19, some of them in the 22 seconds from 9:16:09 in which the helper had no client: those were taps that had waited in the helper, as [the record of that morning](Trials/Hardening/README.md#with-a-phone-on-dec-22-answers-that-went-missing) has it. With the change the helper's log names a command it does not send. One it sends is still not written down.
- **A device that has not paired.** That one other than the helper's own Mac gets nothing was not tried.
- **A login, and removing.** The launch agent was started by the install. That it starts at the next login, and what `uninstall.sh` leaves, were not seen.

**Updated twice the same morning,** at 10:00 and 10:24, with the helper running. The first time `install.sh` failed with `Bootstrap failed: 5: Input/output error` and left no helper running: it had asked launchd to start the new helper while the old one was still ending. The agent was started by hand, and the script now waits. The second time it ran through. macOS did not ask its three questions again: the firewall let the phone in as an application it knew, and Music answered the first look.

### Hardening, for a Mac with nobody at it

Not a milestone of its own: what M2 left untried, taken up on Dec 21, 2026 on the development Mac, because the Hi-Fi Mac is to run the helper as an appliance. The helper was run for this Mac only, with Music 1.7.3. [The scripts and their record](Trials/Hardening/README.md) are in the repository, for the same to be run on the Hi-Fi Mac.

**Found by running it, and changed:**

- **Chosen 12 seconds after Music was opened, an album was reported as failed while Music went on to play it.** Music had started the album and then took more than ten seconds over its first answer about what was playing. A question Music leaves unanswered is now asked again, and the step is not given up until it has been asked once more. Once. It did not happen again when the album was chosen 6 seconds after opening.
- **As Music quit, the remote was told for a moment that Music was "not responding".** Music passes through "paused" with nothing loaded on its way out. The notice is now given only when Music has stayed there for three seconds.
- **A pause was once not passed on for more than a second.** Music had gone on reporting "playing" for longer than the 0.4 seconds the helper waited. The helper now looks a third time, one second after each command.
- **After 60 seconds held still, the helper would have dropped every connection as silent.** It now tells a gap in its own running from a client's silence, keeps the connections it had and pings each at once.

**Changed by reading it over, each with a test:**

- **No command waits more than 10 seconds for Music.** Left alone, AppleScript waits two minutes, and the helper answered nobody meanwhile.
- **A play sequence ends within 30 seconds and 2 more for each skip,** whatever Music does.
- **The helper cannot start Music by accident.** Each command first checks that Music is running, because an Apple Event to a Music that has just quit would open it. That check is a second look of the kind M4 found wrong on the Hi-Fi Mac, where the system's list of running applications left Music out while it played. So when the check says no and Music's process is alive by the kernel's word, the command is sent again, twice at most: the check comes before anything is sent, so nothing is done twice. In M4's third run on the Hi-Fi Mac the check was not wrong once.
- **One helper for an account, by a lock the system releases when the helper dies.** The file with its process number could not tell a dead helper from another program given the same number after a power cut, and the helper would then have refused to start.
- **A list of handsets that cannot be read is moved aside, not written over.**
- **A listener that fails under a running helper ends the helper,** so that what started it starts it again.
- **A client that sends more than 40 requests in two seconds is dropped.**
- **The first thing a client is told is no more than two seconds old.** With no client connected the helper does not look at Music, so its last look could be hours old.
- **The helper keeps its own log, and keeps it under two megabytes.**
- **The pairing's two minutes and a connection's silence are counted on a clock that runs while the Mac sleeps.**

**Seen working:**

- **Music quit:** the watching client was told Music was not running. Asked to play, the helper answered `musicNotRunning`, twice, and Music stayed closed.
- **Music opened again:** an album chosen 6 seconds later played, and the watching client saw it.
- **Two clients watching while a third chose an album:** both were told.
- **900 connections, each sending a command to a stopped Music:** none failed, and the helper's memory was 27, 26 and 23 MB after each 300, with 40 MB resident.
- **Held still for 60 seconds with a client connected:** the helper logged the gap, kept the client, and went on telling it of changes.
- **A second helper started beside the first was refused.**
- **Twenty minutes with a client connected throughout** and a state request over a new connection every ten seconds, Music stopped: none of the 120 requests failed. The helper's memory was 19 MB at every minute, as Activity Monitor counts it, and 34.1 to 34.4 MB resident. It held 27 open files throughout. It used 2.15 s of processor in the 20 minutes, 0.18% of a core.
- **117 tests pass,** 83 from records and 34 over a real encrypted connection.

**Run again on the Hi-Fi Mac** the same afternoon, with the helper of `main` built there and started by hand, and RateCue changing the device. [The record](Trials/Hardening/README.md#what-they-gave-on-the-hi-fi-mac) has each run.

- **The five scripts gave there what they gave on the development Mac,** `music-quit.sh` only at its second run. 900 connections: none failed, with the helper's memory at 31, 30 and 30 MB after each 300. Held still for 60 seconds: the gap was logged and the client kept. Twenty minutes with Music stopped: none of the 120 requests failed, with 27 open files throughout and 2.77 s of processor.
- **Found, and changed: a new client was not answered while Music did not answer.** Opened again after a week's running, Music answered nothing for 66 seconds. The client already watching was told `musicNotAnswering`. A new client was kept waiting for a fresh look at Music, and gave up after ten seconds with "The helper did not answer in time", twice. So the album chosen 6 seconds after Music opened was not played. Three minutes later Music was quit and opened again, answered in 2 seconds, and the album played. A client that says hello now waits three seconds at most. Then it is told that Music is not answering, and what Music says when it does answer follows as an event. Clients that wait together share one look at Music. Tried there against the real Music, held still by a signal for 28 seconds: three new clients were each answered in 3.2 seconds, and the one already watching was told how Music stood 0.3 seconds after it was let go. 135 tests pass, three of them new.
- **Changed with it: what a look for a new client finds is told to the others.** Before, a client already watching heard of it only when something else changed.
- **The helper's log now says when Music stops answering and when it answers again.** It said nothing of that minute.
- **A pause was not passed on for 3.5 seconds,** once in two runs, while Music was going from a lossy stream to the lossless one. The other time both clients were told within a second.

**With a phone, on Dec 22: taps that reached Music late.** In its first hour with the phone, on the Hi-Fi Mac, the helper told it twice that Music was not answering, took ten seconds over pictures, and once passed Music nine commands in under four seconds, 25 seconds and more after they were tapped and after the phone had gone. [The record](Trials/Hardening/README.md#with-a-phone-on-dec-22-answers-that-went-missing) has what was seen, the comparison and each change.

- **Found, and changed: the helper did not ask Music from the main thread,** though its code said so. It ended its start with `dispatchMain()`, which gives the main queue to whichever thread of the pool is free, and answers from Music went missing, one question at a time, each costing ten seconds. Music was answering: it went on playing, and answered another program on time. Built both ways and set side by side, looking at the same playing Music for eight minutes, the helper as it was left 13 looks unanswered and the one on the main thread none. The main thread now runs its own loop, and a call to Music from any other thread fails.
- **Found, and not the helper's: Music stops answering for about a minute.** For 67 seconds from 10:04:53 it answered nobody, the changed helper included, and then acted in one second on everything it had been sent. It is the minute of Dec 21 again, with Music long open this time. What sets it off is not known.
- **Changed, so that neither sends a tap late:** a command is sent to Music within five seconds of reaching the helper, or not at all. While Music is not answering it is sent nothing but the question about what is playing, and every request is answered `musicTimeout` at once. No more than one look at Music waits its turn, where every request was followed by a look of its own before the next request's turn.
- **Changed with it: a question the scripts leave unanswered is passed on as such.** One about the track was caught with the errors a Music with no track gives, so the remote saw the track go and come back.
- **The helper's log now names each question Music was slow over or left unanswered, and each command not sent.**
- **141 tests pass,** six of them new.
- **Not tried: a real Music that is silent, with the changes.** They met the stand-in. The listener was using Music, and holding it still stops what plays.

**On Dec 23: what stops Music answering for a minute.** The two stops since the helper asks from the main thread, at 16:53 on Dec 22 and at 08:02 on Dec 23, each began with the question for the picture. macOS's log on the Hi-Fi Mac has both, and was read for the two minutes around each.

- **Found: asked for the picture of a track it has only just begun, Music stops answering everyone for a minute.** On Dec 23 Music began to play a track at 08:02:48.7, by the system's audio log, with the phone connected. It wrote "no artwork yet" for the track at 08:02:46.676, as it made the track ready, and again at 08:02:48.886. The helper's question for `raw data of artwork 1 of current track` reached Music's main thread at 08:02:49.262, half a second into the track. That thread wrote its last line at 08:02:49.276 and its next at 08:03:51.864, 62.6 seconds later. Music's other threads went on writing, the player's among them. On Dec 22 Music went to another track between 16:53:40 and 16:53:42 and the picture was asked for within a second of 16:53:43. The thread that wrote most of Music's lines wrote nothing from 16:53:42.839 to 16:54:54.254, which is 71.4 seconds.
- **RateCue's questions went unanswered for that minute as well.** On Dec 23 its Apple events to Music were not taken up from 08:02:49 until 08:03:51, when Music took up all of them at once, with whoever had sent them gone. Those who had sent them had given up waiting. So RateCue could not see what Music played for a minute. The device ran through that minute without a stop, by the system's audio log. Whether anything was heard is not known.
- **It answers a question of [the phone's first morning](#for-the-helper-from-the-phones-first-morning-with-it):** asking Music for a picture does hold its other answers, when the track has just begun. A handset asks for a new track's picture the moment the state names it, and so at the one time Music cannot be asked.
- **The picture was slow to come that time.** At a change of track with nobody asking, at 08:08:55 the same morning, Music wrote "no artwork yet" and sent on what it was holding back for the picture 0.12 seconds later. At 08:02 it had written those words 2.6 seconds before the question came and again 0.4 seconds before, and had sent nothing on. It did so a tenth of a second after its main thread came back. So what Music was asked for was not there yet, and it is taken to have waited for it where nothing could bring it. macOS keeps those lines of Music's for hours and not for days, so there is one change to set beside the one stop. How long Music can need is not measured.
- **Changed: Music is asked for a picture only when the track is five seconds in,** and not within two seconds of its end. The helper looks at Music first, and asks for the picture when the track is the one named, far enough in and not ending. The script checks the track's identifier itself in the moment before it asks, so that a track begun since the look is not asked about.
- **Changed with it: a request that comes too soon is kept.** It has its turn again when the track is five seconds in, and is then answered with the picture. It is kept while the track goes on playing, and eight seconds at most. The app gives an answer 13. [The protocol](PROTOCOL.md#the-picture) has the rule.
- **The log now says why a picture was not given,** once for each track and reason, as the phone's first morning asked: Music has none for it, Music answered with an error and its number, the track is paused or about to end, or Music is on another track. The client is told "There is no picture for that." as before.
- **211 tests pass,** 13 of them new. Five are of the rule alone. Eight run the helper against the stand-in, whose Music now says how far in the track was each time it was asked for a picture: a track well under way, asked at once; a track just begun, asked once and not before it was far enough in; a track left while the request was kept, and Music not asked; a track paused at its start; one that stays at its start; one about to end; a request that would be kept too long; and a track with no picture.
- **Run against Music on the Hi-Fi Mac, with questions only,** from the built `remotectl direct picture`, which looks and asks as the helper does. Music was playing with its repeat at One, so the track that began was the same one again. At 1.5 seconds from its end Music was not asked. At 0.3 and at 2.8 seconds into the track it was not asked. At 7.2 and at 10.6 seconds it gave the picture, of 474,997 bytes, in 0.07 and 0.08 seconds. Music answered throughout.
- **Not shown by that:** that five seconds is enough for a track new from the stream. The track that began had played before, and Music had its picture. A new track at its start needs Music's repeat off, which is the listener's setting, or a skip.
- **Not known:** whether Music stops in the same way when asked five seconds in for a picture that is slower still to come. Five seconds is a margin and not a finding. Nor whether the wrong picture and the missing one of the phone's first morning come of the same earliness. They were not looked at again.
- **The changed helper is on the Hi-Fi Mac since Dec 23 at 09:04,** at the owner's word, built from `main` at the merge of pull request 29, by the steps for [updating](INSTALL.md#updating). The check script passed with its 211 tests, and the build is signed with the identity of the one it replaced, with the same requirement. Music was playing, and was sent nothing. The helper that ran stopped at 09:04:08 with the phone connected, the new one was listening a second later, and the phone said hello to it at 09:04:10. The certificate and the paired handset are the same, and macOS asked nothing. It still calls itself 0.2.0.
- **Asked through that helper at a track's start, with questions only,** as a handset asks. With the track 0.3 seconds in, at 09:10:43, the helper was asked for its picture. It kept the request and gave the picture 5.8 seconds later, with the track 6.3 seconds in. Asked half a minute into a track before that, it gave the picture in 0.6 seconds, with the hello and the state. Music answered throughout, and the helper's log has no question left unanswered since the install. Music's repeat was still at One, so this was again a track that had played before.
- **For the app: nothing has to change.** Its first asking for a new track is now answered some five seconds into the track, in the one answer. An album's other tracks have the album's picture at once, by the app's own rule.

**Not tried:**

- **Real sleep.** The helper was held still with a signal, which stops its clocks' owner and not the network under it. A lid closed for a night is still to be seen.
- **A listener that fails.** Nothing here made one fail, so the helper ending and being started again has not been seen.
- **The slow first answer, with the change.** It happened once, before the change, and not again after.
- **Music's volume at 0 and the state it does not come out of, against the real Music.**
- **Hours, and Music playing.** The longest run was 20 minutes, with Music stopped. While Music plays the helper asks it a question a second, and that has not been run for longer than a few seconds at a time since M1's 45.

### M4. The Hi-Fi

The helper on the Hi-Fi Mac with the DAC and RateCue switching. This is where the skips meet the device.

Ends when 20 chosen tracks have been played across changes of format with no wrong track left playing, and the owner has listened to it and said what was heard.

**Started on Dec 21, 2026, on the Hi-Fi Mac.** [The M4 record](Trials/M4/README.md) has it all. The owner has not yet listened and said what was heard, so the milestone is not ended.

- **20 of 20 chosen tracks played as chosen,** each for 20 seconds, through the DAC with RateCue changing the device. They are the 20 that M1 played. A first run played 19 of 20, and found the two faults below. A third, of the code with the hardening above, played 18 of 20.
- **No wrong track was left playing,** and the device ended in the track's format every time: 66 tracks over five runs, and 52 changes of the device's format.
- **486 skips, each acted on,** none sent twice and none heard by its position.
- **The skips are how RateCue learns the format in time.** It sees a skip in Music's log and prepares the device for the track skipped to. In 11 of the 15 items that needed a change in the second run, the device was running in the track's format 0.6 s or more before the track's position moved.
- **In the other 4 the device changed as the track began,** and was silent for 0.7 s at the track's very start. The track waits for it, by its position: nothing is cut. They were tracks of one or two skips. RateCue's log has no preparation on a skip for them: it wrote the format from the decoder's report, which comes when the track starts. Whether that is heard is for the listening test.
- **Fault: "Music is not running" while it ran.** The system's list of running applications left Music out for one look, which ended a sequence with the album's second track playing. A look that finds no Music is now checked against the process found before. The second run met two such looks and played on.
- **Fault: another album played for 3.7 seconds,** twice, while the sequence waited to hand the link over again. It is now stopped at once: 0.83 s after Music started it, in a test made to bring it about, with its position still at 0.
- **Music paused itself twice in the third run,** on the chosen track, when a request of its own failed: an HTTP 500 from Apple's store, and a lost connection a minute later. The sequence reported `noSound` and left nothing wrong playing. Whether it should send play once more before giving up is not decided.
- **Once the device changed in the middle of a track,** 8.4 s in, when Music went from a lossy stream to the lossless one. Neither is of the remote's making: Music chooses the stream, and RateCue follows it.
- **The hardening and the corrections ran together** in the third run. The hardening's own look for Music, made before every command, never missed it.
- **A chosen track takes half a second longer here** than the same track on the development Mac, and 3 of 19, 2 of 20 and 1 of 18 were over the target of 5 s and a second a skip.
- **131 tests pass,** 14 of them new: the two corrections, and the timeline of RateCue's status that the trial now records.

Not done:

- **The owner's listening,** which is what ends the milestone. The record says [what to listen for](Trials/M4/README.md#what-to-listen-for).
- **A play through the helper on the Hi-Fi Mac.** The trials talk to Music directly, with the same play sequence. The helper was started there once and answered the state, a search and an album.
- **What M3 still needs there** is in [M3](#m3-the-network). The helper was installed with its launch agent on Dec 22, and a phone paired with it.

### M5. The Android app: transport and format

Pairing, Now Playing, the transport controls, the format, the state of each piece.

Ends when the owner has used it in place of iTunes Remote for a week of listening.

Begun on Dec 21, 2026, on the owner's Windows PC, with Android Studio there. [Android/README.md](Android/README.md) says how the app is built and tried, and what it holds to.

- **The app is written,** in Kotlin on the platform's own views, for Android 6.0 and later: Now Playing, pairing and settings.
- **A stand-in for the helper was written with it,** because that PC has no Music and cannot run the helper. It speaks the protocol over TLS and pairs as the helper pairs, with a made-up Mac behind it. The app's tests read the examples in `Protocol/fixtures`, as the helper's do.
- **Seen working on emulators of Android 6 and Android 17, against the stand-in:** pairing by the link, by the typed code with the check number, and by the QR code, given to the Android 17 emulator's camera as a picture; a wrong code refused; the transport; every certainty level, lossy and Dolby Atmos; each notice in words; Music's volume set to 100% after the question; RateCue and Music away; the helper stopped, and found again in about two seconds; a handset removed.
- **Seen working on the phone,** an HTC One A9 with Android 7.0, through its USB cable against the stand-in: pairing by the link, Now Playing, the transport and a new position from the screen, the notices, Music not open. A first cable and a front port of the PC would not carry the phone: another cable in a port at the back did.
- **Seen working on the phone over Wi-Fi,** on Dec 22, against the stand-in: pairing by the QR code, read by the phone's own camera off the PC's screen, then Now Playing with the track, its format and the position moving. It was paired this way twice, the second time with the cable taken out.
- **The phone has met the real helper,** on Dec 22, on the Hi-Fi Mac. It found the helper by Bonjour, was paired with it by the owner, by the QR code the helper draws in a terminal, connected, and showed the Mac's own track with its picture and the device's format from RateCue, with Music paused. Android 7.0 has TLS 1.2 and no later, and the helper takes that.
- **It showed a track playing there,** after the owner tapped play on the phone: the track and its picture, the format with "Confirmed by Music's decoder", the next track's format marked as queued, the device's format, and the position in step with the clock.
- **Now Playing is arranged after Apple's Remote app for iOS,** at the owner's wish on first seeing it on the phone: the picture large with the position under it, the title and the artist in the middle, and plain marks for the transport. Nothing of Apple's is in it.
- **The format is in a small rounded place that opens at a tap,** at the owner's wish on seeing the app with the real helper: the picture was to have more of the screen and the format less. The place is between the two times under the position, and holds the format in its colour. A tap shows how sure RateCue is, the next track's format and the device's.
- **The tests** are counted under [M6](#m6-the-android-app-search-and-play), which added to them.

**Found by running it, and changed:**

- **On a five-inch screen the format was below the picture, off the screen.** The transport and the connection's line now keep their places, and the picture takes what room the track, the format and the notices leave.
- **Paused, the app showed RateCue's "Unknown source format",** which reads as a fault. RateCue has a format only while a track plays, and the app now says that.
- **The helper answers `musicTimeout` at 10 seconds, and the app gave up at 10 too.** It now waits 13, so that the helper's answer is the one shown.
- **On Android 17 the space at the sides of Now Playing was lost** to the room for the system's bars.
- **With the phone on its side the format was cut off.** Now Playing has a second arrangement for that: the picture and the position at the left, and the track, the format, the notices and the transport at the right.
- **On the phone itself, on its side, the back and next buttons were cut off,** which an emulator with a wider screen had hidden. The buttons have sizes of their own for that.
- **The phone's camera did not read the QR code** when it was held a little to one side of it, though its picture of the code was large and sharp. ZXing, which the app reads the code with, takes a wrong place for the fourth corner of a code seen at a slant. The app now reads such a code its own way, with ZXing's parts. Of 3200 frames drawn on the PC, square on and at seven slants, ZXing alone read 2237 and the app reads them all.
- **With the phone on its side the scanner's picture was taller than the screen,** and the phone had to be turned upright to pair. The scanner has a second arrangement for that.
- **The picture did not change with the track,** which the owner saw on the phone with the real helper. The helper had given the picture of an earlier track under the new track's name, as [the helper's part](#for-the-helper-from-the-phones-first-morning-with-it) has it. The app now asks for a new track's picture three times, knows a picture by what is in it, and does not show the picture last shown for another album. That track is then without a picture. Half an hour later the owner skipped a track, and three tracks one after another each had a picture of its own with the first asking: Music does not always fall behind.
- **The app took the picture away and asked again each time the state came without its track,** which with the real helper was for a quarter of a second, three times in one minute at worst. A track that is gone and back now has its picture back with it, and on one connection a track is asked about three times and no more.

Not done, and why the milestone is open:

- **The real helper in use.** The phone has paired with it and shown a track playing with its format. The owner tapped play there and the Mac played. Pause, next, back and a new position watched from the phone to the Mac, the notices, and the helper stopped and found again have met the stand-in only.
- **The typed code with the real helper.** The phone paired with it by the QR code, as the owner said afterwards. The typed code and its check number have met the stand-in only, on emulators.
- **The helper found again by Bonjour at a new address.** The phone has found it once, to pair.
- **The week of listening.**

**For the protocol, from writing its second client:**

- **The typed code's check number is short of what it guards.** It is six digits worked out from the first eight hex digits of the certificate's fingerprint, and Bonjour announces sixteen. Somebody on the home network who relays a typed code to the real helper could make a certificate with the same check number in little time. The QR code carries the whole fingerprint and is not open to this.
- **`otherRateSwitcher` names no program,** so a handset can only say that there is one.

#### For the helper, from the phone's first morning with it

Seen from the phone on Dec 22, between 9:30 and 9:50, in the app's own log of what it asked and what came. The times are the phone's. None of it can be looked into from the PC the app is built on, and each is for a session on the Hi-Fi Mac.

- **Music gives the picture of an earlier track under a new track's name.** For two tracks from different albums, each streamed from the catalog, `artwork` answered with the same 232,021 bytes, under two `ref`s, on every asking from 9:36:49 to 9:39:36. It is not the picture of the second track's album. The `ref` matched each time, so the helper's check of the track's identifier passed: it is `artwork 1 of current track` that had not caught up. For three other tracks in the same half hour the right picture came with the first asking. The app's rule keeps a known wrong picture off the screen and cannot supply the right one. A picture that goes with what plays would have to come from the helper, which for a catalog track could ask the catalog.
- **The state comes without its track when one look at Music fails,** and with it again a quarter of a second later: at 9:37:14.997, 9:37:28.056 and 9:37:38.546, and once more some minutes before. The connection stayed up. On the phone the track's names and its picture go and come back. A state that kept the track through one failed look, or said that Music was slow and no more, would not show as a fault.
- **An asking for the picture and a failed look at Music came together.** An `artwork` request sent at 9:37:17.97 was answered at 9:37:28.26, and one sent at 9:37:28.36 at 9:37:38.73: ten seconds each, where the others took 0.2 to 0.4. In both cases the state lost its track 0.2 seconds before the answer came. One sent at 9:40:10.5 had no answer in 13 seconds; the state lost its track 3.5 seconds after it was sent and had it back at 9:40:34.4. The track had changed twice within a second at 9:39:57. Whether asking Music for a picture holds its other answers, or both waited on the same thing, is not known, and neither is whether this has to do with the looks held at 9:15:52 and 9:16:34 in [M3](#m3-the-network). The phone asks for the picture as soon as it has a state with a track. It was asking three times for each track and again each time the track came back. It now asks three times in all.
- **The owner heard a stutter at the start of a track,** on the hi-fi, after tapping play on the phone. Before it the phone had shown a paused track at 176.4 kHz / 24-bit with the device set to that. The track the owner was hearing, two minutes in when the phone was next looked at, was at 96 kHz / 24-bit, confirmed, with the device at that. So the device had changed between the two, and a track that changes the device as it begins is the first thing [the M4 record says to listen for](Trials/M4/README.md#what-to-listen-for). Whether what was heard was that change is for RateCue's log on that Mac to say. The phone kept no log yet.
- **`artwork` had no picture for five tracks of eleven.** Seen later the same morning, from 10:26 to 10:41, after the owner found the picture missing on waking the phone. Five tracks were answered "There is no picture for that." on every asking, two to four askings each over 3 to 11 seconds: `track-3629`, `track-3647` and `track-3673`, each playing when the phone connected, and `track-3724` and `track-3748`, which began while it was connected. Five had the picture with the first asking, in 0.3 to 0.9 seconds: `track-3661`, `track-3688`, `track-3699`, `track-3736` and `track-3761`, and the last had it again when asked 75 seconds into the track. `track-3710` was given the 240,190 bytes of `track-3699` on three askings in 12 seconds, as in the first item here. Between 10:38 and 10:40 the tracks changed every 4 to 43 seconds, as when someone skips through a playlist. The helper says those words when `currentartwork` returns nothing, which it does when the track has no artworks and when anything in it fails, and also when the identifier differs or the data is not a picture. The phone cannot tell which it was. A line in the helper's log that said which, with the error's number, would. The app now keeps an album's picture across its tracks and asks again every 20 seconds while a track has none, so its log will say whether Music comes to have one later in the track. If it does not, the picture of such a track has to come from somewhere other than Music's scripting. The catalog has one for a catalog track, on Apple's image host, which the helper does not contact: the specification has it use the network for handsets and for the search service alone.
- **Since Dec 23, of the third item here:** asking Music for the picture of a track that has just begun does hold its other answers, for a minute, and the helper no longer asks that soon. [The hardening record](#hardening-for-a-mac-with-nobody-at-it) has it, under Dec 23. The helper's log now says why a picture was not given, as the item above asks. The wrong picture of the first item and the missing ones of the last were not looked at again.
- **Seen on Dec 24: a track put next from Apple Music has the cover of the album that was playing as it was put in.** At 12:23 the owner saw on the phone a picture that is not the playing track's, and after 13:06 another, for a track put next while the first played: by the owner's eyes it was the cover of the first one's own album. The owner's reading is that it goes with Play next, and the app's log bears it out. `artwork` answered for `track-4847` with the same 103,262 bytes at thirteen askings between 12:21 and 13:05. Play next was sent at 13:05:36 and accepted two seconds later, the track began at 13:06:25 as `track-5572`, and `artwork` answered for it with 78,281 bytes at three askings, bytes that are nowhere else in the app's logs kept that day. This item said at first that the picture was not one carried over, because the tracks played before had pictures of their own. That was wrong: it is carried from what played as the track was put in, which is another picture than the app was given for that track. The session on the Hi-Fi Mac read the rule at the Mac the same day, from three Play nexts, and looked at the picture Music gives for `track-4847` and at the catalog's own, which is the right one. Its comments on pull request 2 have that record. The app declines the picture it last showed for another album, and neither of these was that, so it showed them. It now writes in its log whether the state has a track from the catalog. It was mended on the helper's side the same day, with [decision 15](#decisions-for-the-owner) made for the cover of the playing track: [a cover that was another track's](#a-cover-that-was-another-tracks-and-where-the-helper-gets-covers-now) has it, and what the phone's log had afterwards. The first item here, of two tracks streamed from the catalog before the app had Play next, was not looked at again.

### M6. The Android app: search and play

Search of the catalog and the library, the album screen, playlists, the play sequence's progress.

Ends when the owner has had an evening of listening with no Remote Desktop.

Begun on Dec 22, 2026, before M5 has ended, at the owner's asking. Apple's Remote app for iOS has a way back from Now Playing to the library, where it has a search, Playlists, Artists and Albums, and it has Up Next. The owner wants the same here, with Apple Music's catalog searched, which Apple's app does not do. [Where this app stands beside Apple's Remote](#where-this-app-stands-beside-apples-remote) has what is here, what is not, and why.

- **The app has a library screen.** The mark at the top left of Now Playing leads to it, where Apple's app has "Back": the screens lie side by side, the library, an album, Now Playing. It has three lists. Apple Music is searched for songs or for albums. The library on the Mac is searched for songs, and while nothing is searched for it has [its own lists](#the-librarys-lists-in-the-app). The listener's own playlists are listed. A tap on a song plays it, and a tap on an album or a playlist opens it. Since later that day a song's line has a second choice, [Play next](#play-next). A playlist has a second button since that day too, [Shuffle](#shuffle-for-a-playlist). The helper on the Hi-Fi Mac has its half of both since 16:51 that day. Play next waits there for a permission the owner gives at that Mac.
- **An album has a screen:** its names, a button that plays it from its first track, and its tracks in order, numbered by disc where it has more than one. A tap on a track plays the album from that track. A track Apple Music does not stream is listed, dimmed, and is not to be tapped. The track Music has is marked. "More by this artist" searches Apple Music's albums for the artist's name: the protocol has no list of an artist's albums.
- **A playlist the helper counted no tracks in is listed, dimmed, and is not to be tapped.** The helper stops Music before it plays a choice, and would have nothing to start.
- **What becomes of a choice is said while it happens,** as the specification asks, in a bar at the foot of both screens and in a line at the top of Now Playing: "Opening the album…", "Starting…", "Skipping to track 2 of 3…", "Playing.", and a failure in the helper's own words. The bar otherwise names what plays, and a tap on it leads to Now Playing.
- **A search goes out when typing has paused for 400 ms, or at the keyboard's search key,** as the protocol asks. A search already answered is not sent again, and the answer to an earlier search is dropped. Told to wait, the app says for how long and searches again when the wait is over.
- **The app sends no choice by itself and none twice,** as the protocol asks of a handset since Dec 22. A `play` goes out at a tap. One that had no answer is said to have had none. What the app asks for again by itself are lists, which change nothing Music does: after a lost connection the ones a screen on show never got, and when Music is there again the one that was refused for want of it.
- **What the listener is choosing from is kept while the app runs,** so it is there after Now Playing, after the phone was turned, and after it slept. A pairing with another helper puts it away.
- **The stand-in has a catalog of five albums, a library of 25 tracks and five playlists, all made up.** It answers `search`, `album`, `playlists` and `play` with the helper's refusals in the helper's words, holds searches to the helper's twenty a minute, and runs a play sequence a stage at a time. Its console can make Music keep the album it had, take the search service away, tell every search to wait, and take the pictures away. For the library's lists it can make the library large, add a track to it, and answer as a helper built before the lists. For [Play next](#play-next) it puts a track after the one that plays, and can answer as a helper built before that request. For [Shuffle](#shuffle-for-a-playlist) it lines a playlist's tracks up in an order it makes up, and can answer as a helper built before that request too.
- **135 tests passed when this was written,** 26 of them over a real encrypted connection, and [there are more since](#the-librarys-lists-in-the-app). Nine of the 26 were new: a search of the catalog and of the library, an album listed and one of its tracks played with each stage said, a new choice in the place of one under way, what cannot be played, the playlists, a search over the limit, a search service that does not answer, and a Music that does not answer.

**Seen working on emulators of Android 17 and Android 6, against the stand-in,** on Dec 22:

- **The search,** for songs and for albums, and of the library with the same words. Words put in by `adb`, faster than a person types, cost one search each.
- **An album opened and its third track chosen:** each stage in the bar as it came, the list marking the track Music was on at each skip, and four seconds after "Playing." the bar naming what plays. The same from Now Playing, in its line at the top.
- **The bar tapped on an album:** Now Playing, with the album and the library put away behind it.
- **The playlists,** and one chosen 0.7 s after another: the first ended as replaced and only the second was spoken of. An empty playlist: "Music did not start playing."
- **A library song,** played directly.
- **An album with a track that is not streamed,** whose line does nothing, and its last track reached by seven skips. **An album of two discs,** numbered 1-1 to 2-4.
- **Music keeping the album it had:** "Music started another album than the one chosen.", with what Music was on, after the stand-in's second try.
- **The search told to wait 12 seconds:** said, and sent again by itself. **The search service away:** said, and the search sent again at the keyboard's key once it was back.
- **Music not open:** said for the library and for the playlists. Opened again, each was asked for again with no tap.
- **Music not answering,** as the helper says it since Dec 22: a search of the library and the playlists were each answered "Music is not answering. Nothing was sent to it.", with the playlists listed before left under the words, and a playlist tapped then was said in the bar to have been sent nowhere. When Music answered again, the list in front was asked for again with no tap.
- **The stand-in stopped:** the line at the top says the helper cannot be reached, what was found stays, and a new search says it is not connected. Started again, the app connected and sent the search.
- **The phone on its side,** where each screen has a second arrangement, **the keyboard on the screen,** which lies over the lower half and leaves the field and the first result in sight, and **both looks.** Each at the HTC One A9's 1080 by 1920.

**Seen on the phone, against the helper on the Hi-Fi Mac,** on Dec 22, a little after noon, with Music playing there. The build was put on the phone over USB, and the pairing was kept:

- **Now Playing has the mark for the library,** and showed the track playing with its format from RateCue.
- **Apple Music searched for an album's name:** songs, and then albums, each album with how many tracks it has.
- **An album of two discs opened:** its names, the two buttons, and its tracks numbered 1-1 onward with their lengths.
- **The library searched with the same words:** the helper answered that it has no such song, and the app said so with the words searched for.
- **The playlists:** listed, each with its count. Two of the first seven had 0 tracks.
- **Nothing was chosen.** A tap on a song, a track or a playlist plays on the Hi-Fi, and that is the owner's to make.

**Found by running it, and changed:**

- **Two of the owner's playlists had no tracks,** seen on the phone against the real helper. A tap on one would have sent the helper a choice with nothing in it. Such a playlist is now dimmed, says that it has no tracks to play, and is not to be tapped. Against the stand-in a tap on one sent nothing, and a playlist of two tracks played. [The helper's part](#for-the-helper-from-the-playlists-on-the-phone) is below.
- **With a keyboard attached, Android laid its mark for the focus over the whole library screen** after the Enter key. The screen holds the focus so that the field does not take it unasked, and is no longer drawn as focused.
- **"Music is not open on the Mac." stayed** over the playlists and the library's search after Music was opened again. A list that was refused for want of Music is now asked for again when the state says Music is there, and a tap on what says a list did not come asks again.
- **A search for albums that found none said Apple Music had nothing** for the words. It now says which was searched for, songs or albums.
- **The stand-in failed without a word** when a play sequence handed Music a shorter list than the one it had. Its tests now show its log when they fail.

Not done, and why the milestone is open:

- **A choice made from the phone, against the real helper:** a song, an album, one of its tracks, a playlist. It plays on the Hi-Fi, and so it is the owner's to make. The requests are the ones `remotectl` sent the real helper in M2.
- **A search of the library that finds something,** on the phone. The one made there found nothing, and said so.
- **The phone's own keyboard over the list, the phone on its side, and what fails,** with the library on the phone. Those were seen on emulators at its size.
- **Typing as a person types,** and how many searches of the twenty a minute an evening's searching costs.
- **TalkBack.** Each line of a list is spoken as one, with the playing track said to be playing, and nobody has listened.
- **The evening of listening.**

#### The library's lists in the app

Added on Dec 22, 2026, on the PC the app is built on, the day the helper had [its side](#for-m6-from-the-helper-the-librarys-lists): the app's use of `library` and `playlist`.

- **The Library list has the library's own lists while nothing is searched for:** Artists, Albums, Songs, Genres and Composers. Each opens a screen to the right, and a line of it opens the next. An artist or a composer has its albums or its songs, a genre its artists, albums or songs, and an album its songs, numbered. The helper narrows each by what was opened before it, so an artist opened from a genre has that genre's albums of the artist.
- **A playlist opens on its tracks.** A button plays it from its top, and a tap on a track plays it from there, as the helper has it. Until now a tap on a playlist played it.
- **An album of the library has no button.** A tap on one of its songs plays that song, and the screen says that what Music plays after it is Music's own order of the library, which may not be the album's.
- **What Music has no name for is named by the app,** as the protocol leaves it to the handset: "No artist" and "No album".
- **A list comes 100 lines at a time.** The next page is asked for when the listener is within 30 lines of the end of what has come. A page that tells of another list than the one on show, by its `revision` or by its count, has the list begun again from its top, twice running at most. A page that did not come is said, and a tap on the words asks again. `ListWatch`, in `core`, holds the rule and is tested with no Android.
- **A mark at the top right has the list read from Music again,** which is the request's `fresh`.
- **Now Playing comes over a list or an album** when the bar at the foot is tapped, and its way back leads to that screen as it was left. Until now the album and the library were put away on the way there, and a second choice from the same album began at the library again.
- **A helper built before the lists answers that it does not know the request,** and the app says in its own words that the helper is older than the app. A playlist is still played by its button there: the older helper plays one.
- **The stand-in lists as the helper does.** It has the helper's index, its order, its pages, its `revision`, what it keeps for a minute and what it answers while Music is not answering, written again in Kotlin from the protocol and from the helper's source. Its library has 25 tracks, with a compilation, an album artist that is not a track's artist, names that differ only in capitals, and a track with no artist and no album. Its console can make the library 745 tracks, add a track, and answer as a helper built before the lists. Since [the helper asks Music before it stops it](#for-the-helper-from-the-playlists-on-the-phone), so does the stand-in, in the helper's words.
- **156 tests passed when this was written,** 31 of them over a real encrypted connection, and [there are more since](#play-next). 16 are of the rule for a list that comes in pages. Five of the 31 are of the lists: the library by artist, album, genre and composer, a list in pages with the library read again between two of them, a playlist's tracks with the playlist played from one of them, the lists while Music does not answer, and a helper built before them. Each example message the helper added is read or written by the app's tests.

**Seen on emulators of Android 17 and Android 6, against the stand-in,** on Dec 22:

- **The five lists.** From Artists an artist, its album and the album's songs, with another artist's name under the one track that has one. From Genres a genre with its three lists, and an artist inside it. Composers. A compilation under "Various Artists", each track with its own artist. The artist and the album with no name, each last in its list.
- **A song chosen from an album of the library:** the bar said that it played, and its line was marked.
- **The bar tapped:** Now Playing over the album. Its way back, and the system's, led to the album as it was, and from there through the artist and the list to the library.
- **A playlist's tracks,** with one track in it twice. The second of the two chosen: the playlist played from there. The button: from its top. Both lines of that track are then marked as playing, since the mark goes by a track's title and album.
- **A playlist with no tracks** is dimmed among the playlists, and a tap on it opened nothing.
- **A library of 745 tracks:** the Songs list said 745 with its first page and ran to its last line, a page at a time as the list was flung through.
- **The library changed at the Mac:** the list stayed as the helper had read it, and the mark at the top right brought the new one.
- **A helper built before the lists:** the words, on a list and on a playlist, whose button still played it. With the present helper back, a tap on the words brought the tracks.
- **Music not answering:** a list read before was answered as it was last read. A playlist not read before said "Music is not answering. Nothing was sent to it.", and its tracks came with no tap when Music answered again.
- **The phone on its side, and the light look.**

**Seen on the phone, against the real helper,** later the same day, with the build put on the phone over USB. [The app's own account](Android/README.md#what-was-seen-working-and-what-was-not) has each:

- **The owner chose a song of Apple Music from the phone,** and the bar said each stage until it played. It is the first choice seen made from the phone against the real helper.
- **The five lists came with the counts the helper's own run had:** 20 artists, 23 albums, 28 songs, 8 genres and 15 composers. An artist, an album and a genre were opened, a list was read again by its mark, and Now Playing came over an album and led back to it. The taps were sent from the PC, to lines that open and to nothing that plays.
- **Music stopped being open on the Mac while the lists were read,** and was open and playing again three minutes later. [The helper's side is asked to look](#for-the-helper-from-the-lists-on-the-phone).
- **The owner opened a playlist,** at 13:59 by the phone's clock, and the screen was read from the PC with no tap: the playlist's name, "19 tracks", the button, and its tracks with their artists, albums and lengths, from the real helper. Its first track was playing, marked in the list and named in the bar. The app's log has that track from 13:59:12, about three seconds after the last touch on the screen, with its picture at the first asking. Whether it was begun by the button or by the track's own line was not seen.
- **The playlist was not seen to go on to its second track.** The track changed at 14:01:23, 2 min 11 s into one of 3 min 30 s. The owner had gone back to the library, and wrote in that minute of a tap on a found track that played it, where [Play next](#play-next) was looked for.

Not done:

- **A playlist going on from the track it was begun at,** on the phone, and one begun at a track other than its first.
- **A choice from the library's lists, on the phone.**
- **A library of a real length.** What a list of tens of thousands of lines is like to scroll is not known. A way to a letter of the alphabet would need a request the protocol does not have.
- **An album of the library played in its order.** [Decision 12](#decisions-for-the-owner) has it.
- **TalkBack** on these screens.

#### Where this app stands beside Apple's Remote

| In Apple's Remote | In this app | What more would need |
| --- | --- | --- |
| "Back" from Now Playing to the library | The mark at the top left of Now Playing | |
| A search of the library | The Library list, for songs | Albums and artists there: the protocol searches the library for songs |
| No search of Apple Music | The Apple Music list, for songs and albums | Artists: a new kind of search |
| Playlists | The listener's own, each opened on its tracks, and played from its top or from one of them. Shuffle on a playlist's screen, since Dec 22: the app asks the helper for it. The helper has the request since that day, and is on the Hi-Fi Mac with it since that evening | A playlist seen to go on from the track it was begun at, on the phone. Its tracks were read there on Dec 22, with its first track playing. For [Shuffle](#shuffle-for-a-playlist), a trial at the Hi-Fi Mac of what Music does with it |
| Albums | Albums of the catalog, found by a search, each with its tracks. The library's albums as a list, each with its songs | An album of the library played in its order: a trial at a Mac of what Music plays after one of an album's tracks |
| Artists | The library's artists as a list, each with its albums and its songs, and its genres and composers the same way. For the catalog, "More by this artist", which is a search of albums for the name | A catalog artist's albums: a new request |
| Up Next, and Play Next for a track | Play next on a song's line, since Dec 22: the app asks the helper for it. The helper has the request since that day, and is on the Hi-Fi Mac with it since that evening, without the permission it needs there yet. No Up Next | For Up Next, a way to read Music's queue, which its scripting does not have. [Play Next](#play-next) has what the owner asked for on Dec 22, what the app sends, the two trials at the Hi-Fi Mac, and the helper's half |

**What was read of Apple's software, and how.** Apple's Remote app itself was not read. It is on no machine these sessions reach, and an app from the App Store is encrypted for the account that got it, which this project does not undo. What was read is the other end of its conversation: iTunes for Windows, which answers Apple's Remote and which the owner installed on the PC on Dec 22. Its program file was read for the text in it, with the string tools of [REA](https://github.com/morluto/rea), and was never run. Nothing was decompiled, and the copy-protection libraries beside it were not opened. The file is `iTunes.exe`, version 12.13.12.3, 37,875,152 bytes, SHA-256 `2370b094ec723529907ae133b291fa4df97f6e95c13f4dd600b78283a1ed1d52`.

Seen in the file, with where:

- **The services it announces or looks for:** `_touch-able._tcp.`, `_touch-remote._tcp.`, `_dacp._tcp.`, `_daap._tcp.` and `_home-sharing._tcp.`, from byte 0x1A718F0, and an address for pairing, `http://%s:%d/pair?pairingcode=%s&servicename=%s`, at 0x1A73CF0.
- **The lists:** `/databases/%u/containers` and `/databases/%u/containers/%u/items`, `/databases/%u/groups`, `group-type=artists&meta=all` and `group-type=albums&meta=all`, from 0x1B0AF78.
- **The controls:** `ctrl-int`, `playpause`, `getproperty`, `setproperty`, `nextitem`, `previtem`, `playspec`, `playstatusupdate` and `nowplayingartwork`, from 0x1AFA5F0, and before them, from 0x1AF9950, the words `clear-first`, `sort`, `queuefilter`, `item-spec`, `container-spec`, `query` and `include-sort-headers`.
- **The queue:** `playqueue-contents` and `playqueue-edit`, at 0x1A9FF48.

Taken from those, and not seen at work: playlists are the containers, artists and albums are the groups, a search is a `query` on the library's own database, and Up Next is the two queue requests. Each request that was read names that database, its containers, its groups or its items, and none is a search of Apple Music's catalog. That fits what the owner found: Apple's Remote searches the library and no further. This is the protocol known in public as [DACP](https://en.wikipedia.org/wiki/Digital_Audio_Control_Protocol), which Apple has not published.

What this does not say: what Music on a Mac answers today. The file is iTunes for Windows. A [post on Apple's developer forum](https://developer.apple.com/forums/thread/841641) reports Music on macOS 26 answering `playqueue-edit` with "not found". That was read and not tried.

**What the app took from it** is the arrangement the owner described: the library to the left of Now Playing, three lists, and a bar that leads back. It speaks to the helper in this project's own protocol and to nothing else, and nothing of Apple's is in it.

**Routes to what is not here,** each for the owner and for a session on a Mac:

- **A catalog artist's albums.** Apple's public search service answers for artists, and gives an artist's albums by the artist's number, as recalled from its description and to be confirmed. That is a new kind for `search`, a request for an artist's albums, and no Music at all. It is the smallest of these.
- **A playlist's tracks.** Music's scripting has them. It needs a request that lists them, and a `play` that begins at one of them. The helper has both [since Dec 22](#for-m6-from-the-helper-the-librarys-lists).
- **The library by artist and by album.** The names can be read from the library's tracks. How long that takes on a large library is not known. Playing a library album in its order is not known either: Music's scripting has no album to play, and a playlist made for the purpose would be a change to the library, which the product never makes. Whether Music goes on through the album after one of its tracks is played directly is for a trial at a Mac, as M1 was for the catalog. The helper lists the library [since Dec 22](#for-m6-from-the-helper-the-librarys-lists), by reading it whole. The trial has not been made.
- **Up Next.** The scripting dictionary as M1 read it has no queue, and for a catalog album Music would not give its current playlist. Music's own Remote service has the queue, by the file read here. The helper using that service would be a second way into Music beside the scripting, which the specification rules out, over a protocol Apple has not published, with a pairing of its own, and with the report above against it. A handset using that service itself would go round the helper: no certificate kept at pairing, no token, no encryption and no format. Neither is proposed. What can be had without a queue is on the album's screen now: the track Music has is marked among the album's tracks. [Play Next](#play-next), which the owner asked for the same day, comes to the same queue.
- **Pictures in the lists.** They are on Apple's image host, which the helper does not contact, as the protocol's last section has it.
- **Apple Music's Home page.** The owner asked for it on Dec 22 with the library on the phone, where the Apple Music list is empty until something is searched for. Home is the listener's own: picks, mixes, what was played lately. Music's scripting has none of it. Apple gives it to a program through MusicKit and no other way: `MusicPersonalRecommendationsRequest`, on macOS 13 and later, by [Apple's description](https://developer.apple.com/documentation/musickit/musicpersonalrecommendationsrequest), or `/v1/me/recommendations` of [its web service](https://developer.apple.com/documentation/applemusicapi/get-all-recommendations) with two tokens. Both take a membership of Apple's developer program. The helper would be named there with MusicKit turned on, signed by that team, and given the listener's leave on the Mac. It would be the helper's third use of the network and the first that carries the listener's account, where the specification has it send no identifier and no account anywhere. Much of what Home holds is Apple's playlists and stations, which the helper does not play: [M1](Trials/M1/README.md#a-state-music-does-not-come-out-of) has a station, and a playlist of Apple Music's that reported 0 tracks, as what led to the state Music does not come out of. The albums in it would play as any album does. None of this was tried. The owner joined Apple's developer program the same day, and [Apple Music's Home](#apple-musics-home) has what was built for it since, and what the rest takes.
- **What is most played, in Home's place.** Apple has a public feed of the albums, songs and playlists most played in a country, with no key and no account. Tried from the PC on Dec 22, `https://rss.marketingtools.apple.com/api/v2/us/music/most-played/10/albums.json` answered with each album's name, its artist and its identifier, and the feeds of songs and of playlists answered too. It is the same for every listener, and so it is not Home. It would be one more host for the helper to contact, and one request that answers with results as `search` does, which the app's lists and the album's screen would take as they are.

The first three change the protocol, and so would either of the last two. Each is a [decision](#decisions-for-the-owner) before it is work. The owner made the second and the third on Dec 22, as far as the lists go.

**Beside the helper's change of Dec 22,** which [sends Music nothing late](Trials/Hardening/README.md#with-a-phone-on-dec-22-answers-that-went-missing): the app sends no tap again by itself, as the protocol now asks. It waits 13 seconds for an answer, which is longer than the five a command may wait for its turn and the ten Music is given. What the helper refuses while Music is not answering is shown in the helper's words, whether it is a list or a choice that was accepted first. The stand-in has those words since that day, and the app was seen against it, as above. A real Music that is silent has not been seen from the phone since the change.

#### Closer to Apple's Remote: what the helper would be asked for

The owner asked on Dec 24, 2026 what more would bring the app closer to Apple's Remote, and named pictures in the search results and Up Next. Given a list, the owner asked for it to be written down so that the helper can be made ready for it. The owner said with that that ratings are not wanted, that a star for a favourite track would be a gain, and that a check for updates belongs on the list. This part is that list. It is the PC session's, for the two sessions on the Macs.

What it says the helper would send or take is a proposal. The protocol and the specification are the Mac side's to write, and no name of a field or a request is given here. Nothing in this part is built, in the helper or in the app. What is recalled, and was not read or tried for this project, is said to be so.

**The owner said yes to three of these on Dec 24, 2026, at about 2 PM:** "yes to the star, pictures and update check". The owner had asked what else is on the list and was given the six things not built, each with what it would bring and what stood before it. So [decisions 19 and 20](#decisions-for-the-owner) are made, and the rest of decision 15. What follows is the PC session's reading of how far the yes goes.

- **The star:** on Now Playing, for the playing track, set and cleared by a tap. The owner was told that it would be the first thing the product changes in the library, and that it takes one trial at the Hi-Fi Mac. Ratings stay out.
- **Pictures in the lists:** a small cover on a search's results, on an album and on a playlist's tracks. For Apple Music's the helper may fetch them from Apple's image host, which it contacts since helper 0.3.1 for the cover of the playing track. For the library's the owner was told that a trial of how Music bears being asked for many comes first, and that still stands.
- **The check for updates:** Settings says whether a newer helper or a newer app is released. The owner was told that it installs nothing. Installing from a handset was not asked and is not answered.
- **Not answered, and waiting as before:** Up Next, Play later, and an album played in its order.

| Asked for | What the app would show | What it would ask of the helper | What stands before it |
| --- | --- | --- | --- |
| A star for a favourite track | A star on Now Playing, filled for a favourite, that a tap sets and clears | Whether the playing track is a favourite, in the state, and a request that sets it | The specification's rule that the library is not changed. One trial of what Music takes |
| Pictures in the lists | A small picture on each line: a search's results, the library's albums, a playlist's tracks | A name for a line's picture, and the picture by that name | [Decision 15](#decisions-for-the-owner), for Apple Music's pictures. For the library's, a trial of how Music bears being asked for many |
| A check for updates | In Settings, whether a newer helper is released, and a newer app | What the newest release is, which the helper would ask where the releases are published | The specification's "no update check in the first release", and one more use of the network. The repository is private until the first release |
| Up Next | The tracks that come after the playing one, opened from Now Playing | That list | A way to read it, which Music's scripting does not have. A trial |
| Play later | A second choice beside Play next | A request as the one for Play next is | One trial of Music's menu |
| Artists in a search of Apple Music | Artists among the results, each opened on its albums | Artists as a third kind of search, and a request for an artist's albums | Nothing. [Decision 14](#decisions-for-the-owner) has it after M6 |
| Albums and artists in a search of the library | The same, for the library | Albums and artists as kinds of a search of the library | Nothing |
| An album played in its order, and shuffled | Play and Shuffle at the top of an album of the library, and Shuffle on an album of the catalog | An album taken where a playlist is taken now | The trial of the way to play on from a track, which is built and off |
| A way to a letter in a long list | Letters down the edge of a list of the library | Where each letter begins in the list | Nothing |

**A star for a favourite track.**

- **In the app** it is a star on Now Playing, beside the title. It is filled when the playing track is a favourite. A tap asks the helper to set it or to clear it, and the star changes when the state says so, and not before. With a helper that says nothing of favourites the app shows no star.
- **From the helper, two things.** The state's track says whether it is a favourite, in a field that is absent when Music does not say. And a request sets it, on or off, for the track that plays. The request would name the track, by something the state gave and the handset hands back unchanged, so that a tap that arrives after Music has gone on to another track is refused and marks nothing. An older helper answers `badRequest`, as for every request it does not know.
- **How Music takes it is for the Mac side to find.** There are three routes, and the first is the least.
  - Music's scripting. A track had a property named `loved`, which later versions of Music name `favorited`, as recalled. Neither was read for this project. Whether it can be set, for a track of the library and for a catalog track that is not in the library, is one trial.
  - The menu of the selected row, as for Play Next. Read on the Hi-Fi Mac on Dec 22, for a catalog track shown by its link, [that menu](#play-next) had Favorite among its nine items. This route brings Music to the front and leaves its window on the track, which is much for a mark.
  - Apple's web service for Apple Music, which has a request for favourites in the listener's name, as recalled. It needs what [Home](#apple-musics-home) needs, and Apple is asked and not Music.
- **It changes the listener's library, and the account.** It would be the first thing the product changes there. The specification has "No track, playlist, rating or setting in the listener's library is added, removed or edited." That line is the Mac side's to change for this one thing, as the line on Music's window was changed for Play Next. The owner asked for the star on Dec 24.
- **What a favourite sets off in Music** is recalled and not confirmed. Music has a setting that adds a favourite song to the library, so a star on a catalog track may add the track. The account keeps a playlist of favourite songs. The mark goes to the listener's other devices. And Apple Music uses it in what it picks for the listener, Home among it. The installation guide would say which of these hold.
- **Left out:** ratings, which the owner does not want, Suggest Less, and a favourite album, artist or playlist. A star on a line of a list, for a track that is not playing, could come later by the same request.

**Pictures in the lists.**

- **In the app** a line has a small picture at its left: a result of a search, an album of the library, a track of a playlist. An album's screen has one at its top. The app asks for a picture when its line comes into view, keeps it on the phone under the name the helper gave, and asks for none twice. A line whose picture has not come, or that has none, shows a plain square.
- **From the helper:** on each result and each item, a name for its picture, as the state names the playing track's, and the picture by that name in a small size. 200 pixels across is enough for a line on any phone. One name for all the tracks of an album saves requests.
- **Apple Music's pictures are on Apple's image host.** The search service gives an address with each item, and the helper keeps it already: `artworkUrl100`, in `Catalog.swift`. It sends none of it on. The helper would fetch the picture and pass it to the handset, since a handset speaks to the helper and to nothing else. That is one more host for the helper to contact, which [decision 15](#decisions-for-the-owner) keeps for the owner. No account and no identifier would go to it. It would see which pictures are asked for, and those follow what was searched for.
- **The owner's word so far.** The owner named these pictures first on Dec 24, was asked that day whether the helper may contact that host, and answered by asking for this list. This part takes that as leave to get ready, and not as the answer to decision 15. That reading is the PC session's.
- **The library's pictures are in Music.** Asked for the picture of a track it had only just begun, Music stopped answering every program for a minute, twice, as [the hardening](#hardening-for-a-mac-with-nobody-at-it) has it. What Music does when asked for the picture of a track that is not playing, how long one takes, and whether Music goes on answering through a hundred of them, is not known. That is a trial at the Hi-Fi Mac, and until it is made these are not proposed. If it goes well: one picture at a time, none during a play sequence, and each kept by the helper for its album.
- **Home's items** have their pictures at Apple too, as the protocol's last section says. They wait on the same decision.

**A check for updates.**

- **What was asked.** The owner asked for it on Dec 24, and did not say for which of the two programs. This part takes it as both, the helper first. That reading is the PC session's.
- **The helper would make the check,** for both. The app speaks to the helper and to nothing else, and a handset may be kept where it reaches only the helper's port, as the installation guide advises.
- **In the app** it is in Settings, under the helper's version and commit, which are there since Dec 23: that the helper is the newest released, or which one is newer and from what day, with when that was last looked for, and a line that looks now. The same for the app, under its own version. It is nowhere else: nothing in the lists or on Now Playing reads as a fault because a release is out.
- **From the helper:** what the newest released helper is, by version, commit and day, what the newest released app is, and when it last looked, in an answer the app can ask for. And a request that has it look now, answered in words when the place could not be reached.
- **How the helper would look.** A released helper is a release of this repository whose tag begins `helper-` and ends in its commit, and a helper knows its own commit. So the check is what `install-release.sh` does first: find the newest such release, and compare. It would look once a day at most, and when a handset asks. It would send no identifier and no account. A switch at the Mac would turn it off, as Home has one.
- **What stands before it.** The specification has "No analytics and no update check in the first release", and three uses of the network with "It makes no other connection." Those lines are the Mac side's to change. And the repository is private until the first release: `install-release.sh` reads it with the GitHub command line signed in at the Mac. A helper that runs by itself and looks with that login is a thing to decide. Once the repository is public no login is needed.
- **No app is released yet.** The app is built on the PC and put on the phone over USB. A released app is a signed package with its checksum, under a tag of its own, and its signing key is the owner's and is never in the repository. That is the PC session's to prepare, for M7.
- **Installing is a second step, and a decision of its own.** A check that only tells leaves the owner to go to the Hi-Fi Mac, which has nobody at it, for `install-release.sh`. A request by which a handset has the helper install the release it found would save that. The helper would do what that script does, with its checks of the checksum, the signature and the notarization, and start again with its pairings kept. A handset could choose nothing but the newest release. It would still be the first time a handset has the Mac run new code, where the specification has "It cannot run a command". For the app, Android installs a package only with a yes on the phone's own screen, and only one signed as the app already there is. The package would have to come through the helper, or over USB as now.
- **Assumed until the owner says more:** the check tells, and installs nothing.

**Up Next.**

- **In the app** it is a list opened from Now Playing: the tracks that come after the playing one, in their order. It is shown and not changed. Taking a track out, or moving one, is not asked for here.
- **Music's scripting has no queue,** as M1 found. [Where this app stands beside Apple's Remote](#where-this-app-stands-beside-apples-remote) has Music's own Remote service, which is not proposed. Two routes are left.
  - **Music's window.** Music shows what it has lined up in a list of its window, Playing Next in [Apple's guide](https://support.apple.com/guide/music/queue-your-songs-musb1e6d1c76/mac), as recalled. The helper has the access to Music's window since Play Next. Whether that list can be read through it, whether it has to be opened first, and what a person at the Mac then sees, is not known: a trial at the Hi-Fi Mac. The specification's "Operating Music's window, but for one thing" would come to a second thing.
  - **What was chosen through the helper.** The helper knows what it had Music start: an album from one of its tracks, a playlist from its top, and each track put next. From that it can say what comes after the playing track, and Music is not asked. This is the helper's own account and not Music's queue. It is wrong after a change made at the Mac. For a playlist played shuffled it has no order, and would say so.
- **One line may cost less.** The state has the format of the next item, from RateCue. If RateCue's status named that item, Now Playing could name the next track with nothing asked of Music. Whether RateCue knows the name is not known here, and this product does not change RateCue.

**Play later.**

- **In the app** it is a third choice on a song's line, with Play next and Play now, and the bar at the foot says what became of it as it does for Play next.
- **From the helper:** a request of its own, with the references, the answers and the waits of the one for Play next, done by the same menu.
- **What was seen of that menu,** on the Hi-Fi Mac on Dec 22: it had nine items and none for the end of the queue. After one track was put next, a third reading had a tenth item, Add to Queue, after Play Next. So Music may offer it only once something is lined up, and under that name. Whether it puts the track last, and whether it is offered while an album plays, is one trial.

**Artists in a search of Apple Music.**

- **In the app** artists come among the results, after songs and albums. An artist opens on its albums, and each album opens as an album does now. "More by this artist" would lead there, where it now searches the albums for the name.
- **From the helper:** artists as a third kind of search of the catalog, each with a reference, and a request that gives an artist's albums as a search for albums gives them. Apple's public search service answers for artists and gives an artist's albums by the artist's number, as recalled and to be confirmed. Music is not asked.

**Albums and artists in a search of the library.**

- **In the app** the results come in three groups, songs, albums and artists, as Apple's Remote has them.
- **From the helper:** albums and artists as kinds of a search of the library, answered from the index it holds, with the items and the references a list of the library gives. The app's screens open those already. Whether one request gives all three kinds is the Mac side's to choose.

**An album played in its order, and shuffled.**

- **In the app** an album of the library has Play and Shuffle at its top, as a playlist has, and an album of the catalog has Shuffle.
- **From the helper:** a choice of an album of the library, which is answered `badRequest` now, and an album taken by the request that plays a playlist shuffled.
- **It waits on a trial.** [Decision 12](#decisions-for-the-owner) has an album of the library as not offered. The way to play on from a track, [built and off since Dec 23](#for-the-helper-from-the-night-of-dec-23), is what would carry it, once it has been tried against Music. For an album of the catalog played shuffled, the helper turns Music's shuffle off before every choice today. What Music does with an album begun and shuffle then turned on is for that trial too.

**A way to a letter in a long list.**

- **In the app** a list of the library has letters down its right edge. A tap on one goes to the first item under it, and asks for that page.
- **From the helper:** for a list, where each letter begins, as a count of the items before it, sent with the first page or when asked. The helper's order goes by Music's sort words and passes over a leading "The", so a handset cannot work the places out from the titles it has. Items that begin with no letter would stand under one mark.
- **Without it** the app can put a letter above the items it has loaded, and can go to none it has not.

**What the app does by itself.** These need nothing new from the helper. They are the PC session's to build, at the owner's word. All four are built since Dec 24, 2026, and were seen on the emulator of Android 6 against the stand-in, in both looks and with the phone on its side. [The app's page](Android/README.md#how-it-looks) has each as it is. The phone has them since 12:15 on Dec 24, 2026, put there at the owner's word, and has not been looked at with them.

- **Marks for shuffle and repeat on Now Playing.** The state has both, and the helper takes a request for each, which no handset sends yet. The app would be the first, so each would be seen from a phone for the first time. What Music does when shuffle is turned on while an album or a single track plays is not known. The protocol's line under "Not in version 0", on a mark for repeat, would then be out of date. **Built on Dec 24.** On the emulator a tap on each mark sent its request, the stand-in changed its Music, and the mark followed the state: shuffle on and off, and repeat from off to everything, to the one track, and off. The app's scripted run passed with them, 13 checks of 13. Against the real helper they wait for the owner's word, as each changes what Music does at the Hi-Fi.
- **The bar at the foot** with the playing track's picture, its title, play and pause, and next. **Built on Dec 24.** On the emulator the stand-in logged a pause, a next and a play from the bar's marks. With the phone on its side the bar is narrow and has no mark for next.
- **Now Playing:** a backdrop tinted from the picture, a swipe on the picture for the next track and the one before, and the time gone beside the time left. **Built on Dec 24.** The colour is worked out in the app's core, with tests that it keeps the dim words readable in both looks. On the emulator a sweep to the left sent next and one to the right sent previous, and a slow drag and a move downward sent nothing. The two times are under the ends of the position's line, and the format is under them between the two new marks.
- **The lists along the foot,** as tabs, in place of the chooser at the top. **Built on Dec 24** for the phone held upright. On its side the library keeps the three at the left. An album, a playlist and the library's deeper lists have no tabs: the way back leads to them.

**Left out, and why.**

- **A volume slider.** Music stays at 100, and the helper takes no other volume unless its own setting allows the slider.
- **Choosing an AirPlay output.** The protocol leaves it out of version 0.
- **Ratings.** The owner does not want them.
- **Changing the queue, and adding to a playlist.** Neither was asked for.

**An order, as the PC session would take it.**

1. **The star.** It was asked for by name. It is small in the protocol, and takes one trial and one line of the specification.
2. **Pictures for Apple Music's results.** They were named first. The helper has the addresses, and only decision 15 stands before them.
3. **The check for updates,** as far as telling goes. It was asked for by name, and takes no Music and no trial. It waits on the specification's lines and on how the releases are read.
4. **Artists in a search of Apple Music, albums and artists in a search of the library, and the letters.** No trial, and no Music.
5. **Play later.** One trial.
6. **Up Next.** A trial before anything is designed.
7. **An album in its order.** It waits on the trial of the way built on Dec 23.

**The app's half** of each is written when the protocol has it, against the stand-in, which acts it out first, as it was for Play next, for Shuffle and for Home. An answer to any of this goes in the pull request this part came with.

**The helper's half, begun the same day** by the development Mac's session, with the three that take no Music, no trial and no decision. [The protocol](PROTOCOL.md#artists-and-a-search-of-the-library) has each.

- **Artists in a search of Apple Music.** `search` takes the kind `artists`, and a new request, `artist`, lists an artist's albums, each as a search for albums gives one. Apple's public search service was asked that day and answers as recalled: `entity=musicArtist` for artists, and a lookup of the artist's number with `entity=album` for the albums, with no key and no account.
- **Albums and artists in a search of the library.** `search` of the library takes `albums` and `artists`, answered from the index, with what the list of that kind gives. One request gives one kind, as for the catalog.
- **A way to a letter.** A list's first page has `letters`: where each letter begins in the whole list, by the words the list is in order by, and `#` for what begins with no letter.
- **Checked:** the helper's 301 tests, eight of them new, two on answers of the search service kept as they came. A build of the helper was run on the development Mac in a folder of its own and asked each through `remotectl`: three artists found in Apple Music, 184 albums listed for one of them, albums and artists found in that Mac's library, and the letters of its three lists. Nothing was played, and no title of the library was kept.
- **Not seen:** any of it from a handset. The app's half is to come, with the example requests, which are the app's to write: `Protocol/fixtures/replies.json` has the four example answers.
- **Found out for the star, and nothing built.** Music's scripting dictionary on macOS 27.3.1 gives a track `favorited`, a boolean, with `disliked`, `album favorited` and `album disliked`, and none is marked read only. There is no `loved` by that name. `favorited` of a track of the library was read at once, with nothing played. Setting it was not tried: that changes the owner's library, and waits for the owner's word.
- **Waiting, with nothing built:** Play later, Up Next and an album in its order, on trials at the Hi-Fi Mac. The owner said yes that afternoon to the star, to pictures in the lists and to the check for updates.
- **Pictures for Apple Music's results, built the same afternoon,** after the owner's yes. A song and an album of the catalog have `artwork`, the name of their cover, one for an album and for each of its tracks, and `artwork` gives the cover by that name, from Apple's image host, as it gives the playing track's since helper 0.3.1. [The protocol](PROTOCOL.md#the-picture) has it.
  - **Checked:** the helper's 310 tests, three of them new over a connection. And a build run at the development Mac in a folder of its own, with nothing played: three songs and three albums found, each naming its cover; one album's cover fetched at 200 pixels, 16 KB, and at 600; a cover asked for by its name before any search, which had the album looked up first; an album that is not there, refused; and an album's list of five tracks with the one name.
  - **Not built:** pictures for the library's lists and for a playlist's tracks, which are Music's and wait for the trial of asking Music for many. Pictures for the lines of Home, whose addresses come from MusicKit in another form.
  - **Not seen:** any of it from a handset. The app's half is the PC's.
- **The star, the helper's half, built the same afternoon.** The state's track has `favorite`, Music's `favorited`, read in the look that reads the title. The request `favorite` sets it or takes it off for the track that plays, named by the `artwork` the state gave, so that a tap that arrives after Music has gone on marks nothing. It is not sent into an alert of Music's. `remotectl favorite <on|off>` sends it. [The protocol](PROTOCOL.md#the-star) has it, and the specification's rule on the library now gives way for this one thing.
  - **Checked:** the helper's 314 tests, four of them new, one over a connection. And a build run at the development Mac in a folder of its own, which played two tracks for a few seconds each and changed nothing: for a track of the catalog the state said `favorite` false, and for a track of the library true, each as Music itself answered.
  - **The first mark, at the owner's word,** at 3:02 PM at the development Mac, through that build. The owner was asked for a track and gave the word without one, so the session took a track of the library that was a favourite already, to leave it as found. With it playing, `remotectl favorite off` was answered in 0.9 s, the connecting and the look at the state counted in. Music itself said at once that the mark was gone, and the state said so 1.5 s later. `favorite on` brought it back the same way in 0.8 s. The track played on. The library had 31 tracks, 27 of them favourites, and 13 playlists before, and the same after.
  - **Not seen:** a mark for a track of the catalog that is not in the library, and whether Music then adds the track. A track that was not a favourite to begin with. The mark on another device of the account. The refusals against a real Music.
  - **Seen by the way, and not followed:** the first song of the development Mac's library, chosen for the read, did not start within the helper's time and was answered `playFailed`, "Music did not start playing." It is an item Music holds from the account and not as a file. Another such item started at once.
  - **Not seen:** any of it from a handset. The app's half is the PC's.
- **Where the star goes in the app, by the owner's word of that afternoon,** at about 2:40 PM: "to save real estate, can we get that when you tap the album art it removes the controls and gives accessory functions?" So the star is not beside the title, as proposed above. A tap on the artwork of Now Playing takes the controls away and shows the accessory functions in their place, the star among them. It is the app's to lay out, and the helper adds nothing for it: the star's two halves are the state's field and the one request. Which other functions go there, and what brings the controls back, is not said.
- **Still to build of the three:** the check for updates.

**The app's half of those three, the same day,** by the PC session, against the stand-in, which answers each as the helper does. [The app's page](Android/README.md#the-library) has each as it is.

- **Artists in a search of Apple Music.** A third kind to choose, beside songs and albums. An artist opens on its albums by `artist`, and "More by this artist" searches the artists for the name. A helper that refuses the kind with `badRequest` is said to be older, in plain words, and is not asked again until the app connects anew.
- **The library searched in groups.** Three requests for one typing, one for each kind, and what they find under Artists, Albums and Songs. What a helper built before that day refuses of the three is left out, with nothing said.
- **Letters down a list's edge.** The app keeps a part of the list wherever it is, and no longer only from its top: the page at a letter's `offset` is asked for and shown, and the pages before it come as the list is drawn back. A page that does not fit what was asked for, or that tells of another reading of the library, has the list begun again from its top.
- **The example requests** are in `Protocol/fixtures/requests.json`: `searchCatalogArtists`, `artist`, `searchLibraryAlbums` and `searchLibraryArtists`, with the ids 35 to 38. The helper's test that reads every example request was not run at the PC.
- **Checked:** the app's 224 tests, 13 of them new, and the lint. On the emulator of Android 6 each was seen against the stand-in, and against the stand-in acting as a helper built before that day. The script that tries the app has a check for artists, which plays nothing, and passed 14 checks of 14.
- **Not seen:** any of it on a phone, or against the real helper. The phone has the build since 12:15 on Dec 24, 2026, put there at the owner's word over USB with nothing tapped.
- **Seen since, at 12:20 that day:** artists in a search of Apple Music, and an artist opened on its albums, on the phone against helper 0.3.0 on the Hi-Fi Mac, by the script's three checks that play nothing, at the owner's word. Five artists came within 2 s and the first opened on 26 albums. The library's search in groups and the letters are still to be seen there.

#### For M6, from the helper: the library's lists

Added on Dec 22, 2026, in a session on the Hi-Fi Mac, at the owner's asking: the helper's side of two of the routes above, a playlist's tracks and the library by artist and by album. [The protocol](PROTOCOL.md#the-library) has the two requests, `library` and `playlist`, and what plays from them. The app uses them [since the same day](#the-librarys-lists-in-the-app), and its stand-in answers them as this helper does.

- **Music gives a whole column of the library in one answer.** Asked for the title of every track, it answers once, and so for the artist, the album and each of the other things the lists need: 16 questions and a count for the whole library, whatever its size. Each question took about 17 ms on the Hi-Fi Mac. Asked track by track, as a first probe did for three of the columns, the same took half a second for 28 tracks.
- **So the helper holds an index,** read in that one go, and lists from memory. What was read answers for a minute. It also answers while Music is not answering and while a play sequence holds Music, however old it is.
- **Run against the real Music, reading only,** through a second copy of the helper that only that Mac could reach. The library there has 28 tracks: 20 artists, 23 albums, 8 genres, 15 composers. One artist and one album have no name. The artists' tracks added up to the 28 and so did the albums', each artist, album, genre and composer held the tracks and albums it counted when opened, and three pages of the songs were every song once. The first list took 0.4 s with the reading of Music in it, and those after it 0.03 s or less. Each of the listener's 12 playlists listed as many tracks as `playlists` counts for it, 129 for the longest, whose second page came from memory in 0.03 s. Over 130 requests, and no line in that helper's log of a slow or unanswered question.
- **`playlists` itself still asks Music each time,** playlist by playlist, and took 1.5 s for the 12.
- **The helper's 160 tests pass,** 19 of them new. They cover the index, the two requests, and a playlist played from one of its tracks, against the stand-in for Music.

Not tried, because it plays, and the owner was listening:

- **A playlist played from one of its tracks, against Music.** The command is Music's own `play`, given a track of the playlist. That the playlist then goes on from there is how Music's scripting is described, and has not been seen.
- **What Music plays after a track chosen from the library's lists.** On the Hi-Fi Mac the library as Music lists it is not album by album: one track of the 28 does not follow its album's others, and one comes before an earlier track of its album.

Not tried for want of one: a large library. The 16 questions are the same for any size, and what Music takes to answer each for tens of thousands of tracks is not known. A column of 50,000 names takes the helper 0.2 s to read out of the answer.

#### For the helper, from the playlists on the phone

Seen on Dec 22 from the phone, and read in the helper's source. Neither can be tried from the PC the app is built on, and each is for a session on a Mac.

- **A playlist with no tracks is stopped for.** For a playlist the helper stops Music and then tells it to play the playlist. With no tracks in it, what was playing is gone and nothing starts. [M1](Trials/M1/README.md#a-state-music-does-not-come-out-of) has a playlist that reported 0 tracks as one of the two things that led to the state Music does not come out of. That one was a playlist of Apple Music's, and whether one of the listener's own with no tracks does the same was not tried. The app no longer offers such a playlist, by the count the helper gave. A refusal in the helper before the stop would hold for every client, `remotectl choose-playlist` among them.
- **The list has Music's smart playlists in it.** The helper lists every user playlist whose special kind is none, and the ones Music makes by rule are among those. On the owner's library the two with no tracks have names Music gives to playlists it makes by rule, which is taken from the names and was not looked at in Music. Whether such playlists belong in the list is for the owner.

**The first was changed in the helper the same day,** in a session on the Hi-Fi Mac, at the owner's asking. Before it stops Music for a choice from the library, the helper asks Music how many tracks there are to play. A playlist with none is answered `playFailed`, "That playlist has no tracks to play." A track or a playlist that Music no longer has was stopped for in the same way, and is now answered before the stop, in the words the helper had for it. Music is sent no command in either case, and what was playing goes on. [The protocol](PROTOCOL.md#the-library) has the rule.

- **The question was put to the real Music, reading only,** with `remotectl direct look`. Each of the 12 playlists was counted as `playlists` lists it, four of them with no tracks. A track of a playlist and a track of the library were found. A made-up track, a made-up playlist, and a made-up track of a real playlist were each answered with Music's "Can't get", which is what the helper takes for gone. Each answer came in 0.2 s from a new process, with the compiling of the script in it. Music was playing before and after.
- **The helper's 164 tests pass,** four of them new: an empty playlist chosen with an album playing, alone and over a connection; a track, a playlist and a playlist's track that are gone; and a question that fails. With the question taken out of the sequence, nine tests fail.
- **Installed on the Hi-Fi Mac the same day, and tried there with Music playing,** at the owner's word. The helper there is now the build with the library's lists and with this change, and the phone's pairing was kept. One of the four playlists with no tracks was chosen with `remotectl choose-playlist`. The helper answered in half a second: `playFailed`, "That playlist has no tracks to play." Music went on with the track it had. Asked itself a quarter of a minute later, its position was where unbroken play from that track's start put it, and moving. The helper's log had no slow or unanswered question.
- **Once, the question for the playlists had no reply that could be read,** in the second a new track began, and before anything was chosen. Asked again ten seconds later it was answered. What came back the first time was not kept.
- **Not tried: a track or a playlist that has left the library, chosen at the real helper.** That takes something removed from the library, which is the owner's to do. What Music does when told to play a playlist with no tracks is still not known, and the helper no longer tells it to.
- **The second is as it was.** The list still has the playlists Music makes by rule.

#### For the helper, from the lists on the phone

Seen on Dec 22 from the phone, with the build that has the library's lists, against the helper on the Hi-Fi Mac. None of it can be looked into from the PC the app is built on.

- **Music stopped being open while lists were read.** The phone had asked for the library's lists for three minutes: about a dozen `library` requests, one of them with `fresh`, each for a first page. The app's log has the state without Music at 13:48:20 by the phone's clock. In the minute before it the list of albums had been read again with `fresh`, and the list of songs asked for. A `playlists` request at 13:48:41 was refused with `musicNotRunning`. The state had Music open with nothing playing at 13:51:08, and a track playing by 13:51:33. The phone sent no `play` and no `transport` in that time, and nobody at the PC knows who closed Music or opened it. To look for on the Mac: the helper's log from 13:45 to 13:52, and a crash report of Music's for that time. If Music closed by itself there, the reading of the library while a track of Apple Music plays is the first thing to try again.
- **A genre came under a name of Music's own making:** `MZGenre.Music.SingerSongwriter`, one of the eight. The app lists it as it came. Whether Music's window shows that name is not known here.
- **Four tracks in a row had no picture after Music was opened again.** For `track-5875`, which was playing by 13:51:33, `artwork` was refused with "There is no picture for that." ten times in its first two minutes. The next three the app's log has were refused in the same words: `track-5891`, twice in the four seconds the phone had it before the track changed, `track-5906`, five times in 51 seconds, and `track-5918`, three times in 11. Then `track-5929` had its picture with the first asking, in 0.6 s, and so had `track-870`, the first track of one of the listener's playlists, in 0.8 s. The phone was not connected from 13:56:18 to 13:57:12, and what played then is not in its log. Whether Music had a picture for any of the four is not known here, nor whether a Music that was just opened has none for its first tracks.

#### Play Next

Asked for by the owner on Dec 22, 2026, with the library on the phone. A tap on a found track plays it at once. The owner wants a second choice that puts the track after the one that is playing, with the list Music was on going on after it. Later that day, with the build that has the library's lists on the phone, the owner looked for the choice on a found track and wrote that the tap just plays it.

**The app's half is written since then, and the helper's after it, the same day.** The app offers Play next on a song's line and sends the helper a request for it. The helper that was on the Hi-Fi Mac until that evening did not know the request, answered so, and sent Music nothing, and the app said "The helper on the Mac does not have Play next yet. Nothing was changed." Two trials there, set out below, chose the helper's route, which is the second of the three. The helper with its half is installed there since 16:51 that day. What is left is to give it its permission on that Mac, which is the owner's to do, and to run its own code against Music.

It is [Up Next](#where-this-app-stands-beside-apples-remote) by another name: the place a track would be put is Music's queue, and Music's scripting has none. Read on Dec 22, and none of it tried:

- **Music's scripting has no command for it.** M1 found no queue in the dictionary. A [thread of 2015](https://www.macscripter.net/t/up-next-play-next-in-itunes/68979) on iTunes says the same of Up Next and of Play Next. One who wrote there knew how to do it by scripting the screen, and another suggested a playlist changed while it plays, which is a change to the library.
- **Music's own Remote service may no longer do it either.** The [report](https://developer.apple.com/forums/thread/841641) cited above is of this very thing: Apple's Remote app asking Music on macOS 26 to play a track next, with `playqueue-edit` and `mode=3`, and Music answering "not found" while its other requests were answered. The report has no reply. Whether the Hi-Fi Mac does the same takes one try of Play Next in Apple's Remote there.
- **Shortcuts has an action that adds to Up Next,** "Add Music to Next or Later of Up Next", by [a description of it](https://matthewcassinelli.com/actions/add-to-up-next/) that gives its input as items of the music library or items from a search of the iTunes Store. The description does not say whether the Mac's Shortcuts has the action. A [thread on MacRumors](https://forums.macrumors.com/threads/how-to-use-add-music-to-next-shortcut-action.2336309), as a web search quotes it, has the steps for a song of the library: "Find Music" with a filter on the song's name, then the action. The page itself was refused to the PC, so whether it speaks of a Mac was not read.
- **Music's own window has it.** By [Apple's guide to Music on the Mac](https://support.apple.com/guide/music/queue-your-songs-musb1e6d1c76/mac), a song's More button has Play Next, which adds to the beginning of the queue, and Add to Queue, which adds to its end. The guide says that a song needs to be playing before the queue can be used, and that the queue is kept when Music quits.

Three routes, each for the owner and for a session at a Mac:

1. **Music's own Play Next, by Shortcuts.** To try at the Mac: whether Shortcuts there has the action; whether a shortcut given a track of the library, and one given a track of Apple Music that is not in the library, puts it after the playing track with no break in the sound; what it does with nothing playing; and how long `shortcuts run` takes. It would be a shortcut the owner makes or takes in once at the Mac.
2. **Music's own Play Next, by its menus,** which is scripting of the screen: the track shown in Music's window, and Play Next chosen for it from the menu. It needs the Accessibility permission for the helper, a window of Music's, and the menu's names in the Mac's language. Music's scripting can show a track of the library. Whether a track of the catalog can be chosen so is not known.
3. **The helper holds what is to play next,** and starts it when the playing track ends, with the play sequence it has. It needs nothing new of Music, and takes whatever the helper plays now. It is not Music's queue. The sequence begins with a stop, so there is a silence of some seconds where Music goes on without one. The helper has to act in the second in which the track ends. And what follows the track put in is that track's own album, or Music's order of the library, and not the list Music was on. The helper could go back to an album or a playlist it had started itself, with a second sequence and a second silence.

The first two give what was asked for, and each is a second way into Music beside its scripting, which [the specification](SPECIFICATION.md) rules out today. The third keeps to the scripting and gives a track that plays after this one, which is less than an insertion.

**A first trial at the Hi-Fi Mac, on Dec 22,** with Music 1.7.3 on macOS 27.3 playing, and with the owner's word for it. It was of the second route, and nothing was put next.

- **Music's scripting dictionary there has 31 commands and none for the queue.** It does not mention up next, play next or a queue.
- **The Mac's own frameworks give no way in.** In the Mac's SDK, MusicKit's `SystemMusicPlayer`, which holds the queue on a phone, is marked unavailable on macOS, and so is `MPMusicPlayerController`. Music declares no App Intents.
- **Shortcuts was not tried.** The account has no shortcuts, and the owner called a shortcut made by hand for this a kludge. So the first route is set aside.
- **Music's menu bar has Song > Play Next and Song > Add to Queue,** read through Accessibility.
- **A found track's link shows the track and leaves the sound alone.** Handed to Music with `open location`, as the play sequence hands it, the link for "Take Five" brought up the album with the track's row selected and the list holding the keyboard. The track that played went on, within 0.03 s of where unbroken play put it, over eleven looks.
- **The Song menu does not take a track shown so.** All 17 of its items were dimmed, Play Next among them: with Music behind another app, with Music in front, and with the menu open. Nothing was pressed, since nothing was lit.
- **Not tried:** the menu the track list itself opens for a row, which is where Apple's guide has Play Next, and which the list offers to Accessibility as an action; a track of the library shown with Music's `reveal`; anything with nothing playing. The owner was using Music's window by then, and the trial stopped.

**A second trial there, the same afternoon,** with the owner's word, while Music was paused on a track. It was of the menu the track list opens for a row.

- **The list of tracks opens a menu for the selected row,** by the one action it offers Accessibility, with Music in front. It opened within 0.4 s each of three times. It had nine items, all lit: Play, Add to Library, Add to Playlist, Play Next, Create Station, Get Info, Favorite, Suggest Less and Share.
- **Play Next was pressed once,** for "Take Five", shown by its link as in the first trial. Music stayed paused on its track at the same position, over twelve looks. A third reading of the row's menu then had a tenth item, Add to Queue, after Play Next.
- **The track played next.** The owner went on with the paused track soon after. It played to its end at 16:17, "Take Five" began and played its 329 s, and at 16:22 a track of another album came. So what Music had lined up went on after the track put in, and was not replaced by that track's album.
- **No break showed at either change,** by looks at Music's position 1.4 s apart, which could not show one shorter than half a second. What was heard is the owner's to say.
- **Music was brought to the front five times over the two trials,** and the application that was in front was brought back each time. Music's window was left showing the album of "Take Five".
- **Not tried:** the menu with Music behind another application; a track of the library or of a playlist, shown with Music's `reveal`; Play Next while Music plays; with nothing playing; a second track put next.

**The helper's half,** in the source since Dec 22:

- **It takes the second route,** as the second trial did it: Music shows the track, by its link or by `reveal`, and the helper chooses Play Next from the menu of the selected row. [The protocol](PROTOCOL.md#play-next) has the request, its refusals and its timing. [The specification](SPECIFICATION.md) now has this as its one exception to scripting only, which is the owner's to accept.
- **It checks before it changes Music's window:** that something plays or is paused, that a catalog track is on its album and is streamed, that Music still has a track of the library, and that macOS lets it reach the window.
- **It looks for the one selected row that carries the track's title,** for up to 6 s, and presses nothing when it does not find it. A menu already open in Music is left alone. A menu it opened and could not use is closed again.
- **It refuses while a play sequence is under way,** in the stand-in's words.
- **It needs the access macOS calls Accessibility.** On macOS 27.3 that is given under System & App Protection Override, for Music alone, and is to be set to Always there: at Ask First macOS puts a question on the screen of a Mac that has nobody at it. [Installing the helper](INSTALL.md#musics-window-for-play-next) has the steps, taken from what RateCue needed on that Mac. None of it has been done for the helper.
- **`remotectl` has `choose-next`,** and two more commands for a track of the library and of a playlist.
- **The helper's 198 tests pass,** nine of them new for this. Six need no connection: the request as it is read, with what is more than one track refused; a track put next from the catalog, from the library and from a playlist, with Music sent the one thing; nothing playing; what cannot be put next; and a Mac that has not given the access, or where macOS withholds it. Three are over a connection: a track put next with the album going on; the refusals in words; and a request refused while a sequence runs, and taken after it.
- **Music's script with its three new handlers was compiled and asked one question** on the Hi-Fi Mac, and Music answered. Nothing else of the helper's half has run against Music.

**The helper with both halves is on the Hi-Fi Mac since Dec 22 at 16:51,** at the owner's word, built from `main` at the merge of pull request 24. It has Play Next, and [Shuffle](#shuffle-for-a-playlist).

- **By the steps for [updating](INSTALL.md#updating):** the check script, with its 198 tests passing, then the build, then the install. The build is signed with the identity of the one it replaced, and macOS has the same requirement for both.
- **Music was playing, and was sent nothing.** The helper that ran stopped at 16:51:44, and the new one was listening a second later.
- **What it had was kept.** The certificate and the paired handset are the same. Asked for the state from that Mac half a minute after its start, the helper gave Music as allowed and playing, with `music.shuffle` false and RateCue's format. The phone said hello at 16:53.
- **It knows the two requests.** A `playNext` with no track and a `playShuffled` with no playlist, sent from that Mac, were refused in the new words: "playNext needs one track: …" and "playShuffled needs the reference of a playlist." Each is refused as the request is read, before Music is asked anything. The helper it replaced answered such a request as one it did not know.
- **It still calls itself 0.2.0,** as the one before it did, so `hello` does not tell the two apart. The state does: it has `music.shuffle`.
- **Music stopped answering for a minute, two minutes after the start.** The picture, asked for at 16:53:43 with the phone connected, went unanswered, and then five looks at what was playing. Music answered again at 16:54:54, which the helper counts as 62 seconds from the first question it found unanswered. A next track asked for in that minute was not sent, and the client was told so. macOS's permission log has nothing about the helper in those minutes. It is the eighth such stop in the helper's log since Dec 21, and the first with this build. The seven before lasted 10 to 122 seconds. Five of the eight began within five minutes of a helper's start. Whether this build has any part in it is not known.
- **Not done when this was written,** at 16:57: the permission for Music's window, which the owner gives at that Mac by [the steps of the install notes](INSTALL.md#musics-window-for-play-next). Until then a track asked to play next is answered `musicRefused`, in words that name the place, and Music's window is left alone. Whether the phone has asked this helper for a track to play next or for a playlist shuffled is not in the helper's log, which keeps no request it answered.

**The request the app sends,** which the helper is asked to answer whichever route it takes. [The protocol](PROTOCOL.md#play-next) has it since the helper's half was written, and the specification changed with it.

```json
{"type": "playNext", "id": 31, "item": {"source": "catalog", "albumId": 193085545, "trackId": 193085790}}
{"id": 31, "ok": true}
```

- **`item` is one song's reference, handed back unchanged:** a `catalog` reference with its `trackId`, a `library` reference, or a `playlistTrack` reference, which is taken as the track alone and not as the playlist from there. The app sends no other. An album, a playlist or a part of the library is for `badRequest`.
- **`ok` true says that the track is taken:** Music has it after the track that plays, or the helper holds it to start then. Nothing that plays is touched, and no `play` event follows. The app says "Plays next." on that answer and on no other.
- **It is a request of its own, and not a field of `play`.** A helper built before it answers `badRequest`, "The helper does not know the request …", as it answers any `type` it does not know, and sends Music nothing. A field it did not know would be passed over, and the track played at once, over what the listener was hearing.
- **What cannot be done is refused in words for the screen,** with the errors the protocol has: `musicNotRunning`, `musicRefused` and `musicTimeout` as for any request that goes to Music, `notStreamable` for a track Apple Music does not stream, and `playFailed` with nothing playing to put it after and for a track Music no longer has. The app shows the `message` as it comes.
- **It changes what Music does.** So it belongs with `transport`, `musicVolume` and `play`: sent to Music within five seconds of reaching the helper, or not at all. The app sends it once, at a tap, and never again by itself.
- **The app waits 13 seconds for the answer,** as for every request, and then says that the track may play next, or may not. A route that takes longer needs an answer that only accepts, with an event after it as `play` has, and the app would change with it.
- **While a play sequence is under way** it is to be refused, or held until the sequence ends. A track put after the current one between two of the sequence's skips would be skipped to, and the chosen track not reached.
- **`hello` does not say what a helper can do,** so the app offers the choice with any helper and learns from the refusal. If `hello` comes to say it, the app can leave the choice out where it would do nothing.

**In the app,** since Dec 22:

- **A song's line ends in a mark of three dots.** It opens two choices in large buttons under the song's names: Play next, and Play now, which is what a tap on the line does. A press held on the line opens them too. The mark has the line's whole height and reaches its end, so that a tap meant for it does not land on the line and play the song.
- **Every song that can be played has the mark:** a result of a search of Apple Music or of the library, a track of an album, a song of the library's lists and a track of a playlist. An album, a playlist, an artist, a genre and a composer have none, and neither has a track Apple Music does not stream.
- **What the helper answers is said in the bar at the foot:** "Asking the helper…", then "Plays next." for four seconds, or for fifteen why not, in the helper's words. No answer, or a connection lost before one, is said with the words that the track may play next, or may not: the helper may have taken it.
- **A helper that does not know the request is said in the app's words,** the ones above.
- **A play sequence under way stays in sight.** What is said of a track to play next lies over it for those seconds, and the sequence's stages are in the bar again after. A track to play next has a watch of its own, of the kind that follows a choice, so that neither takes the other's place.

**In the stand-in:**

- **It answers `playNext` as the helper is asked to,** with those refusals in words. While a sequence is under way it refuses: "Music is still starting what was chosen. Ask again when it plays."
- **Its Music puts the track after the current one,** and what was lined up goes on after it. Of two tracks put next the later plays first, as Apple's guide has Play Next add to the beginning of the queue. Neither had been seen in Music then. The second trial at the Hi-Fi Mac saw the first.
- **Its console has `helper lists`,** with which it answers as the helper on the Hi-Fi Mac did on Dec 22: the lists known, and `playNext` not.

**167 tests pass,** 35 of them over a real encrypted connection. Eleven are new. Seven need no connection: the request as it is written out, with the song's reference unchanged; which lines can be asked for; what is said when the helper takes the track, does not know the request, refuses in its own words, or does not answer; and one track asked for taking the place, in what is said, of the one asked for before it. Four are over a connection, against the stand-in: a track put after the one that plays, with what was lined up going on after it; what cannot be put next, refused with Music left as it was; a track not put next while a sequence is under way, and the sequence going on; and a helper built before the request, which says so and plays nothing.

**Seen on an emulator of Android 17, against the stand-in,** on Dec 22:

- **The mark on each song's line,** at the line's whole height: in a search's results, an album's tracks, the library's Songs list and a playlist's tracks. Lines that open have none.
- **The two choices,** opened by the mark and by a press held on the line, with the song's name over them and its artist and album under the name. A playlist's track with no artist has its name alone.
- **Play next chosen:** "Plays next." in the bar with the track's name, and the stand-in's log with the track after the one that played. Four seconds later the bar named what plays. With the next track then asked for at the stand-in's console, the track put next played.
- **Play now:** the track played, each stage in the stand-in's log, as by a tap. **Cancel, and the system's way back:** the choices went, and the stand-in was sent nothing.
- **A helper with the lists and without the request:** the app's words, in the colour of a warning, and nothing changed at the stand-in.
- **Nothing to put it after,** with the stand-in's Music in the state it does not come out of: "Nothing is playing to put it after."
- **Play next asked for while a sequence was under way:** the stand-in's refusal in the bar for a quarter of a minute, then the sequence's "Playing." and the track's own line. The sequence went on to its end.
- **The phone on its side, both looks,** and the phone turned with the choices open, which put them away with no fault in the log.

**And on one of Android 6, at the phone's size,** with the same build: the mark at the line's whole height, a tap on the line playing the song, the choices opened by the mark and by a held press, "Plays next.", and the app's words for a helper without the request.

**Seen on the phone, against the real helper,** on Dec 22:

- **The build was put on the phone over USB at 14:52 by the phone's clock,** at the owner's word, with the phone asleep. The file on the phone was compared with the one built, and the file that holds the pairing was still there.
- **The mark is on each song's line** of a search of Apple Music, with the phone upright and on its side.
- **The owner tapped Play next three times.** The first was looked at 20 seconds late, when the words had gone from the bar. The next two were watched from the PC, which read the screen and tapped nothing. The two choices were seen open, and then the song's name was in the bar with "The helper on the Mac does not have Play next yet. Nothing was changed." in the colour of a warning, for 15 seconds, and after it the playing track's own line again.
- **The track that played went on through all of it.** The app says those words only when the helper answers `badRequest` with "The helper does not know the request", so that is what the helper on the Hi-Fi Mac answered. What that helper logged was not seen.

**Found by running it, and changed:**

- **A tap on a song's line did nothing once the mark was on it,** on the emulator: only the mark answered. A button of the mark's kind makes itself able to take the focus when it is made, whatever its layout says, and a list does not act on a tap on a line that holds such a view. The focus is now taken from the mark in code. A tap plays again and a held press opens the choices, on Android 17 and on Android 6.
- **The stand-in would have skipped to a track put next in the middle of a play sequence,** which the writing of its tests showed. It now refuses the request until the sequence has ended, and the helper is asked to refuse it too, or to hold it.

Not done:

- **The helper's own code against Music,** on the Hi-Fi Mac with the access given there first: a track of Apple Music, one of the library and one of a playlist put after the playing track; the same while Music plays; how long each takes; and what is heard at the change.
- **A track taken to play next, on the phone.** That waits for the helper on the Hi-Fi Mac to be given its permission. Against the helper that was there before, the phone has shown the words for a helper that does not have the request.
- **Up Next.** Nothing shows what was put next, and nothing takes it out again.
- **A second track put next.** By Apple's guide the later plays first. That was not tried.
- **TalkBack.** The mark is called "Ways to play" with the song's title, and nobody has listened.

#### Shuffle for a playlist

Asked for by the owner on Dec 22, 2026, after Play next: a playlist is to have a second way to be played, shuffled.

**The app's half is written, and the helper's after it, the same day.** A playlist's screen has a second button, Shuffle, beside the one that plays it from its top. It sends the helper a request of its own. The helper that was on the Hi-Fi Mac until that evening had no such request. The helper's half, set out below, is on that Mac since 16:51 that day, by [the record under Play Next](#play-next). A request a helper does not know it answers with `badRequest` and sends Music nothing, as the one before answered `playNext` from the phone that day, and the app then says "The helper on the Mac does not have Shuffle yet. Nothing was changed." That was seen against the stand-in. The build with the button is on the phone since that afternoon, and the owner tapped it there twice, against the helper that was there before. The second time the phone's log and a picture of its screen had the words: that helper answered that it does not know the request, and nothing was changed.

**Unlike Play next, this is within Music's scripting.** The dictionary has `shuffle enabled`, which [what this rests on](#what-this-rests-on) lists, and [the protocol](PROTOCOL.md) names shuffle among what is simple to add. The helper's half needs no second way into Music. It begins with a trial at a Mac, because nobody has yet seen, for this project, what Music does when it is told to play a playlist with its shuffle on. The PC the app is built on has no Music.

**The request the app sends.** [The protocol](PROTOCOL.md#shuffle) has it since the helper's half was written, and [the specification](SPECIFICATION.md) changed with it.

```json
{"type": "playShuffled", "id": 41, "item": {"source": "playlist", "playlistId": "00000000000000AB"}}
{"id": 41, "ok": true}
{"type": "play", "request": 41, "stage": "starting"}
{"type": "play", "request": 41, "stage": "playing"}
```

- **`item` is a playlist's reference, handed back unchanged.** The app sends no other. An album, a track or a part of the library is for `badRequest`.
- **It is answered as `play` is.** `ok` true says that the choice was accepted, and what becomes of it follows in `play` events that name the request: `starting`, then `playing` or `failed`. The app follows it as it follows a play, and at `playing` it says "Playing, shuffled."
- **It is a request of its own, and not a field of `play`.** A helper built before it answers `badRequest`, "The helper does not know the request …", and sends Music nothing. A field it did not know would be passed over: the playlist would play from its top, in its own order, over what the listener was hearing, and the phone would call it shuffled.
- **The order is Music's.** The helper turns Music's shuffle on and has Music play the playlist. Neither the helper nor the app makes an order.
- **Every other `play` keeps its order.** Music's shuffle is a setting, and stays as it was last set. Left on after a shuffled playlist, it may shuffle the next playlist too, and may send the skips of a play sequence along another order than the album's. So the helper is asked to turn it off before every play that was not asked for shuffled. The helper neither reads nor sets it today, so the same is open now for a Mac where shuffle was turned on in Music's own window.
- **It changes what Music does,** and belongs with `transport`, `musicVolume` and `play`: sent to Music within five seconds of reaching the helper, or not at all. The app sends it once, at a tap, and never again by itself.
- **What cannot be done is said as for `play`,** in a `failed` event with words for the screen: a playlist with no tracks, and one Music no longer has, each found before Music is stopped, so that what plays goes on; Music not open, not allowed, not answering, at volume 0 or in the state it does not come out of; and `replaced` when another choice takes its place.
- **The app has no mark for whether Music shuffles.** After a shuffled playlist Music's shuffle stays on until the next choice from the phone, for whoever is at the Mac. The state says how it stands since the helper's half was written, in `music.shuffle`, so Now Playing could show it.
- **`hello` does not say what a helper can do,** so the app offers the button with any helper and learns from the refusal, as with [Play next](#play-next).

**For the trial at a Mac,** before the helper's half is written:

- **Where Music begins.** With `shuffle enabled` true, whether `play` of a playlist starts at a track of Music's choosing or at the first, and whether each track then plays once.
- **Whether the setting holds:** from one play to the next, after `stop`, and after Music is quit and opened again.
- **What else the dictionary has for it.** A `shuffle mode` of songs, albums or groupings is recalled from the dictionary, and was not read for this. Songs is what is wanted.
- **What a play sequence does with shuffle on:** an album of the catalog begun at its top, and one of its tracks reached by skips. The helper checks what plays, so a wrong track would be said and not passed over.
- **What RateCue's status says of the next track** while a shuffled playlist plays.

**The helper's half,** in the source since Dec 22, and on the Hi-Fi Mac since 16:51 that day. It was written before that trial, which changes what the owner is listening to and is the owner's to ask for. So what Music does with it is not known yet.

- **It answers `playShuffled` as the app asks:** a playlist's reference and nothing else, accepted as `play` is and followed by `play` events, with the stand-in's words for what is not a playlist.
- **It turns Music's shuffle on after it has asked Music whether the playlist has tracks, and before it stops Music.** A playlist with none, and one Music no longer has, is refused with shuffle and what plays left as they were.
- **Every `play` turns Music's shuffle off when it is on,** and leaves it off, as the app asks. That is one setting in the helper, `playTurnsShuffleOff`, and it is the owner's to say. Set the other way, a `play` leaves Music's shuffle as the listener has it, and for a track of a catalog album the helper turns it off while the track is reached and on again once it is heard.
- **A shuffled Music would have broken the play sequence, and that is mended with this.** The stand-in for Music was taught shuffle as Music is taken to have it: an album starts on another track than its first, and a skip goes elsewhere than to the next track. The sequence as it was then ended in `wrongTrack` for every found track chosen with shuffle on, as it would have for a listener who had turned shuffle on in Music itself.
- **The state says how Music's shuffle stands,** in `music.shuffle`, and a request `shuffle` turns it on or off. Both are for the mark on Now Playing that is not done, below. The app sends neither yet.
- **`Protocol/fixtures` has the examples:** the requests `playShuffled`, `shuffleOn` and `shuffleOff`, five refused requests, and `shuffle` in the states. With [Play next](#play-next) there are three more requests and four more refused. The app's tests name every example request, so they fail until the app has named these. That is the arrangement, and it is how the app's side learns of them.
- **`remotectl` has `choose-playlist --shuffle` and `shuffle`.**
- **The helper's 198 tests pass,** 25 of them new for this: the two requests as read and as refused; what is done with shuffle for each case of what was asked and how Music had it; a chosen track reached with shuffle off, also when the sequence fails, is replaced, or Music answers with an error; nothing sent to a Music that has stopped answering; a playlist played shuffled and the same playlist in its order after it; a playlist with no tracks, for which nothing is set; the helper set to leave Music's shuffle alone; and the state told to a second handset.
- **Asked of Music on the Hi-Fi Mac, reading only,** on Dec 22: Music's shuffle was off. So the script with its new parts is taken by AppleScript there, and Music answers the question. The helper has not set Music's shuffle there.

**In the app,** since Dec 22:

- **A playlist's screen has two buttons side by side:** "Play playlist", which is the wider, and "Shuffle". With the phone on its side the first says "Play", under the playlist's name, and is spoken in full. Both are dimmed for a playlist that turns out to have no tracks.
- **What becomes of it is said in the bar at the foot,** with the playlist's name: "Asking the helper…", "Starting…", then "Playing, shuffled." for four seconds, or for fifteen why not, in the helper's words. After that the bar names what plays, and its line is marked in the list. That is where the listener sees that Music began somewhere other than the top.
- **A helper that does not know the request is said in the app's words,** the ones above, in the colour of a warning.
- **It is a choice as any other.** It takes the place of a play sequence under way, and of what was said of the choice before it.
- **It writes every example request the helper's half added, and reads `music.shuffle`,** since that half was written. The examples are `playShuffled`, the three of `playNext`, and `shuffleOn` and `shuffleOff`. The last two are written by a request that no screen sends yet. The state's `music.shuffle` is read as on, off or not said, and what is not said is not taken for off. No screen shows it. A build made for trying the app out says in the phone's log how the helper says it stands, each time that changes.

**In the stand-in:**

- **It answers `playShuffled` as the helper is asked to.** What is not a playlist is refused when the request is read: "playShuffled needs the reference of a playlist."
- **Its Music lines the playlist's tracks up in an order it makes up,** and for every other play in their own. Its order is never the playlist's own where two of the tracks differ, so that a trial shows the difference. Music's may be the playlist's own by chance. Its log has the order it made.
- **Its console has `helper shuffles`:** a helper with the lists and with Shuffle, and without Play next. A helper may well be that for a time, since Shuffle is within Music's scripting and Play next is not. `helper lists` is the helper that was on the Hi-Fi Mac until the evening of Dec 22, with neither.
- **Its state says `music.shuffle`, and it takes `shuffle`,** since the protocol has them. Its Music's shuffle is turned on for a playlist asked for shuffled and off before every other play, and is left as it was with nothing to play, as the helper's half has it. A helper before Shuffle knows neither request and leaves the field out of its state. The helper has `shuffle` wait its turn behind a play sequence under way. The stand-in sets it at once.
- **Its console has `shuffle on` and `shuffle off`,** for a person at the Mac, and its line of the state says when shuffle is on.
- **Its log has everything a handset asks that changes what its Music does:** the transport, a new position and the volume, beside the choices it had already, and what was refused with why. So a trial shows what the app sent and when, and that it sent nothing. That is since the owner's word on a track played again, below.

**176 tests pass,** 40 of them over a real encrypted connection. Nine are new. Four need no connection: the request as it is written out, with the playlist's reference unchanged; a shuffled choice followed in its stages and said shuffled at its end; a helper built before the request, said in the app's words; and a refusal, a failure, no answer and no end, each said as of any choice to play. Five are over a connection, against the stand-in: a playlist played shuffled, with every track of it lined up once in another order, the same playlist in its own order after that, a track that is in a playlist twice kept twice, and a sequence under way replaced; what cannot be played shuffled, refused with Music left as it was; a helper built before the request, which says so and plays nothing, knows no `shuffle` either, and leaves Music's shuffle out of its state; and the state saying how Music's shuffle stands: on after a playlist played shuffled, off after a `play` of a playlist and of a track of a catalog album, set by the request of its own while what plays goes on, left as it was with nothing to play, and left out while Music does not answer. The fifth is since the owner's word on a track played again, below. A playlist is shuffled, and the stand-in's clock is moved past the end of the track that plays, twice. Each time the next track of the order follows by itself, with Music's shuffle still on, and the stand-in's log has nothing asked by the handset. A skip, a new position, a volume that is refused and a skip with Music not open are then each in that log, the refused ones with why. The test of the examples names the six requests the helper's half added, and reads `shuffle` in the states.

**Seen on an emulator of Android 17, against the stand-in,** on Dec 22:

- **The two buttons** under the playlist's name and its count, and one under the other with the phone on its side.
- **Shuffle tapped:** "Starting…" and "Playing, shuffled." in the bar under the playlist's name. Four seconds later the bar named the first track of the order in the stand-in's log, and that track's line was marked, the sixth of the seven. The next track asked for at the stand-in's console was the second of that order.
- **"Play playlist" after it:** "Playing.", and the playlist's first track.
- **A helper with the lists and without the request:** the app's words in the colour of a warning for a quarter of a minute, and no play in the stand-in's log.
- **A helper with Shuffle and without Play next:** the playlist shuffled, and Play next for one of its tracks said not to be there yet.
- **Music not open:** "Music is not open on the Mac." in the bar.
- **Shuffle tapped straight after one of the playlist's tracks,** with the stand-in's steps slowed: the track's sequence ended as replaced, and only the shuffle was spoken of.
- **The phone turned with the screen open,** with no fault in the log.

**And on one of Android 6, at the phone's size,** with the same build, in the light look: the two buttons on one row, each with its words on one line; Shuffle taken, with the first track of the stand-in's order named in the bar; Shuffle refused by a helper without it, in the app's words; "Play playlist" after that, with the playlist's first track; and on its side the second button under the first, where Shuffle was taken too.

**On the phone,** the same afternoon:

- **The build with the button was put on the phone over USB at 16:06 by the phone's clock,** at the owner's word, with the phone asleep. The file on the phone was compared with the one built, and the file that holds the pairing was still there.
- **The phone was left asleep,** and nothing was tapped from the PC, then or after.
- **The owner opened the app at 16:10 and tapped Shuffle,** on a playlist of 19 tracks. The app had connected in under a second, with the pairing it kept. The PC read the screen 26 seconds after the last touch: the playlist's name and its count, and the two buttons side by side, each with its words on one line, in the dark look. The bar at the foot named the track that played, and had no words of a choice. Such words stay a quarter of a minute, and had gone.
- **Nothing was changed at the Mac.** The app's log has every `play` event the helper sends, and had none. The track that played when the app connected was the one in the bar 40 seconds later. That is what a helper without the request leaves. What the app said of it was not seen, and that build's log kept nothing of an answer.
- **The build that keeps a choice's words in its log was put on the phone at 16:23,** at the owner's word. The file on the phone was compared with the one built, and the file that holds the pairing was still there. The app was open on Now Playing then, and the install closed it.
- **The owner tapped Shuffle again at 16:25,** with the phone on its side. The log has the request sent, and the helper's answer 31 milliseconds later: `badRequest`, "The helper does not know the request "playShuffled"." The app then said "The helper on the Mac does not have Shuffle yet. Nothing was changed.", as a warning. A picture of the screen taken from the PC 12 seconds after the tap has those words in the bar, in the colour of a warning, under the playlist's name. Nothing was tapped from the PC.
- **The last of those words was below the edge of the screen.** On its side the two buttons were one under the other, the playlist's name took two lines, and the foot of the bar was cut off, with "Nothing was changed." in it. The side scrolls, and nothing on the screen said so.
- **The build that keeps the bar in sight was put on the phone at 17:01,** at the owner's word. It is the first build made since the helper's half was written: it names the helper's examples, reads `music.shuffle`, and says in its log how that stands. The file on the phone was compared with the one built, and the file that holds the pairing was still there. The app was open on Now Playing then, and the install closed it. Nothing was tapped from the PC.
- **The owner opened the app at 17:02, and the helper said that Music's shuffle was on.** The app connected in three seconds, with the pairing it kept, to the helper that is on the Hi-Fi Mac since 16:51. The first state it was sent had `music.shuffle` true, by the app's log. That is the first of the helper's new half that the phone has read. By [the record under Play Next](#play-next) the field was false when that helper started. What turned Music's shuffle on in between is not known here. A playlist shuffled from the phone would, and so would a hand at the Mac. The build that was on the phone until 17:01 passed the field over.
- **The phone's log reaches back three minutes.** Read at 17:05, the phone's main log began at 17:02, and other programs had written all but 30 of its 2,900 or so lines. So nothing is left there of what the app asked and was answered between 16:51, when the helper with Shuffle and Play Next started, and 17:01, when the app was closed by the install. Whether the owner tapped Shuffle or Play next against that helper in those minutes is not in the phone's log, and by the record under Play Next it is not in the helper's.
- **At 17:06 a state came with no track and without `music.shuffle`,** with Music running, allowed and stopped. A track had begun at 17:05, a moment after the owner's last touch, with no choice in the log: the transport is not kept there. The state is the one the helper sends while Music does not answer it. The app's log does not keep the state's notices, so that it was this is taken from the state's shape. The phone slept 13 seconds later, and the app with it, so when Music was read again is not in its log. The helper's log has those minutes.

**What the owner heard at the Hi-Fi,** and told the PC at about 17:25 the same evening:

- **A playlist shuffled from the phone begins at a track of Music's choosing.** So the helper on that Mac takes the request, and Music does not begin at the playlist's top. That is the first question of the trial above answered, by ear.
- **A track that plays to its end is played again.** The same track begins once more where the next was expected.
- **A skip forward goes to another track.**
- **When the tap on Shuffle was made is in no log the PC can read.** It lies between 16:53, when the phone first met the helper that has the request, and 17:02, when that helper said Music's shuffle was on. A track that began at 17:05:15, a moment after a touch on Now Playing, is taken to be such a skip.

**What was looked at for it from the PC,** that evening. The track is not played again by the app, and by its source not by the helper:

- **The phone was not connected when most tracks ended.** It sleeps a minute after the last touch, and the app leaves the helper then. Its log has the app connected four times between 17:02 and 17:06, for under two minutes in all, and not once from 17:07 until the log was read at 17:26. An app that is not connected asks for nothing.
- **The app sends nothing when a track ends.** By its source it sends the transport at a tap on one of its buttons, a new position when a finger lets go of the line, and a choice at a tap. By itself it asks for the track's picture and reads the lists.
- **And it was run for this,** with the build that is on the phone, on the emulator of Android 6 against the stand-in. A playlist of seven tracks was shuffled, and two tracks in turn were left to end by themselves, the first with the playlist's screen open and the second with Now Playing. Each time the next track of the stand-in's order began, and the app named it in the bar and marked its line. The stand-in's log had no request from the app at either. A tap on Next after them is in that log, and the fourth track of the order began.
- **The helper sends Music nothing when a track ends, and never sets Music's repeat.** That is read in its source as it is on `main`, from the PC, which cannot build it. For a playlist asked for shuffled it turns `shuffle enabled` on, stops Music and has it play the playlist. Once the track is heard it sends nothing until it is asked. None of its scripts names `song repeat`, and its list of what it asks of Music says that Music's repeat is never set.
- **So the track is played again by Music, or by something else at that Mac that commands Music.** Which is not to be told from the PC. The state says nothing of Music's repeat, and the PC reaches neither Music nor RateCue's log.

**What it may be.** None of the three is told from the others yet:

- **Music's repeat, set to One.** It is what is heard with it: a track that ends begins again, and a skip goes on to another. Nothing of this project sets it. Against it, tracks ended at that Mac at 16:17 and at 16:22 that day and others followed, by [the record under Play Next](#play-next). So it would have been turned on since.
- **RateCue's pause at a track's end.** RateCue 0.9.2 has an option, Pause Music While the Device Switches. With it, where the next track needs another format of the device, RateCue pauses Music a tenth of a second before the track ends, changes the device, moves Music to the track's end with `set player position` and starts it. It does so where a track ends by itself and never at a skip, which is where the owner hears the fault and where not. Its notes on Music list shuffle and repeat among what was not looked at. Nothing was found in its source that starts a track again: that was read in its public repository, at release 0.9.2. Whether the option is on at the Hi-Fi Mac is not known here.
- **Music itself, with a playlist that a script started while its shuffle was on.** Music 1.7.3 on macOS 27.3. For this project nobody has seen a playlist that the helper started go on to its next track by itself, shuffled or in its own order.

**What would tell them apart,** at the Hi-Fi Mac, for a session there. The first three only read:

- **Music's own answer:** `osascript -e 'tell application "Music" to get {song repeat, shuffle enabled}'`. An answer of `one` is the whole of it.
- **RateCue's log across a track that ended by itself** while the shuffled playlist played: whether RateCue paused Music there, what it says became of the pause, and whether it says afterwards that the track change it prepared for did not happen.
- **The helper's log for 17:06 and 17:07.** At 17:06 the state came as it does while Music does not answer. At 17:07 the app looked for the helper for eight seconds and did not reach it.
- **With the owner's word, since each changes what is heard:** the same playlist played in its own order from the phone and left until a track ends; a playlist shuffled in Music's own window and left until a track ends; and a track's end with RateCue's option off. The first says whether shuffle has a part in it, the second whether the helper's way of starting has, the third whether RateCue has.

**What the Hi-Fi Mac read,** on the morning of Dec 23, of the three above that only read. Music was playing. It was asked the one question and sent no command:

- **Music's repeat is One.** Asked at 08:04 for `song repeat`, `shuffle enabled`, `shuffle mode` and `player state`, Music answered `one`, true, `songs` and playing. That is the first of the three above, and by what is said there the whole of it: Music plays the track again because it is set to.
- **Nothing of this project on that Mac sets it.** `song repeat` is named nowhere in the helper's sources at `main`, and nowhere in RateCue's, at release 0.9.2 and with the branch that puts the helper in its menu.
- **What turned it on is not known.** It was not One at 16:22 on Dec 22, when another track followed there, by [the record under Play Next](#play-next), and it was One by the time the owner heard a track again that evening. No log read here keeps Music's settings. In Music's window it is in the Controls menu, where the owner can turn it off.
- **RateCue's option is on at that Mac:** Pause Music While the Device Switches, in RateCue 0.9.2. RateCue's log across the track ends was not read. Music's answer accounts for what was heard without it.
- **The helper's log for 17:06 and 17:07.** At 17:06:03 Music did not answer a look at what was playing, and at 17:06:07 it answered again, five seconds by the helper's count. The state without a track is of those seconds. The phone left at 17:06:16. At 17:06:57 the helper stopped, with the Mac: it was restarted then, and macOS has its start at 17:08:44. The helper was listening again at 17:11:34, started by its launch agent at the login, with the handset still paired. At 17:07 there was no helper to reach.
- **Nothing was played for it.** The trials that change what is heard were not made, and for the track played again none is needed now. A playlist that the helper started is still to be seen going on to its next track by itself: with repeat at One it does not.
- **Music stopped answering the helper again at 08:02 on Dec 23,** for a minute. The phone had said hello at 08:02:22, for the first time since the evening before. The picture, asked for at 08:02:49, went unanswered, and then five looks at what was playing. Music answered again at 08:03:53, which the helper counts as 54 seconds. It is as the stop of 16:53 the day before was, by [the record under Play Next](#play-next): that one also began with the picture, half a minute after a hello. Those two and the five seconds at 17:06 are the stops in the log since the helper asks Music from the main thread, by [what the hardening found](#hardening-for-a-mac-with-nobody-at-it). The seven counted before them were all before 10:05 on Dec 22, and that change was made later that morning. The helper does not look at Music while no client is connected, so a stop is only ever seen near a hello or a start. What brings it on was found later that morning: [the hardening record](#hardening-for-a-mac-with-nobody-at-it) has it.

**Asked of the helper's side** by this:

- **The state to say how Music's repeat stands,** beside `music.shuffle`, and a request that sets it. Music's dictionary has `song repeat`, which is off, one or all. With the two the phone could show a Music that repeats one track, and turn that off. Apple's Remote shows shuffle and repeat and sets both. **Done on Dec 23,** in the helper's source: the state has `music.repeat`, and `repeat` sets it. No handset reads the one or sends the other yet.
- **For the owner to say: whether a playlist chosen from the phone turns a repeat of one track off.** A listener who asks for a playlist does not mean its first track over and over. It is the listener's setting all the same, and of Music's settings the helper changes shuffle alone, by a setting of its own. **The owner said on Dec 23 that tracks repeating without end are the fault to mend,** and the helper now does it: with Music's repeat at One, every choice from a handset turns it off before it plays. A repeat of everything is left alone. It is one setting in the helper, `playEndsRepeatOfOne`, should the owner want Music's repeat left as it is.

**Found by running it, and changed:**

- **What was said of a track asked to play next lay over a new choice.** With the words for a helper without Play next still in the bar, Shuffle was tapped while the stand-in's Music was not open. The bar kept the old words, and why the playlist did not play was not seen. A choice now puts away what was said of a track to play next, once that has ended. It was so for any choice since Play next was written, and this was the first time it was seen.
- **What the bar said of a choice had gone before it was looked at.** That was so on the phone for the owner's first tap on Play next, and again for Shuffle: the words stay a quarter of a minute, and the PC is asked to look after the tap. A build made for trying the app out now keeps in the phone's log what was asked for, how the helper answered, and each of the words with its time. The name of what was chosen is left out. It was seen on the emulator of Android 17 against the stand-in, for Shuffle and for Play next, each taken and each refused by a helper without it. That build is on the phone since 16:23 that day.
- **The foot of the bar was below the edge of the phone held on its side,** as the picture of the owner's second tap had it. On its side the two buttons are now on one row. And when the bar comes to say something of a choice, the side it is in brings the whole bar into sight, on every screen that has the bar. The stand-in has a playlist whose name takes two lines, as the owner's did. With it the fault was seen on an emulator at the phone's size with the build that was on the phone, and with the change the whole of the words was on the screen, there and on the emulator of Android 17. On a screen made smaller than the phone's, where the side still has to scroll, the bar came into sight by itself at a tap. A build with it is on the phone since 17:01 that day.

**For the owner to say:** whether the helper may turn Music's shuffle off before every play that was not asked for shuffled. That keeps a playlist in its own order, as the specification has it, and it undoes a shuffle that was turned on at the Mac. The helper's half does so, and has the one setting to change it.

Not done:

- **The trial at the Hi-Fi Mac.** It is the owner's to ask for, or to make with a tap on Shuffle on the phone: the helper there takes the request now.
- **The bar seen wholly in sight on the phone held on its side.** The build with it is on the phone since 17:01 on Dec 22, and nobody has looked at it there with words of a choice in the bar.
- **A tap on Shuffle or on Play next read from the phone's log, against the helper that has them.** The log keeps three minutes, so the PC has to read it that soon after the tap.
- **What turned Music's repeat to One on Dec 22.** That it is One was read at the Hi-Fi Mac the next morning, as set out above, and it is what plays a track again at its end, as the owner heard with a playlist shuffled from the phone. Nothing of this project sets it.
- **Music's repeat on the phone:** shown, and turned off there. The helper's state says it and its request sets it since Dec 23. The app has neither.
- **The app reads Music's repeat since Dec 23,** after the helper came to say it, and writes the request that sets it as the protocol has it. No screen shows the one or sends the other yet. A build made for trying the app out says in the phone's log how the helper says the repeat stands, each time that changes, as it does for the shuffle. The app's tests name the helper's example request, `repeatOff`, and read `music.repeat` in the example states. The stand-in's Music has a repeat too: at One a track that ends begins again and a skip goes on, a choice from a handset ends a repeat of one as the helper does and leaves a repeat of everything, and `helper home` makes it a helper with Home that was made before the helper looked at the repeat. 197 tests pass, 44 of them over a real encrypted connection. Three are new: the repeat read in its three words and written in them; over a connection, a repeat of one ended by a playlist and by an album chosen from the handset, with the playlist then going on to its second track by itself, a repeat of everything left alone, and the request refused with Music closed; and a helper made before, which plays the first track of a shuffled playlist again at its end and goes on at a skip, as the owner heard on Dec 22. That build is on the phone since 18:36 on Dec 23, with the longer wait for Home, and has not been opened there.
- **The helper with the repeat's fix installed.** It is in the source since Dec 23 and in no installed helper. Until it is on the Hi-Fi Mac, a Music left at One plays each track of a shuffled playlist again at its end, as the owner heard, and turning repeat off in Music's Controls menu ends it.
- **Seen at a Mac for it,** on the development Mac on Dec 23, with Music stopped and nothing played: the helper's reading gave Music's repeat as off, the helper's setting put it to One, to All and back to off, and Music gave each when asked again a fifth of a second later. Asked at once, it still gave the one before. The 257 tests pass, 11 of them new, against the stand-in. Not seen: a choice from a handset ending a repeat of one in a real Music, and a shuffled playlist then going on to its next track by itself.
- **A line in the phone's log for a track that begins again.** The log names a track when another takes its place, and says nothing when the same one starts over.
- **A mark on Now Playing that Music shuffles,** and a way to turn it off there. The helper's half has the state say it, and takes `shuffle` to turn it off.
- **An album shuffled, or the library's songs.** The owner asked for playlists.
- **Repeat,** which Music's dictionary has beside shuffle.
- **TalkBack.** The button is called "Shuffle playlist", and nobody has listened.

#### The app tried by a script

The owner asked on Dec 23, 2026 for the trying to be done without the owner's taps, and said the same evening that searching Apple Music is the main point of the app. [`Android/checks/remote-check.ps1`](Android/checks/remote-check.ps1) does the trying from the PC, over adb. It starts the app afresh, searches Apple Music for a word and chooses the first song found, opens the first playlist with three tracks to tell apart, and tries Shuffle, a track that ends going on to another, a plain Play in the playlist's order, Play next, and next, pause, play and back. It judges by the app's own log and by what the screens say, and writes PASS or FAIL for each. [The app's page](Android/README.md#tried-by-a-script) has how it is run and what it holds to.

On the emulator of Android 6 against the stand-in:

- **Every check passed,** 11 of 11 three times before the search was among them, and 13 of 13 with it.
- **A check fails when the app would fail the listener.** With the stand-in as a helper that leaves a repeat of one track alone, and its Music at Repeat One, the track sent to its end played again and the check said so.

On the phone against the helper on the Hi-Fi Mac, 19:55:53 to 20:01:38 on Dec 23, with every check there was then. This played on the Hi-Fi for five minutes:

- **9 of 11.** The helper said version 0.2.0 and commit `956178e`.
- **Music was playing when the run began.** The run put the first playlist of the list in its place and left Music paused. The script had not looked. It does now, and stops before it changes anything while Music plays.
- **Play next was taken, and is not shown to work.** `playNext` was sent at 19:58:22 and taken at 19:58:25, and when the playing track was sent to its end the track put next was the one that came. The script had put the last track of the screen next, and did not make sure that Music was not going on to that track anyway. The Hi-Fi Mac's trials of that evening have Play Next for a playlist's track answered `ok` with nothing put next, twice of two. So the script's pass is as likely a chance. **Seen since, on Dec 24:** the owner chose Play next at the phone, and by the Hi-Fi Mac's report on pull request 48 Music's log has `queue playNext=1` at 09:43:03.780 and one item put after the playing one at 09:43:03.960. That is the first Play next from the phone seen in Music's log. Which kind of track it was for is not known. The owner also had a playlist play shuffled at 09:45:51, and Music went on to another track by itself at 09:46:53. Both were through the helper of commit `28e0ea6` and the app's build of Dec 23.
- **A track that ends goes on to another:** twice between 19:56:48 and 19:57:50, three different tracks in a row. Music's repeat was off, so this is not the helper ending a repeat of one track.
- **Shuffle failed its check.** `playShuffled` was sent at 19:56:37.224 and taken 35 milliseconds later, and the helper said the playlist was playing at 19:56:39.665. From then until 19:56:47 the app's log was read every 0.7 seconds, and it has no line of the helper saying that Music's shuffle is on. At the start of the run the helper had said it off.
- **What the helper said of shuffle in the next minute is not known.** The run kept no line of the app's between 19:57:03 and 19:57:48: the phone's log is short, and the script read it between other things. At 19:57:48.171 the app wrote that the helper says shuffle off and repeat off. It writes either only when what the helper says has changed, so in those 45 seconds the helper said something else of both. No `play` was sent in that time. By [the protocol](PROTOCOL.md) `music.shuffle` is true after a playlist played shuffled until the next `play`. The helper's own log for 19:56:37 to 19:57:48 would say what it sent.
- **Answered by the two Macs on Dec 24,** on pull requests 46 and 48. By the helper's log Music gave it no answer for 53 seconds and answered again at 19:57:47. While Music does not answer, the state holds no shuffle and no repeat, and they come back with the first look Music answers. So what the app wrote at 19:57:48 is the state coming back, with nothing changed at the Mac. Music's own log has it told to shuffle at 19:56:37.081, by the `playShuffled` from the phone, and told nothing else of it. Why the phone read shuffle off for the ten seconds after is found by neither side. A run of the script that meets such a silence fails its shuffle check with nothing wrong in the app, and the script does not yet tell the two apart.
- **The last five checks prove nothing.** The Hi-Fi Mac's own trials drove the same Music from 19:59:03 to 20:01:17, by their report. The script's plain Play was sent at 19:58:55, and its next, pause, play and back came after. So the plain Play that did not begin at the playlist's first track, which the script counted as a failure, and the four that it counted as passed, are each as likely the other session's doing. The Hi-Fi Mac's first run saw the script's taps the same way: its report has a back at 20:01:00 and a pause at 20:01:04 as the owner's at the phone, and they were the script's.
- **The script was mended after it:** it reads the app's log as it is written, it notes where in the playlist a play began, by the track's place and not its name, it does not start while Music plays, and it tries Play next after the plain Play, with a track above the playing one, which Music would not go on to by itself. On a phone it takes the list's order with tracks passed over for the playlist's own order, and puts next a track that played earlier in the run: the Hi-Fi Mac found that evening that Music passes over a track that is not ticked and one it has no file for, and that the helper's list gives them like the rest.

On the phone later that evening, with the checks that play nothing, `connects` and `search`:

- **The build that says how to search first** was put on the phone at 20:32, asleep and with nothing tapped, and the build of this record at 20:38. [The app's half of Home](#apple-musics-home) had shown `homeUnavailable` alone and as a warning, where a search is typed. It now says every reason for having no Home after "Search Apple Music for songs or albums.", in plain words.
- **20:33: 2 of 2.** A search of Apple Music for "blue" brought five songs to the first screen within seven seconds. At 20:34:20, under the run, the connection went and came back in under two seconds to the helper of commit `28e0ea6`, which had just been installed on the Hi-Fi Mac.
- **20:39: 2 of 2,** against that helper from the start. Home was refused `homeNotAllowed` half a second after it was asked, in the helper's new words, and the list showed them after the words for searching, in the colour of plain words and in four lines. The search brought five songs within seven seconds. Music stood stopped, and nothing was played.
- **The stand-in answers as that helper does,** and its test holds it to the helper's words.

Not done:

- **The checks that play, on the phone, since the script was mended.** They play on the Hi-Fi for some minutes and are the owner's to ask for, at a time when no other session drives that Music. `search-play` among them has not met the real helper: the owner chose songs found by a search on Dec 22, and the script has not.
- **One command for the emulator's side.** The stand-in and the emulator are started by hand, and the emulator is paired by hand once.
- **Tracks that a tap cannot play, shown like any other.** By the Hi-Fi Mac's report of Dec 23, four of the first six tracks of one playlist are such. The app can dim them once the helper's list says which they are. **Built since,** on Dec 24: [the tracks Music goes past](#the-tracks-music-goes-past-in-the-app).
- **A track of a playlist, tapped, plays alone, and Music stops after it,** by the same report, which the owner heard that evening. That is in how the helper has Music play it, and the app sends the same choice as before.
- **The emulator of Android 17,** the phone on its side and the light look.

#### The tracks Music goes past, in the app

The helper's lists say since Dec 24, 2026 which tracks Music goes past, with [`passedOver`](PROTOCOL.md#the-library), and the helper refuses one that Music has no file for. The app's half was built the same day, on the PC:

- **A track that is not ticked** is dimmed and says "Not ticked: a list goes past it." where its artist would be. A tap sends it like any other, and so does Play next.
- **A track Music has no file for** is dimmed, says "Music has no file for it.", and is not to be tapped. The helper would answer a tap in words and send Music nothing, to play and to play next.
- **A word in that field that this build does not know** is passed over, and the track is shown like any other. So is every track of a helper built before that day.
- **The stand-in has two such tracks,** in its library and in a sixth playlist, at its second and third places. Its Music goes past both when it plays a list, it refuses the one with no file in the helper's words, and it plays the one not ticked when that is chosen by itself. The last was not tried at a Mac.
- **Checked on the PC:** the build with 204 tests and no failure, and lint with no issues. The tests read the protocol's two new examples, and put the stand-in's playlist through the app's link: played from its top it went from its first place to its fourth.
- **Seen on the emulator of Android 6 against the stand-in:** the two lines dimmed, each with its words, and the mark for Play next on the one and not on the other. A tap on the track with no file sent nothing. A tap on the one not ticked played it. [The script](#the-app-tried-by-a-script) passed 13 of 13 with this build.

Not done:

- **Any of it against the helper.** The build is on the phone since 10:06 on Dec 24, put there at the owner's word with the phone asleep and nothing tapped. The helper that marks tracks, of commit `9216039`, is on the Hi-Fi Mac since 10:25 that day. By that Mac's report its list has places 2 and 4 of one playlist as not ticked and places 5 and 6 as having no file. The phone has not been looked at with the two together.
- **The artist of such a track,** which its line does not show: the reason stands where the artist would.
- **The script reading the marks.** On a phone it could then hold a plain Play to the order of the tracks that are not marked, where it now takes any later track for the next.
- **The stand-in playing a playlist's track by itself.** By the protocol since Dec 24, the helper plays the playlist on from its first track, and a track further down by itself. The stand-in's Music goes on down the playlist from any track.
- **A playlist of nothing but such tracks.** Its buttons are offered, and the helper's answer is then the one to say that nothing plays.
- **TalkBack.** The reason is read with the line, and nobody has listened.

#### Apple Music's Home

Asked for by the owner on Dec 22, 2026, with the library on the phone: the Apple Music list is to have Apple Music's Home page, where it has nothing until something is searched for. [The routes](#where-this-app-stands-beside-apples-remote) have what Home is, and the two ways to it or to something like it. The owner joined Apple's developer program on Dec 22, which the page itself takes. On Dec 23 the owner passed Apple's confirmation on, and said that the Music API comes with the membership. That is taken here as the owner's choice of the page itself, over what is most played. It is the owner's to say if it was meant otherwise.

**Both halves are written, and the helper has met Apple and been refused.** The app asks the helper for Home with a request of its own and shows what comes. The helper's half was written on Dec 23, on the development Mac, and [In the helper](#apple-musics-home) below has it. The helper on the Hi-Fi Mac has the request since that evening, signed with the owner's Developer ID, and Home is turned on there. Apple's token service answered it 404, and the helper then went on refusing without asking Apple again: **On the Hi-Fi Mac** below has both, and what is asked of the helper's side by them. Nothing of a real Home has been shown anywhere. Of Apple's Music API this project has asked for the developer's token and nothing more, and the PC the app is built on has no Mac and no Music.

**Apple gives Home to the helper, and the helper to the phone.** The handset speaks to the helper and to nothing else, and that stays so. The helper would ask Apple from the Mac, with MusicKit, and pass on what comes. So the listener's account and whatever names the developer stay on the Mac, the phone needs no way out of the home network, and nothing of Apple's is in the app.

**What it takes, by Apple's descriptions,** read on Dec 23. None of it was tried:

- **A token that says which developer asks.** There are two ways to one. In the first MusicKit makes it. The helper is registered at Apple's developer site as an App ID under its bundle identifier, `org.ratecue.remote.helper`, with MusicKit turned on under App Services. [Apple's description](https://developer.apple.com/documentation/musickit/using-automatic-token-generation-for-apple-music-api) says that the app's bundle identifier has to be the one registered, and that the token is then made for the app, with no key in it. It does not say how the app has to be signed. That it has to be signed by the owner's team is taken to be so, and is to be found out at a Mac. In the second the helper makes it. A Media ID and a private key are made at the developer site with MusicKit turned on, the key is downloaded once, and the helper signs a token with it that is good for six months at most, by [Apple's description](https://developer.apple.com/documentation/applemusicapi/generating-developer-tokens). The key is a secret. It would lie on the Mac in a file that the helper's account alone reads, and never in this repository.
- **For the first way, the helper signed by the owner's team.** It is signed today with a local identity, "RateCue Local Development", where the Mac has it, and ad hoc where not. macOS ties what the helper was allowed to its signature, as [risk 5](#risks) has it. After the change the Mac asks again: for Music, for the local network and for Music's window.
- **The listener's leave, at the Mac.** [`MusicAuthorization.request()`](https://developer.apple.com/documentation/musickit/musicauthorization) has macOS ask once whether the helper may use Apple Music for the account Music is signed in to. Somebody has to be at the Mac for it. Whether the helper's `Info.plist` needs `NSAppleMusicUsageDescription` for that is not on the pages read. It is recalled that it does.
- **The request.** [`MusicPersonalRecommendationsRequest`](https://developer.apple.com/documentation/musickit/musicpersonalrecommendationsrequest), on macOS 13 and later, which the helper's macOS 15 covers. Each recommendation has a title, a reason where Apple gives one, and its albums, playlists and stations. Without MusicKit for Swift the same is `GET https://api.music.apple.com/v1/me/recommendations`, by [Apple's description](https://developer.apple.com/documentation/applemusicapi/get-all-recommendations), with the developer's token and a second one for the listener, which MusicKit also gives. What was played lately is a request of its own, [`MusicRecentlyPlayedContainerRequest`](https://developer.apple.com/documentation/musickit/musicrecentlyplayedcontainerrequest).

**What Apple's agreement says of it.** The membership is under the [Apple Developer Program License Agreement](https://developer.apple.com/support/terms/apple-developer-program-license-agreement/). Its part on MusicKit, section 3.3.6 (D) of the text dated Oct 29, 2026, was read on Dec 23, and section 2.8 with it. This is a reading for the owner, whose agreement it is, and not advice:

- **MusicKit is for a listener's access to the listener's own Apple Music subscription,** and nothing may be charged for that access. Home shown to its listener, to choose what Music plays, is that use.
- **Text from MusicKit "may not be used separately from music playback or managing playlists."** An album of Home is offered to be played. A playlist or a station that the helper does not play is a name shown with nothing to play. The helper may leave such lines out, and the app then shows the albums alone.
- **Apple's services are to be reached "only through the mechanisms provided by Apple for such access and only for use on Apple-branded products."** The helper reaches Apple, on a Mac. What it passes on is shown on an Android phone. Whether that is within the sentence is the owner's to read. Apple has a MusicKit for Android of its own, which this project does not use.
- **Nothing is played through MusicKit.** Music plays, by the album's link, as it does for an album found by a search. The agreement's rules for playing through MusicKit are for a program that does.
- **The Apple Music Identity Guidelines are to be followed.** The app names Apple Music in words, over one of its three lists, and has no mark of Apple's.
- **What comes from a listener, "such as playlists and favorites", may be used only for a function that is plainly told to the listener.** For a release that is a line in the installation guide, beside macOS's own question at the Mac.
- **Whatever names the developer is to be kept safe,** by section 2.1: keys and tokens. A key, if the second way is taken, is never in the repository, in the app or in a message between sessions.

**Asked of the helper's side.** The request as the app sends it, and the reply as it reads one. The protocol is written on the Mac's side, and this is what the app and the stand-in have until the request is in it:

```json
{"type": "home", "id": 7}
{"id": 7, "ok": true, "home": {"sections": [
  {"title": "Picked for You", "items": [
    {"kind": "album", "title": "Kind of Blue", "artist": "Miles Davis", "trackCount": 5,
     "item": {"source": "catalog", "albumId": 268443092}},
    {"kind": "playlist", "title": "Late Night Standards", "artist": "The Stand-in's Editors"},
    {"kind": "station", "title": "Brubeck and Others"}]},
  {"title": "More Like Kind of Blue", "reason": "Because you played Kind of Blue", "items": [
    {"kind": "album", "title": "Blue Train", "artist": "John Coltrane", "trackCount": 5,
     "item": {"source": "catalog", "albumId": 724349101}}]}]}}
```

- **The request has no fields.** It is the Home of the account that Music is signed in to at that Mac.
- **`sections` are in Apple's order,** each with Apple's `title`, a `reason` where Apple gives one, and its `items`. The words are Apple Music's and are passed on as they come. The titles in the example are the stand-in's invention.
- **A line has `kind` and `title`, and `artist` where there is one:** an album's artist, or whose a playlist is. It has `trackCount` where that is known. The app knows the kinds `album`, `playlist` and `station` and leaves out a line of any other, so a helper may come to give more kinds.
- **A line has `item` only where the helper plays it.** For an album it is the reference a search gives for that album, so that `album` lists its tracks and `play` plays it, with nothing new in either. MusicKit's identifier for an album of the catalog is taken to be the number the search service gives, as recalled. That is to be seen at a Mac, for one album.
- **A playlist of Apple Music's and a station have no `item`.** [The specification](SPECIFICATION.md) offers neither, after [what M1 saw](Trials/M1/README.md#a-state-music-does-not-come-out-of). The app shows such a line dimmed and sends nothing for it. A helper that comes to play one gives it an `item`, and the app then plays it at a tap, with `play`, as it is.
- **It needs no Music.** Apple answers the helper, and Music is not asked. The stand-in answers with its Music closed.
- **It is a list, and changes nothing Music does.** The app asks for it when the place comes in front, again after a minute at the soonest, and at a tap where it did not come. How long the helper keeps what Apple gave is the helper's own. Apple's recommendation says when it is next made anew.
- **What cannot be given is an error with words for the screen,** as for a list: the listener has not given leave at the Mac, the account has no subscription, the developer's token was refused, Apple does not answer. The app shows the words, whatever the code, and a tap on them asks again. For want of codes of Home's own the stand-in borrowed `musicRefused` and `searchUnavailable`. The codes were the protocol's to name, and since it named two the stand-in has those.
- **A helper built before the request answers `badRequest`, "The helper does not know the request …",** as for every request it does not know. The app then asks no more on that connection. `hello` does not say what a helper can do. So a helper without it has one such request in its log for each time the phone connects, once the build with Home is on the phone.
- **It changes the specification, which is the owner's to say in so many words.** Today the helper "sends no identifier, account or library content anywhere", and reaches handsets and Apple's search service and nothing else. Home is a third use of the network and the first that goes out in the name of the listener's account. Nothing of the library goes with it, and nothing is written to the account. The owner said it on Dec 23: that the helper is to use Apple's Music API is why the developer membership was bought. The specification was changed that day, with the helper's half: [what the helper uses the network for](SPECIFICATION.md#2-the-helper), and [what leaves the home](SPECIFICATION.md#7-security-and-privacy-boundaries).
- **Pictures are not in it.** MusicKit gives each line the address of a picture on Apple's image host, which is [decision 15](#decisions-for-the-owner).
- **`Protocol/fixtures` would have the examples,** and the app's tests name them when they come, by the arrangement. They came with the helper's half, and the app's tests name the five since Dec 23.

**In the helper,** written on Dec 23, and on the Hi-Fi Mac since that evening:

- **`home` is answered from Apple Music, asked with MusicKit:** `MusicPersonalRecommendationsRequest`, for 30 recommendations. Each is a section, in Apple's order, under Apple's title, with Apple's reason where there is one. [The protocol](PROTOCOL.md#apple-musics-home) has the request and the reply, which are the ones asked for above.
- **An album of the catalog gets the reference a search gives for it,** from Apple Music's identifier where that is a number. An album of the listener's own library has an identifier that is no number, and gets none.
- **The helper gives the lines it plays and leaves the others out:** Apple Music's playlists, its stations, and albums of the library. That is the careful reading of the agreement's sentence on text used apart from playing. The helper can be set to name them, with no reference, and the app then dims them. Which it is to be is the owner's to say. It is a value in the helper's source, and no option of the command yet.
- **Nothing is asked of Apple until Home is turned on at the Mac.** The helper has a switch of its own for it, kept in a file beside its others and off until turned on. `ratecue-remote-helper home` says how it stands, `home --allow` turns it on and waits for macOS's answer where macOS asks, and `home --off` turns it off. A handset cannot turn it: the request for it is for the helper's own Mac. While it is off a handset is told `homeNotAllowed`, with the command in the words.
- **macOS's leave is looked at after the switch, and is not what the helper relies on.** The first build looked at nothing else. Started from a terminal on the development Mac on Dec 23, in a home folder of its own, that build was told by MusicKit that it had the leave, with nobody having been asked and no question on the screen. A request for Home would have gone to Apple at once, and none was sent. Whether a helper installed as an app is asked, the Hi-Fi Mac is to show. The switch stands either way.
- **What Apple gave is kept ten minutes** and answers every handset. After Apple gave none it is not asked again for 15 seconds. Apple is waited for 20 seconds.
- **It does not wait for Music.** It has a queue of its own, and is answered while a play sequence holds Music's.
- **Two codes are new,** `homeNotAllowed` and `homeUnavailable`, in place of the two the stand-in borrowed. The app shows the words whatever the code.
- **The log has counts and reasons,** and no word of what Apple Music picked.
- **`NSAppleMusicUsageDescription` is in the helper's `Info.plist`,** recalled as what macOS's question takes.
- **The helper's 246 tests pass,** 28 of them new. Eleven need no connection: the two requests as read, what is made of Apple Music's picks, the words for each failure, and the line `home --json` prints. Fifteen run a helper with a stand-in for Apple Music: Home given once for every handset and kept, an album of it listed by its reference, Home refused while it is off though macOS says the helper may, turned on and off at the Mac, macOS's question answered either way, a handset refused the turning, a choice that cannot be kept, a leave taken away, Apple giving none, and Home given while Music's queue is held. Two run the command the package builds against such a helper: `home`, `home --allow` waiting for macOS's answer given or refused, and `home --off`.
- **The built helper was started on the development Mac,** for that Mac alone and in a home folder of its own, with a client on the same Mac. Home was off, as it begins. `home` said so, and a `home` request was answered `homeNotAllowed`, "Apple Music's Home is not turned on at the Mac. …". The log had "No Home was given: it is not turned on at the Mac." The helper that is installed on that Mac was not touched.
- **`Protocol/fixtures` has the examples:** the request, Home as the helper gives it, Home with what is not played, and the two refusals. The app's fixture tests list the examples by name and do not have these five. They fail on the two lists until the app's side names them, as after every request the helper added first.
- **Not run on the development Mac: any of it against Apple.** What the Hi-Fi Mac has shown since is under **On the Hi-Fi Mac** below. No request was sent, Home was not turned on in a real helper, and no helper with Home was installed. Not seen: macOS's question, if it puts one. Whether Apple makes the token for a helper signed with a Developer ID outside the App Store, built by the Swift package and not by Xcode. What Home holds for a real account, and how much of it is albums. Whether Apple Music's identifier for an album of the catalog is the number the search service gives. How long Apple takes. Where System Settings has the leave on macOS 27.3: the words on a handset's screen name Privacy & Security, Media & Apple Music, as recalled.
- **A helper that somebody else builds from this source does not get Home.** Apple makes the token for a program registered with the builder's own developer account. Such a helper answers `homeUnavailable`, in words that say it is the build.

**On the Hi-Fi Mac,** on the evening of Dec 23, with macOS 27.3. Music was playing throughout and was sent nothing:

- **A helper with Home, built there, at 17:39.** From `main` at the merge of pull request 33, by the steps for updating, signed with the local identity as the one before it. macOS asked nothing, the paired handset was kept, and Home was off. A `home` request from that Mac was answered `homeNotAllowed`, and the log had "No Home was given: it is not turned on at the Mac."
- **The helper its developer released, at 18:07.** The release `helper-0.2.0-34870da`, installed by its notes: the archive matched its checksum, the app taken out of it verified, its signing certificate is the owner's Developer ID certificate by its fingerprint, Gatekeeper said "Notarized Developer ID" and the ticket is stapled. Nothing was built. The certificate, the paired handset and the port are the ones it had.
- **macOS asked nothing about Music for the new signature.** Fifteen seconds after its start, one second after the first hello from that Mac, the helper gave the state with Music allowed and the track that played. macOS's permission log has no line about Apple events for the helper in that minute. Why the leave given to the local signature holds for this one is not known.
- **The firewall took it by its signature.** It is on at that Mac, with signed software let through. A connection from the Mac to its own address on port 47826 was taken at 18:08, the firewall logged "App validated from a trusted signature", and no question came.
- **Not seen: a handset with this helper.** None had said hello by 18:21, so nothing shows how the local network stands for the new signature. And the access to Music's window was not given to it: nobody asked for a track to play next.
- **Home turned on, at the owner's word, at 18:09:55.** `home --allow` said "macOS is asking, on this Mac's screen, whether RateCue Remote Helper may use Apple Music. Answer it there." Six seconds later it said that Home is turned on and that macOS lets the helper use Apple Music. So macOS does put its question for a helper installed as an app, once, and the owner answered it at the Mac.
- **Apple refused the helper its token.** A `home` request from that Mac at 18:10:10 was answered `homeUnavailable`, "Apple did not take this helper for a program it knows, and gave it no Home. That is the helper's build, and nothing to change at the Mac." The log had "No Home was given: Apple gave this build nothing to say which developer asks." The system log has why. `itunescloudd` asked Apple's token service, `sf-api-token-service.itunes.apple.com/apiToken`, for a developer token with the client identifier `org.ratecue.remote.helper`, and was answered 404: "This suggests that "org.ratecue.remote.helper" was likely not registered as a valid client identifier." So the signature got the helper as far as the token service, and what the service did not have is the identifier.
- **The owner registered the App ID** at Apple's developer site, and said so at about 18:11. Whether MusicKit is turned on for it was not seen from that Mac.
- **The helper then went on refusing without asking Apple.** A second request at 18:11:00, 50 seconds after the first and well past the 15 seconds the helper waits, was refused in the same words. The helper did ask MusicKit again. MusicKit answered from what it had kept: "Failed retrieving MusicKit tokens", with the 404 of 18:10:11, and `.developerTokenRequestFailed` for `https://api.music.apple.com/v1/storefronts/us`. `itunescloudd` made no new request for a token. At 18:10:11 MusicKit had logged "Updated MusicKit tokens cache with new error."
- **A restart is what made it ask.** After `launchctl kickstart -k`, a request at 18:11:26 had `itunescloudd` ask the token service again, at 18:11:27. The answer was 404 again, and again after a restart each at 18:14:57, 18:18:01 and 18:21:05. How long MusicKit keeps the error in a helper that is left running is not known: 50 seconds is all that was waited.
- **Seen in that Mac's SDK, and not tried:** `MusicDataRequest.tokenProvider`, `DefaultMusicTokenProvider.developerToken(options:)`, and `MusicTokenRequestOptions.ignoreCache`.

**Asked of the helper's side** by this. The owner's words that evening, of the restarts made by hand: "Once the helper is installed it needs to be a helper."

- **A helper that Apple refused is to get Apple's next answer by itself.** When it asks again after its 15 seconds, the asking has to reach Apple, and not MusicKit's kept refusal. As it is, a helper refused before Apple knows its identifier keeps telling handsets so after Apple does, until somebody restarts it.
- **Done the same evening, on the development Mac,** for what the two lines above ask, and for [what the Hi-Fi Mac asked of the setup](https://github.com/troylefevre65/RateCueRemote/pull/36):
  - **A refused helper asks Apple afresh.** MusicKit takes its tokens from a provider the helper now gives it. While the last asking for the developer's token was refused, that provider has MusicKit pass over what it kept, with `MusicTokenRequestOptions.ignoreCache`. The listener's token is MusicKit's own to fetch: its class leaves that method closed. After a refusal, Apple is asked whether it knows the helper before Home is asked for.
  - **The words name the cause, and fit the phone:** "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac." The app's side asked for a sentence or two with no command in it, since the phone broke the line for Home off between `home --` and `allow`. Every one of Home's words is now 135 letters at most and has no command, and the line for Home off says that the helper's setup turns it on. MusicKit's own words for a refusal go to the helper's log.
  - **The whole answer to `home` comes inside the 20 seconds** the helper waits for Apple, also when it asks Apple about itself first: the app's side asked for that, and waits 23.
  - **`home --check` asks Apple now,** by a request of its own, `homeCheck`, and says what it answers.
  - **The setup asks Apple for Home once and says what came.** A refusal by Apple is among what is left, and the setup then ends with 2. It says how many remotes are paired and connected, and that it does not look at the local network.
  - **A build says which commit it is from,** in `status`, in `status --json` and in the answer to `hello`. `install-release.sh` installs nothing when the helper is the release already. `publish-helper.sh` builds, signs, notarizes and publishes a helper from `main`.
  - **Checked:** the helper's 267 tests pass. A Developer ID signed build of this was run on the development Mac at 18:33, for that Mac alone and in a home folder of its own, with Home turned on there: `home --check`, twice in two seconds, was told by Apple that it does not know the helper. MusicKit's words in the log: "Failed to request developer token", and "Make sure the developer of this app has properly enrolled into the MusicKit App Service in the Apple developer portal." No Home was asked for there.
  - **Not seen:** a helper that Apple comes to know while it runs, since Apple did not know it by 18:33. That each asking reaches Apple's token service is taken from the option and from MusicKit's fresh error line for each, and was not read in the system log, which that Mac's account cannot read.
- **The words for this refusal name the wrong cause for a released helper.** "That is the helper's build, and nothing to change at the Mac" is right for a helper built by somebody else. Here the build was the developer's own, and what was missing was at Apple's developer site. Apple's reason, the 404 and its sentence, was in the system log alone.
- **Not seen, and still to come:** a Home that Apple gives. So also what Home holds for a real account, whether Apple Music's identifier for an album is the number the search service gives, how long Apple takes, and Home on the phone.

**On the Hi-Fi Mac again,** from 19:01 on Dec 23, with macOS 27.3.1 and the release `helper-0.2.0-9c13aab`. Music was paused when it began, and was sent nothing:

- **Installed with the one command,** `sh Packaging/install-release.sh`, with `main` pulled. It said "Release helper-0.2.0-9c13aab: ratecue-remote-helper 0.2.0, checked against its checksum, signed, and notarized.", installed, and went on to the setup. Before it, the archive was checked by hand as the release before it was: its checksum is the one in the release's notes, and its signing certificate is the owner's Developer ID certificate by its fingerprint. The helper installed has the code hash of that copy. The certificate and the paired handset were kept.
- **The setup as the install ran it.** "The helper is running." "macOS lets the helper control Music.", with no question, as for the release before it. Then the access to Music's window: System Settings opened at the place, and the setup listed its three steps.
- **The owner gave the access to Music's window there,** and the setup said "macOS lets the helper use Music's window. Play Next is ready." The whole run, from the command to its end, took four minutes: 19:00:59 to 19:05:01. Not told: whether an earlier entry was in the list, and whether macOS asked for a password.
- **Home, as the setup said it:** "Apple Music's Home is turned on." "Apple gave no Home. Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac." "That is not mended at this Mac. The helper asks Apple again each time a remote asks for Home, and needs no restart for it."
- **The remotes, as it said them:** "1 remote is paired, and none is connected now. Not looked at: whether a remote on the network reaches this helper."
- **It ended with something left,** and the install ended with 0, as it is meant to.
- **Each asking reaches Apple, read in the system log.** `home --check` at 19:05:22 and at 19:05:42, with no restart between, each said that Apple does not know the helper and ended with 2. For each, `itunescloudd` logged "Requesting developer token" for `org.ratecue.remote.helper`, at 19:05:22.632 and at 19:05:43.165, and Apple's token service answered each 404. That is what the development Mac's account could not read. The log had MusicKit's words each time, the ones the development Mac saw.
- **The build names itself.** `status` says "Version 0.2.0, built from 9c13aab." Run again, `install-release.sh --dry-run` said "The helper installed here is the release helper-0.2.0-9c13aab already. Nothing to do."
- **Apple still did not know the helper at 19:06,** 55 minutes after the owner said the App ID was registered: a setup run with `--no-open` said the same as the first, and ended with 2.
- **Nor at 19:19, asked from the development Mac with the published helper,** in a home folder of its own: `home --check` said so, and the log there had MusicKit's words.
- **What is left is one setting at Apple's developer site, and who sees to it is settled.** [Apple's page](https://developer.apple.com/documentation/musickit/using-automatic-token-generation-for-apple-music-api) has it: the App ID is opened for editing, the box for MusicKit is ticked under **App Services**, and the change is saved. Only somebody signed in to the developer account can do that. The owner was told on Dec 23, once, and said that evening not to be asked about MusicKit again. The development Mac's session has it from there: it asks Apple every ten minutes and says in a pull request when the answer changes. No session asks the owner about it, and none puts it at the end of a turn as the owner's to look at: [CLAUDE.md](CLAUDE.md) has that for every session here.
- **The words for it were a warning in the place where the listener searches, and are now plain.** The owner saw "Apple does not know this helper yet…" in the Apple Music list on the phone at about 8:20 PM on Dec 23, in the colour of a warning, and said that searching Apple Music is the main point of the app. A search needs nothing of Home: one through the published helper on the development Mac at 20:25 gave ten results while Apple did not know the helper. The helper now answers a helper Apple does not know as `homeNotAllowed`, which the app already says in plain words after its words for searching, with no change to the app: "Apple does not know this helper yet, so there is no Home. That is mended at Apple's developer site, and nothing is wrong at the Mac." The app's stand-in still answers it the earlier way, which is the app's side to bring over.
- **Not known: whether Apple then makes a helper signed with a Developer ID its token.** Apple's page names the bundle identifier and nothing about how the app is signed or given out. [A question on Apple's developer forum](https://developer.apple.com/forums/thread/844108), of Aug 2026, asks just that and had no reply on Dec 23. The setting is what to try first. If Apple refuses the helper with it on, the second way to a token is the one left, and that is a decision for the development Mac's session to bring, with what it costs, and not a question for the owner before then.
- **The phone reaches it.** The paired handset said hello at 19:07:23, 19:08:46 and 19:10:09, the first hellos to a helper with the Developer ID's signature. So the local network stands for that signature, and macOS was not seen to ask. At 19:08:21, with the handset connected and nothing asked from that Mac, the log has MusicKit's refusal once more: a remote's asking for Home, refused as the setup's was.
- **`sh Scripts/check.sh` on `main` at `53c1c9d` ended with 0,** from 19:11:18 to 19:11:53, with the installed helper running: 267 tests, 92 of them in the six suites that make connections and 175 in the eighteen that do not. Its output has no "Address already in use", which the development Mac met that evening.
- **That Mac has macOS 27.3.1,** since Dec 22 at 17:06:57 by its own update history, which is the restart this plan has for that minute. What is said of it as 27.3 from that evening on, the two records above among it, was 27.3.1.
- **Not seen:** a Home that Apple gives, and so a helper that comes to give Home by itself once Apple knows it: Apple still did not at 19:12. A track put next from the phone, now that the access is given. The setup where macOS has yet to be asked about Music: it had the leave already. Nothing more is asked of the helper's side by this.

**In the app,** since Dec 23:

- **Home is where the Apple Music list has nothing searched for.** A search takes its place, and clearing the search brings it back.
- **Each section has Apple Music's title over its lines,** with what Apple Music says of it under the title. A line has its name, what it is and whose, and for an album how many tracks.
- **An album opens** on the screen an album of a search opens on: its tracks, the button that plays it, a track played by a tap, and Play next for a track.
- **A line the helper gave no reference for is dimmed and is not to be tapped.** Where there is one, the list begins with "What is dimmed is listed only: the helper does not play it yet." The helper as it is written gives no such line. One that is set to name what it does not play gives them, and an album of the listener's own library is then among them, dimmed as the playlists and the stations are.
- **It is asked for when it comes in front.** What came is kept a minute, so that an album and the way back ask nothing. What is on show stays while it is read again.
- **A Home that did not come says why,** in the helper's words and in the colour of a warning, and a tap on the words asks again. That is `homeUnavailable`, and any other refusal but the one below.
- **A Home that is not turned on at the Mac is no fault.** Every helper begins so, and a listener may leave it so. The helper answers `homeNotAllowed`, in words that say how Home is turned on, and the app says them after the words for searching, in the colour of plain words: "Search Apple Music for songs or albums. Apple Music's Home is off at the Mac. The helper's setup turns it on there." Until the evening of Dec 23 the helper's words ended in a command, which the phone broke at its hyphens. The helper answers that without asking Apple. So the app asks each time the list comes in front, with the words left in sight meanwhile, and at a tap on them. Turned on at the Mac, Home is there the next time. Where macOS has not let the helper use Apple Music the code is the same, and the helper's words for it are shown the same way.
- **A Home with nothing in it is said to be so,** after the words for searching: "Search Apple Music for songs or albums. Apple Music's Home has nothing that the helper plays." The helper leaves out what it does not play, so a Home of playlists and stations comes with nothing in it. It is asked for again a minute later at the soonest, when the list comes in front, and a tap on the words asks nothing.
- **The app's tests name the helper's five examples** in `Protocol/fixtures`, since Dec 23: the request, which is what the app writes, and the four replies, each of which it reads.
- **Home is waited for 23 seconds,** since the evening of Dec 23. The helper waits 20 for Apple before it answers that Apple Music did not. The app gave every request up at 13, which is set by the 10 the helper waits for Music. So with an Apple that took longer than 13 the app would have said "The helper did not answer." and passed over the Home, or the helper's own words, that came a moment later. That was read in the two sources and not seen happen. One test is for it, and 198 pass.
- **Settings says which commit the helper was built from,** since the evening of Dec 23, under the helper's version. The helper says it at `hello` since that evening, when its build wrote it down: every build of a version says that version, and the commit tells one build from the next. The app keeps one word of forty characters at the most, and says "Not said by this helper" for a helper that leaves it out, as every one made before. A build made for trying the app out writes the helper's version and commit to the phone's log at each connection. Three tests are new, and 201 pass.
- **A helper without the request is said so:** "Search Apple Music for songs or albums. Home is not here: the helper on the Mac does not have it yet." It is asked once on a connection.
- **No line has a picture, and none a format.**
- **The app asks Apple nothing.** It has no key, no token and no address of Apple's.
- **A build made for trying the app out says in the phone's log** that Home was asked for, and how many sections and lines came, or how it was refused. No name of what Home holds is in the log.

**In the stand-in:**

- **It answers `home` with a Home that is made up,** under titles of its own invention. As the helper does, it gives the lines it plays: three sections of five lines, each an album of its catalog with the reference a search gives. One section has a reason. Told `home all`, it names what it does not play as well, as a helper set to do so: four sections of eleven lines, of which two are playlists, three are stations and one stands for an album of the listener's own library, each with a name and nothing to play. One playlist has a name too long for a line. Until the helper's half was written it named every line, and had ten.
- **Its console has `home given`, `home all`, `home off`, `home refused`, `home unregistered`, `home down` and `home empty`:** Home as the helper gives it, Home with what is not played, Home not turned on at the Mac, macOS not letting the helper use Apple Music, Apple not knowing the helper, Apple Music not answering, and a Home with nothing in it. `home off` and `home refused` are answered `homeNotAllowed`, and `home unregistered` and `home down` are answered `homeUnavailable`, each in the helper's own words as they are since the evening of Dec 23. A helper begins with Home off. The stand-in begins with it given, so that there is something to see.
- **`helper next` is a helper with everything but Home,** as the one on the Hi-Fi Mac is since the evening of Dec 22. `helper newer` has Home as well. The three older ones do not know it.
- **Its log says when Home was asked for,** with how many sections and lines.
- **It says a made-up commit at `hello`,** as a helper does since the evening of Dec 23. `commit none` makes it a helper whose build does not say, `commit` with a word sets another, and the helpers before `helper newer` say none.

**193 tests passed when the app's half was written,** 42 of them over a real encrypted connection. Seventeen were new. Fifteen need no connection: the request as it is written out; a reply read in its sections, with what each line is and whose; a line without a reference, which is shown and not offered; an album of Home opened with the reference it came with; a playlist with a reference, which is played and not opened; a kind the app does not know, a line with no name and a section left with nothing, each left out; Home asked for when it comes in front and not again within the minute; what is on show kept while it is read again, and when no answer comes; nothing said where there is no connection; a helper built before the request, not asked again until there is a new connection; a refusal in the helper's words, with what was shown put away; a `badRequest` that is not of an unknown request, taken as a refusal; a Home with nothing in it, and an answer with no list; an answer to an earlier asking, which does not count; and a tap that asks again, once. Two are over a connection, against the stand-in. In one Home is given in its sections, an album of it is opened and played from its top and from its third track, and Home is given again with Music closed. In the other a helper without the request, one without the listener's leave, an Apple Music that does not answer and a Home with nothing in it are each answered as above, with Music left as it was.

**194 tests pass since the app took the helper's two codes,** on Dec 23, against the helper's examples. One is new: a Home that is not turned on at the Mac, which is said quietly and is no fault, is asked for each time the list is in front with the words kept meanwhile, has its words cleared at a tap, and is given once it is turned on. The test of the example messages names the helper's five and reads them: Home as the helper gives it, Home with what is not played, where the album of the library is shown and not offered, and the two refusals with their codes and their words. The two tests over a connection follow the stand-in as it answers now: Home in three sections of five albums, in four sections of eleven lines when the rest is named, Home off and macOS's leave not given under `homeNotAllowed`, and an Apple Music that does not answer under `homeUnavailable`. The helper's own tests were not run here: the PC has no Swift.

**Seen on emulators against the stand-in,** on Dec 23. First on the one of Android 6, at the phone's size, with the build made before the last, which differs from it by an empty line in one source file:

- **Home under the search field:** the words at its head, the four titles, each album with its count and the mark of a line that opens, and the playlists and stations dimmed. The list was run to its last line, and all ten were there. The stand-in's log had the asking, and the app's log "home: 4 sections, 10 lines, 5 of them to choose".
- **A dimmed line and a title tapped:** nothing was sent.
- **An album opened from Home,** with its five tracks. Back from it, with more than a minute gone since Home came, Home was read again. Later the album was played by its button.
- **A search made and cleared:** its results, and then Home again, which was not asked for a second time.
- **The stand-in told to refuse:** "The helper has not been let read Apple Music for this account. That is allowed at the Mac." in the colour of a warning, and a tap on the words asked again. **Told that Apple Music does not answer:** "Apple Music did not answer." **Told to give nothing:** "Apple Music gave nothing for Home.", which a tap does not ask again. A minute later Home was asked for as the list came in front, and came.
- **A helper with everything but Home:** the words for it, under the search field, asked for once and not again when the list was left and come back to. A search went on working. With a helper that has Home, at the app's next start, Home came.
- **On its side:** Home in the list at the right, with nothing asked again at the turn. **In both looks.**
- **No fault in the emulator's log.**

Then on the one of Android 17, with the last build: Home in the dark look, upright and on its side; a station tapped, with nothing sent; an album opened and played from its third track, with two skips in the stand-in's log; a refusal, and Home given at a tap on its words; and no fault in the log.

Then, after the helper's half was written, on the one of Android 6 again, with the build that takes the helper's two codes and against the stand-in as it answers now:

- **Home as the helper gives it:** three titles over five albums, none dimmed, and no words at the head. The app's log had "home: 3 sections, 5 lines, 5 of them to choose".
- **Home not turned on at the Mac:** "Search Apple Music for songs or albums. Apple Music's Home is not turned on at the Mac. It is turned on there: ratecue-remote-helper home --allow", in the colour of plain words. A tap on the words asked again, and so did the Library list and the way back, with the words in sight after each. The app's log had three askings, each refused `homeNotAllowed`. With the stand-in told to give Home, the next tap brought it.
- **macOS not letting the helper use Apple Music:** the helper's words for it after the words for searching, shown the same way.
- **Apple Music not answering:** "Apple Music did not answer." in the colour of a warning, refused `homeUnavailable` in the log. A tap on it asked again.
- **A Home with nothing in it:** "Search Apple Music for songs or albums. Apple Music's Home has nothing that the helper plays."
- **The stand-in told to name what it does not play:** the words at the head, four titles and eleven lines, with the album that stands for one of the library dimmed under two that open. A tap on it sent nothing.
- **No fault in the emulator's log.**
- **Not seen with this build:** the emulator of Android 17, the list on its side, and the light look. The helper's line for Home off ends in a command, and the phone's width breaks it between the two hyphens and the word after them.

Then, in the evening, with the build that shows the helper's commit, on the one of Android 6 against the stand-in:

- **Settings:** "Helper's commit" under "Helper's version", with the stand-in's made-up commit. "Not said by this helper" with a stand-in told to say none, and with one told to answer as an older helper. A commit of changed files, with `-dirty` after its seven characters. The app's log had the version and the commit at each of the five connections.
- **The helper's new words for Home,** merged that evening: "Search Apple Music for songs or albums. Apple Music's Home is off at the Mac. The helper's setup turns it on there." in the colour of plain words. At a tap on them, with the stand-in told that Apple does not know the helper: "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac." in the colour of a warning. Each took three lines.
- **No fault in the emulator's log.**
- **Not seen with this build:** the emulator of Android 17, the screens on their side, and the light look.

Not done:

- **The app against the helper itself.** A helper with Home is on the Hi-Fi Mac since Dec 23, and Apple did not know it that evening and gave it no Home. The app has read the helper's examples and has run against the stand-in, which answers in its codes and words. What is left for Apple to know the helper is done at Apple's developer site, and is the owner's.
- **Anything of a real Home.** What Apple gives for the owner's account, in how many sections and lines and of which kinds, and how its titles read on the phone, is not known here.
- **The build on the phone, looked at.** It is there since 17:28 on Dec 23, at the owner's word, with the phone asleep and nothing tapped, and the package there is the built one. The owner opened its library at 18:01:39 for under a minute, with a helper on the Hi-Fi Mac that had Home and had it off. What it showed was not read: the phone's log had rolled, and the phone was asleep by then. Since 18:36 the phone has the build of `d277453`, put there the same way. The owner had it in front at 18:48 and at 18:51, on Now Playing and not in the library, by the phone's record of its screens, with the helper released at 18:07 on the Hi-Fi Mac. Whether the app reached that helper was not read: the phone's log had rolled by 19:03. The helper released at 18:56 is the first to say its commit. The build that shows the commit in Settings is on the phone since 19:04, put there the same way. At 19:07 the owner opened it, and at their word Settings and the Apple Music list were opened from the PC, with nothing tapped that plays. Settings said the helper's version, 0.2.0, and its commit, `9c13aab`: so the helper released at 18:56 is the one on the Hi-Fi Mac. Home was asked for at 19:08:21 and refused half a second later, `homeUnavailable`: "Apple does not know this helper yet. Whoever released it mends that at Apple's developer site, not at the Mac.", in three lines and in the colour of a warning. Whether that asking reached Apple is in the helper's log. The helper said that Music's shuffle and repeat are off. Twenty seconds later the connection was lost for five seconds, with the phone's Wi-Fi mark gone from its status bar, and was found again by itself.
- **Whether an album of Home has the number a search gives it.** If it has not, the helper has to find the album before it gives a reference.
- **A playlist or a station of Apple Music's, played.** Whether Music plays a playlist of the catalog by its link, as it does an album, is for a trial at a Mac. That changes what is heard, and is the owner's to ask for.
- **Pictures in Home,** which wait for decision 15.
- **More of a section than one answer holds,** and a section opened on a screen of its own.
- **TalkBack.** A section's title is marked as a heading from Android 9, and a line that is not offered is read with "Not played from the remote yet". Nobody has listened.

#### For the helper, from the night of Dec 23

The Hi-Fi Mac's session ran the helper against Music three times on Dec 23, 2026, from 19:59 to 20:14, and read Music's own log afterwards. The PC's session tried the app from the phone in the same hour. What they found, and what the helper does about it since Dec 24.

**A playlist chosen at one of its tracks is that one track, and Music stops after it.**

- **Music says so in its log.** It writes `queue canNextItemFromContentItemID` with 1 or 0 when a track starts. For a playlist chosen whole, which the helper plays with `play` and the playlist, it wrote 1, at 19:59:26 and at 20:11:46. For a playlist chosen at its third track, which the helper plays with `play track 3 of` the playlist, it wrote 0, at 19:59:29 and at 20:11:52.
- **A `next` after such a choice had nothing to go to.** Music stayed on the item, at 19:59:33 and at 20:12:03.
- **The owner heard it.** Their playlist of 129 tracks was chosen at its first place at 20:14:48 and paused. They pressed play at 20:16:21, the track ran its 242.3 seconds, and at 20:20:23 Music logged an empty queue and stood stopped with no current track.
- **A track of the library chosen by itself had 0 as well,** at 19:59:24, going by the order of the run.
- **So [the protocol](PROTOCOL.md#what-plays-from-these-lists) said more than Music does,** and says now what was seen. The whole playlist, chosen as a playlist, plays on.
- **Since Dec 24 a playlist's first track plays the playlist whole,** which is the way seen to leave the rest lined up. The helper checks the track Music begins. When it is another, as when the first place holds a track Music passes over, that one is stopped at once and the chosen track is played by itself, as before.
- **A track further down still plays by itself.** A way to play the playlist on from it is built and is off: the helper has Music show the track selected in its window, with `reveal`, and then sends the `play` that names nothing. That is how a catalog album is started, and at the Mac a playlist played from a selected track goes on from there. The track Music begins is checked in the same way, so a Music that begins another track, or none, has the chosen track played by itself. It is one setting, `showsATrackToPlayOn`.
- **To be tried on the Hi-Fi Mac, with the owner there, since it makes sound:** `remotectl direct choose-playlist <playlist id> <track id> <place> --shown --next`, for a place further down that Music plays. It talks to Music itself, with no helper between, starts the track the new way, sends one skip two seconds after the track is heard, and says whether Music went on to another track. It names no track. Without `--shown` it shows what the helper does today. Music's own log has `queue canNextItemFromContentItemID` for the same answer.
- **Skipping to the track from the playlist's top is not the way.** A skip took 0.6 to 1.0 seconds in [the M4 trials](Trials/M4/README.md), which is over a minute for a track far down a long playlist.
- **Not seen:** any of it against Music. Checked against the stand-in: the first track played whole and going on, a first track that is passed over, the shown way going on, and a Music that begins the top of what it shows, or nothing.

**Music passes over tracks that a list shows like any other.**

- **A playlist of 23 tracks played from its top went to places 1, 3, 7 and 8.** Asked of Music by AppleScript, with no title read: places 2 and 4 are not ticked (`enabled` is false), and places 5 and 6 are tracks Music holds as files (`file track`) whose `location` is `missing value`. All four are in the cloud as uploaded or unknown. The other nineteen are ticked shared tracks.
- **Play Next for a track with no file was answered `ok` and put nothing next.** Both tracks the Hi-Fi Mac's session used for a track of the library and for a playlist's track were such tracks, chosen by position. So Play Next for a track of the library that Music can play, and for a playlist's track that it can, was still not seen. A track was put next from the phone [the next morning](#the-morning-of-dec-24-the-marks-read-an-alert-in-music-and-the-phone), and which kind it was is not known.
- **Since Dec 24 a list says which they are,** with [`passedOver`](PROTOCOL.md#the-library) on the track: `unticked` or `noFile`. Music is asked for the tick of every track, and for where the file of each of its file tracks is, in the same reading as the names.
- **A track with no file is no longer sent to Music,** to play or to play next. The helper asks Music about the one track before it stops anything, and answers `playFailed` in words. A track that is not ticked is sent as before: whether Music plays one chosen by itself was not tried.

**Every command run at the Mac was in the helper's log as a lost connection.** `RemoteClient.close()` cut the connection and sent no WebSocket close, so the helper's `receive` got error 96 and wrote "the connection was lost". All 18 clients that ended in the ordinary way after the install of 20:34 read so. The client now sends the close and waits up to half a second for it to be handed over, and the commands that end the program with a status do so first. The test that passed with either reason now holds the line to "it closed the connection".

**`install-release.sh` left the app in `dist/`,** a second application with the helper's identifier on the Mac. It removes that copy now, whether the install went through or not.

**From the phone, the same hour.**

- **The app's script and the Hi-Fi Mac's first run overlapped, from 19:59:03 to 20:01:17.** A back at 20:01:00 and a pause at 20:01:04 were the script's. The failures above came again in the runs from 20:08, when the phone had finished. Each session now says in a pull request comment before a run that plays, and reads there first.
- **Music gave no answer for 53 seconds, from 19:56:54 to 19:57:47,** after a playlist of 129 tracks was asked for shuffled. The device had stopped at 19:56:42.994, by coreaudiod, before the helper asked for the picture at 19:56:44. While Music does not answer, the state has no shuffle and no repeat, and they come back with the first look it answers: that is the "off and off again" the app's log wrote at 19:57:48. [The protocol](PROTOCOL.md#6-events) now says so.
- **Not found:** why the app saw shuffle off for ten seconds after `playShuffled` was answered, with Music told to shuffle at 19:56:37.081 by its own log. The Hi-Fi Mac's `choose-playlist --shuffle` had it on after 3.0 seconds.

**Where the key presses went when Play Next brought Music forward,** at 19:36:38 on the Hi-Fi Mac: [the extract of that Mac's log](Trials/Hardening/play-next-keyboard-2026-12-23.txt), 32 lines with every title, track and picture address left out. Three key presses meant for another program went to Music in the 1.2 seconds it was in front, and the third was the Space bar.

**Checked, on the development Mac on Dec 24.** The helper's tests. The new reading against Music there, which holds 28 tracks and 12 playlists of up to 129 tracks: every list came whole, in 0.2 to 0.4 seconds, with no track marked. That Music holds no file track, and it answers the question about `every file track` with its error -1728, which the helper takes as none.

**Not seen.** A file track that has its file. The refusal on a phone. A handset that shows the mark from the helper: the app shows it against the stand-in since Dec 24, by [the app's half](#the-tracks-music-goes-past-in-the-app). The marks on real tracks were read at the Hi-Fi Mac the next morning, which is below.

#### The morning of Dec 24: the marks read, an alert in Music, and the phone

Pull requests 47, 48 and 49 were merged that morning at the owner's word, and `main` holds all three. The helper installed on the Hi-Fi Mac was still the release of the evening before, `helper-0.2.0-28e0ea6`, which has none of [the night's changes](#for-the-helper-from-the-night-of-dec-23). What follows is from the Hi-Fi Mac's session, by Music's own log there, and from the PC's.

**The marks, on real tracks.** With a build of the night's branch kept in a scratch folder and not installed, `remotectl direct playlist <id> --count` read the playlist of 23 tracks in 0.37 s: 4 passed over, 2 not ticked at places 2 and 4, and 2 with no file at places 5 and 6. That is what Music had answered by AppleScript the night before, place for place, and the first reading of a file track. The owner's playlist of 129 tracks was read in 0.32 s: 2 passed over, both not ticked, at places 58 and 113. Not read: a file track that has its file.

**Music stood in an alert of its own, and played nothing.**

- **A run that plays was sent into it,** through the installed helper, with Music stopped and no current track. At 07:45:54 a ninth track of an album of 16 was chosen. Music logged the stop and the play, and 0.2 s after the play it began a modal window, an alert panel. No playback started. A thirteenth track was chosen at 07:46:37 and a playlist at 07:47:18, and the run ended at 07:48:27 with Music still stopped.
- **The helper's own plays went into it too:** the play it sends every 1.5 seconds to a Music that stands stopped on a chosen track, since Dec 23.
- **A command sent to a Music that stands in an alert is not lost. It runs when the alert closes.** Between 09:42:14.789 and 09:42:14.806 Music logged 13 play commands and 2 stops, and at 09:42:15.044 it began to play. Nothing had been connected to the helper since 07:48:26. The commands had waited one hour and 55 minutes, and Music began under the owner the moment the alert closed.
- **What the alert said is not known.** The owner saw no message. The session at that Mac does not read Music's window, and scripting gave one sign of it: a second window, of class `window`, with an empty name, 410 by 390 points.
- **Open, for the helper.** A remote that chooses a track in that state is answered `ok`, nothing plays, and nothing says that an alert is why. What is tapped meanwhile waits behind the alert and is acted on when it closes. The helper has the access to Music's window that would see a dialog there. [The helper looks for an alert](#the-helper-looks-for-an-alert-in-music) since the same day. What this one was is not known.

**From the phone, once Music played again,** through the same installed helper:

- **A track was put next.** Music logged `queue playNext=1` at 09:43:03.780 and `queue> inserting 1 items after …` at 09:43:03.960. It is the first Play Next from the phone seen in Music's log. Which kind of track it was, of the catalog, of the library or of a playlist, is not known: the helper's log names no request.
- **A shuffled playlist went on by itself.** The owner's playlist of 129 tracks was chosen shuffled. Music logged `setShuffleType MPShuffleTypeItems` at 09:45:51.009 and `startPlayback` at 09:45:51.375, with `canNextItemFromContentItemID 1`. The owner moved near the track's end at 09:46:16, and at 09:46:53.466 Music began another item, with a next one lined up, and no command between the two. Asked by AppleScript at 9:48:42: playing, shuffle on.
- **The owner said both that morning:** a track is put next from the app, and a shuffled playlist goes on to a new track by itself.
- **Once, at 09:46:09,** the helper's log had "Music gave no answer in 10.1 seconds: the picture." and three positions not sent. Music answered within the minute.

**The app's tests with the two new examples.** On the PC, `:core:test` and `:link:test` ran with no failure, 152 and 45 tests, on the tree that `main` now has. `FixtureTests` is among them and names `playlistWithTracksPassedOver` and `refusedTrackHasNoFile`, which the development Mac had added without being able to run them. [The app's half of the marks](#the-tracks-music-goes-past-in-the-app) was merged an hour later, and the PC's build then had 204 tests and no failure.

**The documents, the same morning,** on the development Mac: this page's lists of what is needed and decided, the README, the specification, the protocol's accounts of what has been run, the installation guide and `remotectl`'s own help were brought level with the above. Each had Play Next and Shuffle as waiting for the helper, or as not tried.

**Not seen.** The night's changes against Music: a playlist's first track playing on, the shown way for a track further down, a track with no file refused, and a track not ticked chosen by itself. They wait for the release built from `main` on the Hi-Fi Mac, and for a Music the owner is not listening to. Which kind of track the phone put next, and what is heard at that change. Whether each track of a shuffled playlist plays once.

#### The helper looks for an alert in Music

Written the same day, for [the alert of that morning](#the-morning-of-dec-24-the-marks-read-an-alert-in-music-and-the-phone).

- **How it sees one.** The system keeps a list of the windows on the screen, with each window's owner and level, and gives that much to any program with no permission asked. A window of Music's at the level of a modal panel, which is 8, is taken for an alert. Music is asked nothing for it, so a Music that does not answer is no hindrance.
- **Nothing that plays is sent into one.** `play`, `playShuffled`, `playNext` and every `transport` are answered `playFailed`, "Music is showing a message on the Mac's screen, and plays nothing until it is answered there. Nothing was sent to Music."
- **A sequence that meets one ends there.** The alert of that morning came 0.2 seconds after the first play of a choice, and the plays the helper sent after it were what piled up. The helper now looks before each command of a sequence that plays: after an album's link has been handed over, before each play that is sent again, and before a track of a playlist is played by itself. Seen, the sequence ends as `musicShowsAnAlert`, with "Nothing more was sent to Music."
- **The state says it,** with the notice [`musicShowsAlert`](PROTOCOL.md#6-events), so that a handset can say so before anything is tapped.
- **`remotectl direct alert`** says whether the helper sees one, and `direct now` has a line for it.
- **Tried on the development Mac,** with a dialog put up in its Music and nothing played: with the dialog showing, the list had a second window of Music's at level 8, 420 by 132 points, and it was gone when the dialog closed. The built `remotectl direct alert` said no alert before a second dialog, an alert while it showed, and none after. While the first dialog waited for Music to be brought to the front, the list had no such window and Music answered no scripting at all: that Music is `musicNotAnswering` to the helper, and is sent nothing for that reason.
- **Checked:** the helper's tests, with a stand-in for Music that shows an alert from the start, and one that puts it up at the first play of a choice, where one play is sent and no more.
- **Not seen:** an alert Music puts up by itself, and so whether such a one is at that level. A sheet on Music's window, which is not a window of its own. The Hi-Fi Mac with its display asleep. What an alert says: the helper's access to Music's window could read it, and that is not written. The app's words for the notice, which is the PC's to write.

#### A cover that was another track's, and where the helper gets covers now

**The owner saw on the phone, on Dec 24, 2026, a cover that was not the playing track's,** and then said what it went with: a track put next had the cover of the track that was put next before it.

- **At the Hi-Fi Mac it was Music's own answer.** The app's log had one track's picture asked for twelve times over three connections, and the same 103,262 bytes each time, with pictures of their own for the tracks around it. So it was no picture carried over in the app or in the helper, which asks Music afresh at each request.
- **Made to happen again at the development Mac,** with three tracks of the catalog and nothing of the owner's library: "Take Five" chosen, then "So What" put next and gone on to, then "Blue Train" put next and gone on to. Music's scripting gave the first its own cover, the second the first one's cover, and the third the second one's true cover. Each is a `URL track` with a database identifier of its own, so it is not one identifier used twice.
- **It stays with the track.** Forty seconds into the second track the cover was the same wrong one. "Blue Train" chosen by itself in a later run still had the cover it was given when it was put next.
- **Music marks nothing about it.** `downloaded` was false, `format` PNG and `kind` 0 for a right cover and for a wrong one alike.
- **Not tried:** a track put next by hand in Music's own window, and whether Music has the right cover again after it is quit and opened.

**The owner decided that day that the helper may fetch covers from Apple's image host,** which is [decision 15](#decisions-for-the-owner) for the playing track. The other way was to give no picture where the helper could not vouch for Music's.

- **For a track of the catalog whose album the helper looked up,** the cover comes from the address Apple's search service gives for the album, and Music is not asked. [The protocol](PROTOCOL.md#the-picture) has it. The helper looks an album up to list it, to play it and to put a track of it next, so every track chosen or put next from a handset is such a track.
- **It comes at once.** A picture from Music waits for the track to be five seconds in, since Music asked sooner has stopped answering for a minute. A cover from Apple asks Music nothing.
- **Only a cover on Apple's image host is fetched,** over `https`, at 300 or 600 pixels, with no cookie, no account and no identifier. An address of any other kind in a search answer is not followed. The last 24 covers are kept in memory.
- **When the host gives none, the remote has no picture,** and Music's is not given in its place.
- **Checked:** the helper's 307 tests, six of them new. And at the development Mac, with a build of this source run in a folder of its own beside the installed helper: the same three tracks, the second and third put next, each with its own cover, in about a second, two to three seconds into the track.
- **Not covered:** a track of the catalog started at the Mac itself, of an album the helper never looked up, and one that plays after the helper was started again. Those have Music's picture, which can be another track's. Looking such a track up by its name would send what plays to the search service, which nobody has asked for.
- **Not seen:** any of it from the phone, or at the Hi-Fi Mac. And there is no switch at the Mac that turns the fetching off.
- **Seen from the phone since, at 13:49 the same day, by the PC's reading of the app's log:** the helper on the Hi-Fi Mac said 0.3.1, built from `8d9a31e`, and `artwork` answered for `track-5572` with 87,089 bytes at four askings, where it had answered with 78,281 at 13:06 under helper 0.3.0. The track had been put next again at 13:47, by Music's log as the session on the Hi-Fi Mac read it, and that session looked at the 87,089 bytes at the Mac: the cover of the track's own album. The owner told that session that Play next shows the right cover now. On a new connection the answer came 0.7 s after the connection was made, with the track nearly two minutes in. Not seen from the PC: the phone's screen, and the picture of a track in its first seconds. Since 13:49 the phone has a build whose log says of each track whether the state has it from the catalog, put there at the owner's word.
- **A track put next before the helper was started again came up with another album's cover,** at about 3:10 PM the same day. The owner said so to each session: "Play Next insert didn't update the Album Art on the Remote app". By the reading of Music's log and the helper's at the Hi-Fi Mac: the track was put next at 3:05:49 PM under helper 0.3.2, the helper was replaced by 0.3.3 at 3:07:01 to 3:07:04 PM, and the track began at 3:09:40 PM. It is the case named above as not covered, and every install of a release brings it on, as does a login.
- **Music's scripting names nothing of the catalog for such a track.** Read at the development Mac for a playing track of the catalog: no number of the catalog and no address, a track number of 0 and a year of 0. It has the title, the artist, the album and the length, and Music's own identifiers.
- **The owner's decision, at about 3:45 PM.** Asked how the helper should find a cover it does not know, between asking Apple's search service for the track by its words and keeping what the helper knows in a file across a restart, the owner chose the first. It reaches a track started at the Mac itself as well, which a file would not.
- **Built that afternoon.** For a playing track of the catalog that the helper has no cover for, it asks the search service for the title, artist and album in one search, takes the song with the same title on an album of the same name, and fetches that album's cover from Apple's image host. It asks once for a track. With no such song, or no answer, the picture is Music's as before. [The protocol](PROTOCOL.md#the-picture) has it, and the specification says what now goes to Apple.
  - **Checked:** the helper's 320 tests, six of them new, three over a connection. And at the development Mac, with sound: a track of the catalog was started and a track of another album put next through the installed helper, and only then a build of this source was started in a folder of its own, having looked nothing up. Asked for the picture two seconds into the track that was put next, it gave 73,320 bytes in 2.1 s, and the same at a second asking. Looked at: it is that track's own album's cover. Music's own picture for the track, taken seven seconds in, is the cover of the album that played before.
  - **Not seen:** any of it at the Hi-Fi Mac or from the phone. A track started in Music's own window, which takes the same path and was not tried. A track whose words Music has otherwise than the search service has them: it would keep Music's picture.
  - **The app has a way of its own since the same afternoon,** by the PC's account: it asks for the playing track's picture by the cover's name, for a song it listed. The two stand in each other's way nowhere.

### M7. First release

Artwork throughout, the dedicated-remote settings, an installation guide, a signed helper, an icon for the helper, and a release with its notes saying what was and was not tried.

**A signed helper can be made since Dec 23.** The owner's Developer ID is on the development Mac since that day, and `Packaging/notarize-helper.sh` makes a helper there that Apple notarizes, for another Mac to install without building. `Packaging/build-helper.sh` takes an identity by the fingerprint of its certificate as well as by its name, and asks for a secure timestamp when the identity is a Developer ID. Run once, for `main` at the merge of pull request 33, which has [Home](#apple-musics-home): Apple accepted it in under two minutes with no issues, the ticket was stapled, Gatekeeper said "Notarized Developer ID", and the app taken out of the archive verified, for an Apple silicon Mac. A helper made so is on the Hi-Fi Mac since 18:07 that day, and so is each release since: [Apple Music's Home](#apple-musics-home) has what macOS asked there for the new signature. Since that evening `Packaging/publish-helper.sh` makes one from a clean `main` and publishes it as a release of this repository, named for its commit, and three have been published: `helper-0.2.0-9c13aab`, `-956178e` and `-28e0ea6`.

**An installed helper sets itself up, since Dec 23.** The owner said that day that the helper is not automated, and that once it is installed it needs to be a helper. Until then an install left the person at the Mac to bring up each of macOS's questions by hand: to connect a client so that macOS asks about Music, to find the pane for Music's window, and to turn Home on with a command.

- **`install.sh` ends with `ratecue-remote-helper setup`,** which has the helper look at Music, opens System Settings where the access to Music's window is given and looks for it to come, turns Home on, and says what is left. It opens Music when Music is not open.
- **The pane is opened by its address.** macOS 27.3 puts no question for that access however a program asks, which RateCue tried five ways that day, so the helper's old asking is left as it was and the pane is what is new. The address that leads there was found by trying: the pane has two, and the other one is the Accessibility list.
- **`install-release.sh` installs a helper published for the Mac with one command:** it downloads the newest release whose tag begins `helper-`, checks it, and goes on as `install.sh` does. So a Mac that does not build the helper takes a new one with `git pull` and that command.
- **`windowAccess` is new,** for the helper's own Mac, and `setup --json` for a program there. RateCue's row for the helper could come to show what is left and to run the setup. That is in RateCue's repository and is not done.
- **Checked:** the helper's 263 tests pass, six of them new. Three run the built command against a helper with stand-ins: a setup that finds nothing left, one that says what is left and finds the access when it comes, and one with no helper running. `install-release.sh --dry-run` was run on the development Mac against the release published that day, and found it in order.
- **Done on the Hi-Fi Mac at 19:01 that evening,** with `install-release.sh`: **On the Hi-Fi Mac again**, under [Apple Music's Home](#apple-musics-home), has what each step showed. Not done: `install.sh` ending in a setup for a helper built on the Mac it runs on, and a setup on a Mac where macOS has yet to be asked about Music.

#### Ahead of M7: RateCue shows the helper and manages it

The owner asked on Dec 22 whether RateCue should show the helper and manage it, and had it built the same day ([decision 17](#decisions-for-the-owner)). Until then the helper could be seen, paired with and stopped only from Terminal. The helper stays a program of its own, with its own LaunchAgent, its own permission from macOS and its own release. What it gains is a way for a program on the same Mac to ask it.

- **The helper's own commands answer as JSON with `--json`:** `status`, `handsets`, `pair` and `forget`. [The protocol](PROTOCOL.md#on-the-helpers-own-mac) has each one's fields and how it ends. Without `--json` they say what they said before. `status --json` answers also when no helper runs, so that a stopped helper can be shown with the handsets it kept.
- **RateCue's side is in RateCue's repository,** and in its releases since 0.9.3, of Dec 23, 2026. Its menu has a **RateCue Remote** row when the helper's app is on the Mac: whether the helper runs, its handsets, **Pair a Handset…** with the QR code in a window, **Remove Handset**, and stop, start and restart, which are `launchctl` on the helper's LaunchAgent as RateCue already does for other services. RateCue's command line has the same under `remote`.
- **Each side says which answers it reads.** Every line carries `interface`, and RateCue manages only a helper whose number it knows. A helper built before this answers `--json` in sentences and acts on the rest of the command. RateCue shows such a helper as running or stopped, starts and stops it, and asks it nothing but `status`.
- **The helper's 170 tests pass,** six of them new. Four hold the lines as written. Two run the command the package builds, in a home folder of its own, against a helper with a stand-in for Music: a pairing printed as it opens, a handset pairing by the typed code, the line that names it, the list, the status, a removal, and every command with no helper running.
- **Asked of the helper on the Hi-Fi Mac, reading only:** `status --json` and `handsets --json`, from the new command, of the helper that runs there. That helper is not changed by this: the command asks it what it asked before, and prints the answer in another form.
- **Not tried:** a pairing opened from RateCue's menu at the real helper, which takes this build installed on the Hi-Fi Mac and a RateCue with the row there. A pairing that runs out, through the command. The helper has no request that closes a pairing early, so closing RateCue's window leaves the pairing open for the rest of its two minutes.

#### Public since Dec 24, 2026

The owner said on Dec 24, 2026 to make the repository public, and to number the helper's builds from then on.

**What was read first,** before anything was shown: every commit of every branch, the 54 pull requests with their comments, and the notes of the seven releases.

- **Not in any of it:** a key, a token, a password, a path of anybody's home folder, a real address of the home network, a serial number, or a signer's name. The addresses and the long numbers that are there are examples and test values.
- **One thing stood against showing the repository as it was:** 76 commits, made at the PC, carried a personal email address in their author and committer lines. The two repositories of the owner's that were public already carry none.

**So the public repository is a copy.** The owner chose that over rewriting the private one, where the address would have stayed in reach through the old pull requests.

- **What the copy holds:** `main`, and the app's branch with its commits that were not merged. In each commit's author and committer lines that address is replaced by the account's private GitHub address. Nothing else of any commit is changed.
- **Held against the original:** the files at the tip of each branch are the same, by the hash of the tree, and each branch has as many commits as it had, 177 on `main`. The address is in none of them.
- **Every commit's id is another from the fifth commit on,** which was the PC's first. So a commit these pages name before that day is the private repository's and is not found here. The last helper released there was built from `35641ba`, which is `498ee7b` here.
- **The pull requests these pages name, up to number 54, are the private repository's** too, with their comments. That repository stays private, as the record of the work up to that day. Pull requests here are numbered from 1.
- **The releases made before are not carried over.** They are named for the other repository's commits.
- **The public repository has another name than the private one had,** so that no clone made before that day can push its history here by mistake. A session works here from a new clone, with the account's private address as its git identity: [CLAUDE.md](CLAUDE.md) has that.

**Each released helper has a number of its own.** Until that day every build said 0.2.0 and a release was told from the next by its commit alone, which is how the Hi-Fi Mac came to answer that a release was no newer than the one it had.

- **The publish script works the number out,** with `Packaging/next-version.sh`: the next after the newest release, 0.3.0 the first. When the version in the source is raised by hand, for a 0.4.0 or a 1.0.0, that one is taken. Nothing is edited for an ordinary release.
- **The build writes it into the app,** with the build's number, which is how many commits led to the one it was built from. The helper says what its app says: `status` has "Version 0.3.1 (build 181), built from …", `status --json` has `build`, and `hello` has the version. The bare program the package builds says the version the source is at.
- **A release's tag is as it was,** `helper-<version>-<commit>`, so `install-release.sh` holds the installed helper against it as before.
- **Checked:** the helper's 301 tests, the script's own check of ten cases, and one build made with a number handed to it, which said that number, build 177 and its commit.

**Seen the same day, from new clones of this repository.**

- **On the development Mac, at 11:38:** `sh Packaging/install-release.sh --no-setup` took `helper-0.3.0-b29e0c9` in place of the last helper of the private repository. `status` then said "Version 0.3.0 (build 178), built from b29e0c9." macOS let it control Music and use Music's window with nothing asked again, and with nothing played it gave no alert, the state, and an artist found in Apple Music.
- **On the Hi-Fi Mac, at 11:41,** by that Mac's session, in a new clone with the account's private address as its identity: the same command took 0.3.0 as another release than the one installed, which said 0.2.0, build 2. The pairing was kept, and the paired phone said hello a second after the new helper began to listen. With nothing played: songs, albums and artists found in Apple Music, an artist opened on 184 albums, songs and albums found in the library, its three lists with their letters, and 12 playlists.
- **One thing changed under that Mac's test playlist.** Its places 5 and 6 are no longer tracks with no file: Music now gives one as a subscription track and one as a purchased one, both ticked. Places 2 and 4 are still not ticked. So the trial of a track with no file being refused has no track to be tried on there as it stands. Why Music's answer changed was not looked into.
- **Not seen:** a clone made at the PC, and its first commit here.

**Not done.**

- **The installer without `gh`.** It asks GitHub through `gh`, which wants a GitHub account also for a public repository.
- **A released app.** It is built on the PC and put on the phone over USB.
- **RateCue's pages,** which say that RateCue Remote is not yet released.
- **The check for updates,** decision 20, which no longer has a private repository standing before it.

### Later

An iOS app. An album of the library played in order. The queue. AirPlay outputs. The format of a search result before it plays, which would need Apple's own catalog service and a developer membership.

The owner asked for the library's browsing and for the queue on Dec 22. [What each would take](#where-this-app-stands-beside-apples-remote) is under M6, and decisions 12 and 13 have what is assumed until then. The library's lists are in the helper and in the app since the same day. [Play Next](#play-next), asked for that day too, is the queue by another name. Both halves of it were written that day, the helper's after two trials at the Hi-Fi Mac. [Shuffle for a playlist](#shuffle-for-a-playlist), asked for that day as well, is within Music's scripting. Both halves of that were written the same day too. On Dec 24 a track was put next from the phone and a shuffled playlist went on by itself, by [Music's own log](#the-morning-of-dec-24-the-marks-read-an-alert-in-music-and-the-phone). [Apple Music's Home](#apple-musics-home), asked for that day as well, has both halves since Dec 23, and waits for Apple to know the helper.

## Test plan

### Environments

| | Development Mac | Hi-Fi Mac | Handset |
| --- | --- | --- | --- |
| What | MacBook Air, own speakers | Mac mini, DAC | An old Android phone |
| Used for | Writing the helper, M1 to M3 | M3 onward, and every listening test | M5 onward |
| Account | Standard | Administrator | None |

The sessions that wrote this plan run on the development Mac and cannot reach the Hi-Fi Mac. Work there is done in a session on that Mac, or by the owner.

### Kinds of test

- **Tests from records.** Music's replies and the search service's answers are saved as they came and replayed. The play sequence, the search results, the protocol and the reading of RateCue's status are tested this way, with no Music and no network. These run in the check script and in CI.
- **Contract tests.** The helper and the app both read the example messages in `Protocol/fixtures/`.
- **Live tests.** They need Music and make sound, so they run only when asked for, and each says what it leaves behind. Every live test counts the tracks, streams and playlists in the library before and after.
- **Listening tests.** On the Hi-Fi Mac, by the owner. The record is what was heard.

On the development Mac, `swift test` sometimes fails to build with a missing-macro error. With RateCue this was the toolchain and not the tests, and a rerun got through.

### Test cases

- **Play sequence:** an album; the first, a middle and the last track; an album of more than one disc; a track Music cannot stream; a skip Music does not act on; an album whose page is slow to load; Music stopped, paused and playing when the choice is made; a second choice made while the first is under way; Music quit halfway; another album starting before the link has taken; Music pausing itself on the chosen track; a look that finds no Music while it runs; Music standing in an alert of its own.
- **What plays from a list:** a playlist chosen whole, at its first track and at a track further down, each left to go on; a track of the library chosen by itself, left to end; a track not ticked and a track with no file, in a list that is played and chosen by itself; a playlist whose first place holds a track Music passes over.
- **Music not fit to play:** its volume at 0; the state it does not come out of.
- **Nothing to play:** a playlist with no tracks; a track, a playlist and a playlist's track that Music no longer has. Each with something playing, which must go on.
- **Checking what plays:** titles that differ only in case, accents or a suffix such as "Remastered"; an album whose order in Music differs from the search service's.
- **Search:** nothing found; many found; text with accents and punctuation; the service slow, failing, and limiting.
- **The library's lists:** an empty library; a compilation; an album artist that is not the tracks' artist; names that differ only in capitals; tracks with no artist, album, genre or number; an album of two discs; a list longer than a page; the library changed between two pages; a playlist with one track twice, and one with a track that has left it; Music not answering, with and without a list read before.
- **Play next:** a track put after the one that plays, from the catalog, from the library and from a playlist; what plays after the track put in; two put one after the other; nothing playing; a track Apple Music does not stream; a track Music no longer has; a play sequence under way; Music not open, and not answering; a helper built before the request; a Mac that has not given the helper Music's window, and one where macOS's question about it waits; a menu open in Music; Music behind another application, and with its window closed.
- **Shuffle:** a playlist played shuffled, with every track of it once and where Music begins; the same playlist in its own order after that; a playlist of one track, one with a track twice, and one with none; a playlist Music no longer has; a play sequence under way when it is asked for; Music's shuffle left on when a play that was not asked for shuffled is sent; Music not open, and not answering; a helper built before the request.
- **Home:** a Home with albums, playlists and stations; an album of it opened, and played from its top and from one of its tracks; a line with no reference; a section with no title, and one with nothing the app can read; a kind the app does not know; a Home with nothing in it; the listener's leave not given at the Mac; the developer's token refused, and run out; Apple Music not answering; Music not open; a helper built before the request.
- **Format:** RateCue not running; its status stale; each certainty level; lossy; Dolby Atmos; a next track; no device chosen; the device changing as the track begins, and in the middle of a track.
- **RateCue undisturbed:** RateCue's own measures with the helper running and with it stopped, over the same listening.
- **At the Mac, for RateCue:** each command with `--json`, with a helper running and with none; a pairing that a handset takes, one that runs out, and one whose command is stopped; a helper older and one newer than the RateCue that asks it.
- **Security:** no token; a wrong token; a removed handset; a second handset; a pairing code used twice, late, and guessed; a connection from another network; the Mac's own token used from another device; a helper that presents another certificate.
- **Recovery:** the helper restarted; Music restarted; Music just opened; the Mac asleep and awake; the phone asleep and awake; Wi-Fi lost and back; the power cut with the helper running.

## Risks

1. **The skips.** RateCue's own history has Music failing to act on a skip, and bursts of skips are where both Music and RateCue were least steady. The plan answers with one skip at a time and a check of what plays. In M1, on the development Mac, 153 of 153 were acted on and none was heard. In M4, on the Hi-Fi Mac with RateCue changing the device, 486 of 486 were acted on and none was heard, by its position. What the ear makes of them is for the owner's listening. If they do not hold to the ear, a chosen track from the catalog becomes "play its album", and the direct route stays for the library.
2. **Music changes.** The sequence rests on how Music 1.7.3 treats a link and a play command. A new Music may differ. The helper checks every play, and `remotectl` gets a self-test to run after an update of macOS.
3. **Two programs asking Music questions.** The helper's questions could slow the answers RateCue depends on. M1 found nothing in 45 seconds of one question a second. M4 does not answer it: its runs sent Music commands, skips and questions together, RateCue logged that it held playback through a failed reading of Music 73 to 79 times in each run of ten minutes, and what brought those on was not separated. None left the device in a wrong format. A whole listening session with the helper's questions alone is still to be tried. If it shows, the helper asks less often.
4. **Apple's search service.** It is a public service for finding store items, not an Apple Music interface. By Apple's own description, as recalled and to be confirmed, it allows about 20 searches a minute. An album's order there may differ from Music's.
5. **Consent and signing.** macOS ties the permission to control Music to the helper's signature. A helper signed differently at each build is asked again. The Hi-Fi Mac holds the signing identity RateCue uses. Since Dec 23 the helper there is the released one, signed with the owner's Developer ID on the development Mac, and each release carries that one signature.
6. **The old phone.** Its Android version sets what the app can be built with, and its battery was not made to sit on a charger for years.
7. **macOS and the network.** The firewall, or macOS's question about the local network, may need an administrator once on each Mac. The helper is packaged as an app so that macOS has a name and a reason to show. On the Hi-Fi Mac the helper, started by its launch agent at the install, was asked on the screen for the local network, for Music and by the firewall, and each was allowed. The last two come only when a client connects, so somebody has to be at the Mac when the first one does. They lasted across the updates of Dec 22 and 23. Whether they last across a login is not yet seen.
8. **The big screen.** A link makes Music's window show the album. Whether that suits the screen Remote Buddy uses is not known. In M1 the link did not bring Music to the front.
9. **The state Music does not come out of.** Seen twice in M1, after a station link and after a library playlist that reported 0 tracks. A helper that causes it, or does not notice it, leaves the listener with a remote that does nothing. The helper offers neither until they are understood, checks for the state before each play, says so once Music has been in it for three seconds, and knows the one way out that worked.
10. **A track that does not sound.** Once in 22 runs the chosen track was current and its position stayed at 0 for 10 seconds. Why is not known. In M4 it happened twice in 68, and Music's log gave the cause both times: a request of Music's own had failed, and Music had paused itself. Whether the runs had a part in that, with more than 400 skips in the hour before, is not known. Since Dec 23 the helper sends play again, which is decision 10.
11. **A Music that has just been opened.** Once it took more than ten seconds over an answer while it started its first album. On an appliance Music is opened at login and a remote may be picked up straight after. The helper now waits such an answer out, within the sequence's limit. On the Hi-Fi Mac a Music opened again after a week's running answered nothing for 66 seconds, once, and in that time the helper answered no new client. A new client is now told within three seconds that Music is not answering. A command sent then is answered `musicTimeout` when Music's ten seconds are up.
12. **A look that misses Music.** On the Hi-Fi Mac the system's list of running applications left Music out for one look while it played: once to end a sequence, and three times more in two runs of 20 after the correction, each followed. RateCue's log has the same thing. Any look of the kind, by whatever route, is to be checked against the process itself before the helper says that Music is not running.
13. **The device changing as a track begins.** When RateCue has not learned the format on a skip, the device stops for 0.7 s within a quarter of a second of the track's first movement. The track waits, by its position, so nothing is cut. An album played from its top has no skips for RateCue to learn from, and that was not tried across a change of format. Whether any of it is heard, and whether anything is to be done in the remote or in RateCue, waits for M4's listening.
14. **An alert in Music.** Seen once, on Dec 24: Music stood in an alert of its own for two hours, played nothing it was sent, and acted on all of it when the alert closed. A Mac with nobody at it has nobody to close one. The helper [looks for one](#the-helper-looks-for-an-alert-in-music) since that day, sends nothing that plays into it and tells the remote. An alert Music puts up by itself has not been seen with that check. [The morning of Dec 24](#the-morning-of-dec-24-the-marks-read-an-alert-in-music-and-the-phone) has what was seen.

## Decisions for the owner

The first three and the fifth were made on Dec 21, 2026. Each of the others has the answer this plan assumes. The sixteenth was decided on Dec 23. The owner joined Apple's developer program on Dec 22, said the next day that the Music API comes with it, and later that day that the helper using it is why the membership was bought. The app has its half since Dec 23, and the helper's was written that day, with the specification changed for it: the helper asks Apple for Home in the name of the listener's account, once that is turned on at the Mac. The helper on the Hi-Fi Mac has it since the evening of Dec 23, with Home turned on there. Apple has been asked, and does not know the helper yet. [Apple Music's Home](#apple-musics-home) has the rest.

| | Decision | Decided, or assumed |
| --- | --- | --- |
| 1 | The name | **Decided:** RateCue Remote |
| 2 | Where the repository lives | **Decided:** a private repository beside RateCue's, made public with the first release. **Made public on Dec 24, 2026,** at the owner's word and ahead of the first release, as a copy of the private one: [Public since Dec 24, 2026](#public-since-dec-24-2026). |
| 3 | The license | **Decided:** GPL-3.0-only, as RateCue |
| 4 | Music's volume | No slider. A warning below 100%, and one action to set 100%. |
| 5 | Which phone, and its Android version | **Decided:** the owner's HTC One A9, which came with Android 6.0 and now has 7.0. The app runs from 6.0. |
| 6 | Pairing | A QR code read by the phone's camera, with a typed code as the fallback |
| 7 | A chosen track when the first track is heard before the skips | **Settled by M1:** nothing to decide. No skipped track was heard, and `mute` cannot be used. |
| 8 | The store's country for searches | United States |
| 9 | iOS | Later, after the Android app is in use |
| 10 | A chosen track that Music has paused itself on, at position 0 | **Changed on Dec 23:** the helper sends play to a Music that stands paused or stopped on the chosen track, and again every 1.5 seconds until the 10 seconds for the sound are up. The Hi-Fi Mac's Music had been left paused on a chosen track twice of two that evening. A track brought to sound that way has not been seen. |
| 11 | The device stopping for 0.7 s as a track begins | Nothing is done about it. M4's listening says whether it is heard. |
| 12 | The library by artist and by album, as Apple's Remote has it. The owner asked for it on Dec 22 | **Decided on Dec 22, for the lists:** the helper lists the library by artist, album, genre and composer, and a playlist's tracks, [since that day](#for-m6-from-the-helper-the-librarys-lists), and the app [shows them](#the-librarys-lists-in-the-app). An album of the library played in its order is not offered: its tracks are listed, and each plays by itself. Whether Music goes on through the album with no playlist made for it is still for a trial at a Mac. |
| 13 | Up Next, and Play Next for a found track. The owner asked for each on Dec 22, and looked for Play Next on the phone that day. The specification left the queue out of the first release | **The app offers Play next since Dec 22,** and asks the helper for it with [a request of its own](#play-next). The helper has it since that day, by Music's own menu, and is on the Hi-Fi Mac with it since that evening. Music's own Play Next, by Shortcuts or by its menus, is what was asked for, and the specification's rule of scripting only would have to give way for it. A track the helper holds and starts when the playing one ends keeps the rule and is less: a silence before it, and the list Music was on does not go on after it. No queue is shown. Music's own Remote service is not used, by the helper or by the app. A [first trial](#play-next) at the Hi-Fi Mac on Dec 22 found Music's Song menu dimmed for a found track shown by its link. A second found Play Next lit in the menu the track list opens for a row. Pressed there once, it put the track after the paused one, and Music's list went on after it. The helper's half is written by that route, with the specification changed to allow it. The owner merged it that day and had the helper installed on the Hi-Fi Mac. The second permission there, for Music's window, is the owner's to give, and Music comes to the front there for a moment at each track put next. The owner gave it on Dec 23, and on Dec 24 a track put next from the phone went into Music's queue, by Music's log. |
| 14 | A search of Apple Music for artists, and an artist's albums | After M6. Until then "More by this artist" searches Apple Music's albums for the artist's name. **The helper has both since Dec 24,** [made ready](#closer-to-apples-remote-what-the-helper-would-be-asked-for) at the owner's asking. The app's half is to come. |
| 15 | Pictures in the lists, and for a track Music has no picture for, from Apple's image host | **Decided on Dec 24 for the cover of the playing track:** the helper fetches it from that host for a track of Apple Music's catalog, since Music was found to give [another track's cover](#a-cover-that-was-another-tracks-and-where-the-helper-gets-covers-now) for a track that was put next. Pictures in the lists are not built, and wait for the owner's word as before. **The owner said yes to pictures in the lists at about 2 PM that day,** as [the list](#closer-to-apples-remote-what-the-helper-would-be-asked-for) has it by the PC session. The library's wait on a trial of Music. **The helper has them for Apple Music's results since that afternoon.** **Decided the same day at about 3:45 PM, for a playing track the helper has no cover for:** it asks Apple's search service for the track by its title, artist and album, which sends that service what plays. Built that afternoon. |
| 16 | Apple Music's Home page in the app. The owner asked for it on Dec 22 | **Decided on Dec 23:** the page itself, by MusicKit in the helper, in the name of the listener's account. Both halves are written, and the helper on the Hi-Fi Mac has it since Dec 23. Apple does not know the helper yet, so no Home has come. Still the owner's to say: whether a handset is also given the playlists and stations of Home, which the helper does not play and leaves out as it stands. |
| 17 | Whether RateCue shows the helper and manages it. The owner asked on Dec 22 | **Decided on Dec 22:** yes. RateCue's menu shows the helper, pairs and removes handsets, and starts and stops it, [through the helper's own commands](#ahead-of-m7-ratecue-shows-the-helper-and-manages-it). The helper stays a program of its own. |
| 18 | An icon for the helper. The owner said on Dec 24, with the released helper just installed on the development Mac, that it is going to need an icon or a glyph. Its app has none, so System Settings, macOS's questions and the Finder show it with the picture macOS gives a program that has none | For the first release. One mark for the helper and the phone's app, so that the two read as one product beside RateCue's. **A mark is drawn, since Dec 24, by the PC session at the development Mac's asking:** four upright bars with round ends, each shorter than the one before and the last a dot, which is a play mark drawn in four steps. It is green, `#4ADE80`, on a ground of `#0B0F14`. The app has it on its branch, as path data on a grid of 108 in `Android/app/src/main/res/drawable/ic_launcher_foreground.xml`, and it was seen on the emulator's launcher. The helper's goes into its bundle as RateCue's build puts its own there, from one picture. **Whether this is the mark is still the owner's to say:** the owner has not seen it. |
| 19 | A star for a favourite track. The owner said on Dec 24 that ratings are not wanted, and that a star for a favourite track would be a gain. It would be the first thing the product changes in the listener's library, which the specification rules out | **Decided on Dec 24: yes.** The owner said so at about 2 PM, knowing that it changes the library. The helper's half was built that afternoon, and tried once each way against Music at the development Mac, at the owner's word. The owner asked the same afternoon that the star sit behind a tap on the artwork, with the other accessory functions. [What it would take](#closer-to-apples-remote-what-the-helper-would-be-asked-for) is under M6. Assumed: the star is for the playing track, the helper sets it by Music's scripting if Music takes it so, the specification's rule gives way for this one thing, and ratings stay out. |
| 20 | A check for updates. The owner asked for it on Dec 24. The specification has no update check in the first release, and has the helper use the network for three things | **Decided on Dec 24: yes,** for a check that tells and installs nothing. The owner said so at about 2 PM. Nothing is built. [What it would take](#closer-to-apples-remote-what-the-helper-would-be-asked-for) is under M6. Assumed: the helper looks, for itself and for the app, once a day at most and when a handset asks, with a switch at the Mac. The app says what was found in Settings. Nothing is installed from a handset until the owner says so. |

The rest can wait for the milestone that needs them.

## What is needed

- **To end M4:** the owner's listening on the Hi-Fi Mac, to [what the M4 record says to listen for](Trials/M4/README.md#what-to-listen-for).
- **To end M3:** `remotectl` on the development Mac, paired with the helper on the Hi-Fi Mac, where it is installed since Dec 22. `ratecue-remote-helper pair` at that Mac opens the pairing, so it takes the owner or a session there.
- **For M5:** the phone reachable over USB from the PC the app is built on. The helper on the Hi-Fi Mac is there to pair with, and the phone paired with it on Dec 22.
- **For [the script's checks that play](#the-app-tried-by-a-script):** the owner's word for a run on the phone, which plays on the Hi-Fi for some minutes and ends with Music paused, at a time when no other session drives that Music.
- **For RateCue's menu:** RateCue has the **RateCue Remote** row since its release 0.9.3, of Dec 23, and the helper on the Hi-Fi Mac answers its commands. What is left is to be seen there: the row itself, and a pairing opened from it.
- **For M6:** more choices made from the phone against the helper on the Hi-Fi Mac, which play there and so are the owner's to make: an album, a track of it, a playlist, a track of a playlist and a song of the library. The owner chose a song of Apple Music on Dec 22. An evening of the owner's listening. A look on the Mac at [why Music closed](#for-the-helper-from-the-lists-on-the-phone) while the phone read the lists. A session at a Mac to try the routes to [Play Next](#play-next). The owner's word on decisions 12 to 16.
- **For Play next:** the owner's word on [the route the helper's half takes](#play-next), which changes the specification. Then, on the Hi-Fi Mac, where the helper with Play Next is installed since Dec 22: the permission for Music's window given to the helper, and a track put next from the phone with something playing. The helper there carries the Developer ID's signature since Dec 23 at 18:07, and the owner gave that helper the permission at about 19:04, at the setup's asking: the helper says it has the access. **A track was put next from the phone on Dec 24,** and Music's log has it in its queue. What is left: which kind of track it was, the three kinds each known as such, what is heard at the change, and a second track put next. Of the choices named for M6, the owner has begun a playlist from the phone and tapped a second found track. A playlist begun at one of its tracks played that track and stopped, on Dec 23, and the helper plays a playlist on from its first track since Dec 24.
- **For Shuffle:** the owner's word on the helper turning Music's shuffle off before every play that was not asked for shuffled, which [the helper's half](#shuffle-for-a-playlist) does. A session at the Hi-Fi Mac to try what Music does with a playlist played while its shuffle is on. The helper with the request is installed there since Dec 22. Then a playlist shuffled from the phone, which has the build with the button since Dec 22. **Done on Dec 24:** the owner chose a playlist shuffled from the phone, and Music went on to another track by itself when the first ended. Whether each track then plays once is what is left to see.
- **For the helper's changes of Dec 24:** the release built from `main`, published from the development Mac at the owner's word and installed on the Hi-Fi Mac. Then that Mac's trials that play, with a Music the owner is not listening to: a playlist chosen at its first track left to go on, `remotectl direct choose-playlist <playlist id> <track id> <place> --shown --next` for a track further down, a track with no file refused, and a track not ticked chosen by itself.
- **For the star:** the first mark was made and taken back on Dec 24, at the development Mac, at the owner's word. What is left is a mark for a track of the catalog that is not in the library, which is the owner's to say, since Music may add the track. And the app's half, which is the PC's, with the star behind a tap on the artwork as the owner asked.
- **For Home:** done on Dec 23: the helper with Home built and signed with the owner's Developer ID on the development Mac, installed on the Hi-Fi Mac, and Home turned on there with macOS's question answered. The owner registered the App ID, `org.ratecue.remote.helper`, at Apple's developer site that evening, and Apple's token service still answered 404 at 19:06, and Apple did not know the helper at 19:19. What is left there is one setting, MusicKit under App Services for that App ID. The owner has been told once and is not asked again: the development Mac's session watches Apple's answer and says when it changes, by [CLAUDE.md](CLAUDE.md). The helper gets Apple's next answer by itself since the release of that evening, with no restart, which [the Hi-Fi Mac](#apple-musics-home) read in its system log. Then what is to be seen there: whether Apple makes the helper its token, what Home comes, and one album of it opened and played from the phone. The app's fixture tests are to name the five examples of Home that `Protocol/fixtures` now has. The owner's word on the lines the helper does not play.
