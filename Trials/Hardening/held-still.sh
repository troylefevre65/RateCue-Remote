#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Trials/Hardening/held-still.sh [seconds]
#
# Holds the helper still with a client connected, as sleep holds it, and lets it go. Then it shows
# what the helper logged and whether the client is still connected. It does not touch Music and
# makes no sound. Sixty seconds by default; the helper notices a gap of more than ten.
#
# This is a stand-in for sleep and not sleep: the network under the helper stays up.
. "$(dirname "$0")/common.sh"
seconds=${1:-60}
"$BIN/remotectl" watch $((seconds + 25)) > "$OUT/held-still-watch.txt" 2>&1 &
watcher=$!
sleep 2
echo "held at $(date +%H:%M:%S) for $seconds seconds"
kill -STOP "$PID"
sleep "$seconds"
kill -CONT "$PID"
echo "let go at $(date +%H:%M:%S)"
sleep 5
echo "--- the helper's log"
grep -a "not running for" "$LOG" | tail -1 | cut -c1-150
echo "--- the client that was connected throughout"
if kill -0 "$watcher" 2>/dev/null; then
    echo "still connected"
else
    echo "gone: $(tail -1 "$OUT/held-still-watch.txt" | cut -c1-120)"
fi
"$BIN/remotectl" state > /dev/null 2>&1 && echo "a new client is answered"
