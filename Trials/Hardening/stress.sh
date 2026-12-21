#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Trials/Hardening/stress.sh [batches] [connections in a batch]
#
# Opens a new connection for each of many transport commands, and prints the helper's memory after
# each batch. It sends "pause", which does nothing to a Music that is stopped or paused, so run it
# with Music not playing. It makes no sound. Three batches of 300 by default.
. "$(dirname "$0")/common.sh"
batches=${1:-3}
each=${2:-300}
batch=1
while [ "$batch" -le "$batches" ]; do
    before=$(footprint_of "$PID")
    i=1
    failed=0
    while [ "$i" -le "$each" ]; do
        "$BIN/remotectl" pause >/dev/null 2>&1 || failed=$((failed + 1))
        i=$((i + 1))
    done
    sleep 2
    resident=$(ps -o rss= -p "$PID" | awk '{printf "%.1f MB", $1/1024}')
    cpu=$(ps -o time= -p "$PID" | tr -d ' ')
    echo "batch $batch of $each: footprint $before -> $(footprint_of "$PID") | resident $resident | cpu time $cpu | failed $failed"
    batch=$((batch + 1))
done
