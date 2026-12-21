#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""The counts and times of a trial record, as the M4 record gives them, with what RateCue logged
meanwhile and how each track's time compares with M1's on the development Mac.

Run it from anywhere, with no arguments, to go over the three runs of 20 of Dec 21, 2026:

    python3 Trials/M4/tools/summarise.py

Or give one record, and RateCue's session log of the same minutes if there is one:

    python3 summarise.py record.json --ratecue ratecue.json --from 11:37:09 --to 11:46:41

RateCue's log is a JSON list of its lines, as `RateCue app logs` prints them under "logs". RateCue
keeps only its last 100 lines, so during a run it has to be read every 15 seconds or so and the
readings joined where they overlap.
"""
import argparse
import json
import os
import re
import statistics

HERE = os.path.dirname(os.path.abspath(__file__))
TRIALS = os.path.dirname(HERE)
RUNS = [  # record, RateCue's log, from, to
    ("record-tracks.json", "logs/ratecue-pilot-and-first-run.json", "11:37:09", "11:46:41"),
    ("record-tracks-2.json", "logs/ratecue-link-test-and-second-run.json", "11:58:22", "12:08:15"),
    ("record-tracks-3.json", "logs/ratecue-third-run.json", "12:25:00", "12:35:10"),
]
LINES = [
    "Preparing", "from decoder evidence", "Holding current playback through transient Music observation failure",
    "Music could not be read", "The predicted track change did not happen", "Core Audio rejected the format write",
    "Music process lookup came back empty", "Automatic panel read: Music's Now Playing view is missing or ambiguous",
]

parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
parser.add_argument("record", nargs="?")
parser.add_argument("--ratecue")
parser.add_argument("--from", dest="start", help="HH:MM:SS, 24-hour: the first second of the run")
parser.add_argument("--to", dest="end", help="HH:MM:SS, 24-hour: the last second of the run")
parser.add_argument("--m1", default=os.path.join(os.path.dirname(TRIALS), "M1", "record-tracks.json"))
args = parser.parse_args()


def clock(text):
    hours, minutes, secs = (int(part) for part in text.split(":"))
    return hours * 3600 + minutes * 60 + secs


def line_clock(line):
    """Seconds of the day of one of RateCue's lines: "11:36:02 AM  text"."""
    stamp, half = line.split("  ", 1)[0].replace("\u202f", " ").rsplit(" ", 1)
    at = clock(stamp)
    if half == "PM" and at < 12 * 3600: at += 12 * 3600
    if half == "AM" and at >= 12 * 3600: at -= 12 * 3600
    return at


def spread(values, unit=" s"):
    return f"{min(values):.2f} to {max(values):.2f}{unit}, {statistics.median(values):.2f}{unit} in the middle"


def summarise(record_path, ratecue_path, start, end):
    with open(record_path) as file:
        record = json.load(file)
    results = record["results"]
    outcomes = [(result, result.get("outcome") or {}) for result in results]
    played = [(result, outcome) for result, outcome in outcomes if outcome.get("played")]
    print(f"== {os.path.basename(record_path)}: {record.get('startedAt')} to {record.get('endedAt')}, {record.get('listenSeconds')} s each")
    print(f"reached, by title and album: {sum(1 for _, o in outcomes if o.get('titleMatch') == 'exact' and o.get('albumMatch') == 'exact')} of {len(results)}")
    print(f"played as chosen: {len(played)} of {len(results)}")
    for result, outcome in outcomes:
        if not outcome.get("played"):
            print(f"   item {result['item']['number']:02d} did not play: {outcome.get('failure') or result.get('error')}; left on {result.get('ending')}")
    print(f"skips sent: {sum(o.get('skipsSent', 0) for _, o in outcomes)}; sent twice: {sum(o.get('skipsRepeated', 0) for _, o in outcomes)};"
          f" most a skipped track had played: {max([max(o.get('skippedTrackPositions') or [0]) for _, o in outcomes])} s")
    still = [r for r, _ in played if (r.get("ending") or {}).get("chosen") and r["ending"]["state"] == "playing"]
    print(f"still the chosen track and playing after the listening time: {len(still)} of {len(played)},"
          f" at {min(r['ending']['position'] for r in still):.1f} to {max(r['ending']['position'] for r in still):.1f} s")
    print(f"answers other than playing while a track that played was listened to: {sum(r.get('answersNotPlaying') or 0 for r, _ in played)};"
          f" positions that went back: {sum(1 for r, _ in played if r.get('positionWentBack'))}")
    print(f"device ended in the track's format: {sum(1 for r, _ in played if r.get('deviceMatches') is True)} of {len(played)};"
          f" changed over the item in {sum(1 for r, _ in played if r.get('deviceBefore') != r.get('deviceAfter'))}")
    print(f"from the play command to sound: {spread([o['secondsToSound'] for _, o in played])}")
    print(f"from the first command to sound: {spread([o['secondsTotal'] for _, o in played])}")
    over = [(r["item"]["number"], round(o["secondsTotal"], 2), r["item"]["request"]["skips"]) for r, o in played
            if o["secondsTotal"] > 5 + r["item"]["request"]["skips"]]
    print(f"over 5 s and a second a skip (item, seconds, skips): {over}")
    per_skip = [o["secondsToSound"] / r["item"]["request"]["skips"] for r, o in played if r["item"]["request"]["skips"] >= 8]
    if per_skip:
        print(f"seconds a skip, items of 8 skips or more: {min(per_skip):.2f} to {max(per_skip):.2f}")
    print(f"play sent more than once: {sum(1 for _, o in played if o.get('playCommands', 0) > 1)};"
          f" link handed over twice: {sum(1 for _, o in outcomes if o.get('linkRetried'))};"
          f" looks that missed Music: {record.get('looksThatMissedMusic', 'not counted')}")
    formats = {}
    for result, _ in played:
        formats[result.get("rateCueText")] = formats.get(result.get("rateCueText"), 0) + 1
    print(f"formats: {dict(sorted(formats.items(), key=lambda pair: -pair[1]))}")
    print(f"library {record.get('libraryBefore')} -> {record.get('libraryAfter')}; volume {record.get('volumeBefore')} -> {record.get('volumeAfter')}")

    if os.path.exists(args.m1):
        with open(args.m1) as file:
            m1 = {r["item"]["number"]: (r.get("outcome") or {}) for r in json.load(file)["results"]}
        longer = [o["secondsTotal"] - m1[r["item"]["number"]]["secondsTotal"] for r, o in played
                  if m1.get(r["item"]["number"], {}).get("played")]
        if longer:
            print(f"against M1, item by item, from the first command to sound: {statistics.median(longer):+.2f} s in the middle"
                  f" over {len(longer)} tracks, from {min(longer):+.2f} to {max(longer):+.2f} s")

    if ratecue_path and os.path.exists(ratecue_path):
        with open(ratecue_path) as file:
            lines = json.load(file)
        inside = [line for line in lines if (start is None or line_clock(line) >= clock(start)) and (end is None or line_clock(line) <= clock(end))]
        print(f"RateCue's log, {len(inside)} lines from {start} to {end}:")
        for text in LINES:
            print(f"   {sum(1 for line in inside if text in line):4d}  {text}")
        after = sorted(int(found[1]) for line in inside for found in [re.search(r"skipped to, (\d+) ms after", line)] if found)
        if after:
            print(f"   prepared on a skip {after[0]} to {after[-1]} ms after Music logged it")
    print()


if args.record:
    summarise(args.record, args.ratecue, args.start, args.end)
else:
    for record, ratecue, start, end in RUNS:
        summarise(os.path.join(TRIALS, record), os.path.join(TRIALS, ratecue), start, end)
