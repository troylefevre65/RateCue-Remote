# Hardening: the helper on a Mac with nobody at it

The scripts that tried the helper as an appliance, and what they gave on the development Mac. [The plan](../../PLAN.md#hardening-for-a-mac-with-nobody-at-it) says what was found and what was changed. This page is for running the same again, above all on the Hi-Fi Mac, where none of it has been run.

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

## What they gave on the development Mac

| Run | Result |
| --- | --- |
| 900 connections, three batches of 300, Music stopped | None failed. Memory 27, 26 and 23 MB after each batch, as Activity Monitor counts it, and 40 MB resident. About 17 ms of processor a connection. |
| Twenty minutes, Music stopped | [`record-soak.txt`](record-soak.txt). None of 120 requests failed. Memory 19 MB at every minute, 34.1 to 34.4 MB resident, 27 open files throughout, 2.15 s of processor: 0.18% of a core. |
| Held still for 60 seconds | The helper logged `The helper was not running for 60 seconds. 2 connections kept, to be checked.` The client stayed connected and was told of the next change. |
| Two clients watching | Both were told the album was playing. |
| Music quit and opened again | The client was told Music was not running. Asked to play, the helper answered `musicNotRunning` and Music stayed closed. An album chosen 6 seconds after Music opened played. |

Before the changes the plan describes, the same run of Music quitting showed two faults: for a moment the client was told Music was "not responding", and an album chosen 12 seconds after Music opened was reported as failed while Music went on to play it.

## Not run

- **Any of it on the Hi-Fi Mac,** with the helper started by its launch agent.
- **Real sleep.** `held-still.sh` stops the helper and not the network under it.
- **A listener that fails,** which nothing here brings about.
- **`soak.sh` with Music playing,** when the helper asks Music a question a second, and for hours.
