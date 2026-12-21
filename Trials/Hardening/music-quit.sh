#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Trials/Hardening/music-quit.sh [album id] [seconds after opening]
#
# Quits Music under the helper with a client watching, asks the helper to play while Music is
# closed, opens Music again, and chooses an album a few seconds later: six by default.
# IT QUITS MUSIC AND OPENS IT AGAIN, AND IT MAKES SOUND: the album plays for about three seconds.
# Music is left open and stopped.
#
# What to look for: the client is told Music is not running, and is not told it is "not
# responding"; Music stays closed when asked to play; and the album chosen after it opens plays.
. "$(dirname "$0")/common.sh"
album=${1:-193085545}
after=${2:-6}
"$BIN/remotectl" watch $((after + 45)) > "$OUT/music-quit-watch.txt" 2>&1 &
sleep 1.5
echo "=== Music quits"
osascript -e 'tell application "Music" to quit'
sleep 8
echo "Music running: $(pgrep -x Music > /dev/null && echo yes || echo no)"
"$BIN/remotectl" play 2>&1 | tail -1
sleep 4
echo "Music running after the helper was asked to play: $(pgrep -x Music > /dev/null && echo yes || echo no)"
echo "=== Music is opened again, and an album is chosen $after seconds later"
open -g -a Music
sleep "$after"
started=$(date +%s)
"$BIN/remotectl" choose "$album" 2>&1 | grep -v '^[{} ]'
echo "the choice took $(( $(date +%s) - started )) s"
sleep 3
"$BIN/remotectl" pause > /dev/null
sleep 1.5
osascript -e 'tell application "Music" to stop'
sleep 1
echo "=== what the watching client was told"
grep -a '^state:' "$OUT/music-quit-watch.txt" | cut -c1-120
