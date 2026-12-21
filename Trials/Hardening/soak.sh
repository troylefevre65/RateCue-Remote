#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Trials/Hardening/soak.sh [minutes]
#
# Leaves one client connected throughout, sends a state request over a new connection every ten
# seconds, and writes the helper's memory, processor time and open files each minute. It does not
# touch Music and makes no sound. Twenty minutes by default. The record is printed at the end.
. "$(dirname "$0")/common.sh"
minutes=${1:-20}
record="$OUT/soak.txt"
: > "$record"
"$BIN/remotectl" watch $((minutes * 60 + 30)) > "$OUT/soak-watch.txt" 2>&1 &
minute=0
while [ "$minute" -le "$minutes" ]; do
    resident=$(ps -o rss= -p "$PID" | awk '{printf "%.1f", $1/1024}')
    cpu=$(ps -o time= -p "$PID" | tr -d ' ')
    files=$(lsof -nP -p "$PID" 2>/dev/null | wc -l | tr -d ' ')
    echo "minute $minute | footprint $(footprint_of "$PID") | resident $resident MB | cpu time $cpu | open files $files" >> "$record"
    [ "$minute" -eq "$minutes" ] && break
    n=0
    while [ "$n" -lt 6 ]; do
        "$BIN/remotectl" state > /dev/null 2>&1 || echo "minute $minute: a state request failed" >> "$record"
        sleep 10
        n=$((n + 1))
    done
    minute=$((minute + 1))
done
echo "done" >> "$record"
cat "$record"
