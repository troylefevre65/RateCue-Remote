#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""When the audio device changed format, against when the chosen track was reached and when its
position first moved. This is where the M4 record's figures about the device come from.

It reads two things and nothing else:

- the system's log, cut down to Music's commands and the audio device's stops and starts
  (`../logs/system-*.txt`; the README beside this folder has the command that made them);
- the trial records (`../record-*.json`), for each item's seconds from the play command to sound.

Run it from anywhere, with no arguments, to go over the five runs of Dec 21, 2026:

    python3 Trials/M4/tools/device_timing.py

Or name the logs and the records of other runs, the records in the order they were played:

    python3 device_timing.py --logs a.txt b.txt --runs first=record-a.json second=record-b.json
"""
import argparse
import glob
import json
import os
import re
import statistics

HERE = os.path.dirname(os.path.abspath(__file__))
TRIALS = os.path.dirname(HERE)
RUNS = ["pilot=record-pilot.json", "first=record-tracks.json", "link=record-link.json",
        "second=record-tracks-2.json", "third=record-tracks-3.json"]

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("--logs", nargs="+", default=sorted(glob.glob(os.path.join(TRIALS, "logs", "system-*.txt"))))
parser.add_argument("--runs", nargs="+", default=RUNS, help="name=record.json, in the order played")
parser.add_argument("--context", default=None, help="the device's IO context in coreaudiod's lines; the one with the most stops if not given")
args = parser.parse_args()


def seconds(match):
    return int(match[1]) * 3600 + int(match[2]) * 60 + float(match[3])


# Every line of interest, as (seconds of the day, kind, detail).
STAMP = re.compile(r"\d{4}-\d\d-\d\d (\d\d):(\d\d):(\d\d\.\d+) +\S+ +(\w+)\[")
lines = []
for path in args.logs:
    with open(path, errors="replace") as log:
        lines += [line for line in log if STAMP.match(line)]

# The device's context is the one that stops most often: Music's output on the device.
stops = {}
for line in lines:
    found = re.search(r"IO Stopped Context (\d+) after", line)
    if found:
        stops[found[1]] = stops.get(found[1], 0) + 1
context = args.context or max(stops, key=stops.get)

events = []
for line in lines:
    stamp = STAMP.match(line)
    at, process = seconds(stamp), stamp[4]
    if process == "Music":
        if "cmd> stop command (ae_Stop)" in line: events.append((at, "stop", None))
        elif "play> cmd> play command" in line: events.append((at, "play", None))
        elif "mpc> cmd> startPlayback" in line: events.append((at, "started", None))
        elif "play> cmd> skipNext command" in line: events.append((at, "skip", None))
        elif "cmd> pause command (ae_Pause)" in line: events.append((at, "pause", None))
    elif process == "coreaudiod":
        if "_StartIO(" in line and "succeeded" in line and f"Context {context} " in line:
            events.append((at, "on", None))
        elif f"IO Stopped Context {context} " in line:
            events.append((at, "off", int(re.search(r"after (\d+) frames", line)[1])))
        elif "Created node -Output" in line:
            # Written straight after a stop that changes the device's format, with the new sample rate.
            events.append((at, "node", int(re.search(r"sample rate = (\d+)", line)[1])))
events.sort(key=lambda event: event[0])

# One item of a trial: from the stop that follows the pause that ended the item before, or that
# follows 15 seconds with no command, since an item that did not play is not paused at its end.
COMMANDS = ("stop", "play", "skip", "pause", "started")
items, current, after_pause, last_command = [], None, True, 0.0
for event in events:
    quiet = event[0] - last_command > 15
    if event[1] in COMMANDS:
        last_command = event[0]
    if event[1] == "stop" and (after_pause or quiet):
        if current:
            items.append(current)
        current, after_pause = [event], False
        continue
    if current is None:
        continue
    current.append(event)
    if event[1] == "pause":
        after_pause = True
if current:
    items.append(current)
# A run ends with a stop of its own, which would otherwise begin the next run's first item.
trimmed = []
for item in items:
    commands = [event for event in item if event[1] in COMMANDS]
    cut = 0
    for before, after in zip(commands, commands[1:]):
        if after[0] - before[0] > 30:
            cut = after[0]
    if cut:
        item = [event for event in item if event[0] >= cut - 0.5]
    if any(event[1] == "play" for event in item):
        trimmed.append(item)
items = trimmed

records = []
for run in args.runs:
    name, path = run.split("=", 1)
    path = path if os.path.isabs(path) or os.path.exists(path) else os.path.join(TRIALS, path)
    with open(path) as record:
        records += [(name, result) for result in json.load(record)["results"]]
if len(records) != len(items):
    raise SystemExit(f"The records have {len(records)} items and the logs {len(items)}: they are not of the same runs.")

by_run = {}
for (name, result), item in zip(records, items):
    outcome = result.get("outcome") or {}
    stops_at = [event[0] for event in item if event[1] == "stop"]
    plays_at = [event[0] for event in item if event[1] == "play"]
    skips_at = [event[0] for event in item if event[1] == "skip"]
    started_at = [event[0] for event in item if event[1] == "started"]
    ended = ([event[0] for event in item if event[1] == "pause"] or [item[-1][0]])[-1]
    # The sequence counts its seconds to sound from the play that follows its last stop.
    first_play = min(at for at in plays_at if at > stops_at[-1])
    # The chosen track is reached by the last skip, or by the start of playback when there is none.
    reached = skips_at[-1] if skips_at else min(at for at in started_at if at >= first_play - 0.05)
    moved = first_play + outcome["secondsToSound"] if outcome.get("secondsToSound") is not None else None

    changes = []   # (device stopped, device running again, new sample rate)
    for at, kind, detail in item:
        if kind != "node":
            continue
        off = max((event[0] for event in item if event[1] == "off" and event[0] <= at), default=None)
        on = min((event[0] for event in item if event[1] == "on" and event[0] >= at), default=None)
        changes.append((off, on, detail))
    other = []     # stops of the device after the track was reached that changed no format
    for off in [event[0] for event in item if event[1] == "off" and reached < event[0] < ended]:
        if any(change[0] == off for change in changes):
            continue
        other.append((off, min((event[0] for event in item if event[1] == "on" and event[0] >= off), default=None)))

    row = dict(number=result["item"]["number"], skips=len(skips_at), played=bool(outcome.get("played")),
               reached=reached, moved=moved, changes=changes, other=other,
               position=(result.get("ending") or {}).get("position"), listened=name not in ("link",))
    by_run.setdefault(name, []).append(row)

    parts = []
    for off, on, rate in changes:
        against = "" if moved is None else f", {off - moved:+.2f} s from the position first moving"
        parts.append(f"to {rate / 1000:g} kHz: stopped {off - reached:+.2f} s from the last skip{against}, silent {on - off:.2f} s")
    for off, on in other:
        against = "" if moved is None else f", {off - moved:+.2f} s from the position first moving"
        silent = "" if on is None else f", silent {on - off:.2f} s"
        parts.append(f"(no change of format: stopped {off - reached:+.2f} s from the last skip{against}{silent})")
    to_sound = "-" if moved is None else f"{moved - reached:.2f}"
    print(f"{name:6s} {row['number']:02d} skips {row['skips']:2d} {'ok' if row['played'] else 'NO'}"
          f" | {result.get('deviceBefore')} -> {result.get('deviceAfter')} | track {result.get('rateCueText')}"
          f" | last skip to position moving {to_sound} s | " + ("; ".join(parts) if parts else "device not changed"))

print()
silences = []
for name, rows in by_run.items():
    played = [row for row in rows if row["played"]]
    changed = [row for row in played if row["changes"]]
    # Ready ahead: the last change was over before the position was seen to move. The sequence
    # looks every 0.1 s, so a stop within 0.15 s of that look counts as "as the track began".
    ahead = [row for row in changed if row["changes"][-1][0] <= row["moved"] - 0.15]
    began = [row for row in changed if row not in ahead]
    print(f"{name}: played {len(played)} of {len(rows)}; the device's format changed in {len(changed)} that played,"
          f" {sum(len(row['changes']) for row in rows)} changes in all; ready ahead in {len(ahead)};"
          f" as the track began or later in {[row['number'] for row in began]}")
    if ahead:
        lead = [row["moved"] - row["changes"][-1][1] for row in ahead]
        print(f"   ready ahead by {min(lead):.2f} to {max(lead):.2f} s, {statistics.median(lead):.2f} s in the middle")
    for row in began:
        for off, on, rate in row["changes"]:
            if off > row["moved"] - 0.15:
                print(f"   item {row['number']:02d}, {row['skips']} skips: stopped {off - row['reached']:.2f} s after the last skip,"
                      f" {off - row['moved']:+.2f} s from the position first moving; silent {on - off:.2f} s")
    late = [(row["number"], round(off - row["moved"], 2)) for row in played for off, on in row["other"] if off > row["moved"]]
    print(f"   stops with no change of format after the position was moving: {late or 'none'}")
    silences += [on - off for row in rows for off, on, rate in row["changes"]]

# Does a track lose the time its device is stopped, or wait for it? Where each track stood after
# the listening time says: the same for all, less what it waited.
plain, waited = [], []
for name, rows in by_run.items():
    for row in rows:
        if not row["played"] or row["position"] is None or not row["listened"]:
            continue
        stopped = sum(on - off for off, on, rate in row["changes"] if off > row["moved"] - 0.15)
        (waited if stopped > 0.45 else plain).append((name, row["number"], row["position"], stopped))
if plain and waited:
    middle = statistics.median(position for _, _, position, _ in plain)
    print(f"position after the listening time, where the device did not stop for a change of rate once the track began:"
          f" {min(p[2] for p in plain):.2f} to {max(p[2] for p in plain):.2f} s, {middle:.2f} s in the middle, {len(plain)} tracks")
    for name, number, position, stopped in waited:
        print(f"   {name} {number:02d}: device stopped {stopped:.2f} s; stood at {position:.2f} s, {middle - position:.2f} s behind the middle")
    print()

rate, depth = [s for s in silences if s > 0.45], [s for s in silences if s <= 0.45]
print()
print(f"all runs: {len(silences)} changes of the device's format")
if rate:
    print(f"   silent {min(rate):.2f} to {max(rate):.2f} s, {len(rate)} times (a change of sample rate)")
if depth:
    print(f"   silent {min(depth):.2f} to {max(depth):.2f} s, {len(depth)} times (a change of bit depth alone)")
