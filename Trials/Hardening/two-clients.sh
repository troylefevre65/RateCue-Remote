#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Trials/Hardening/two-clients.sh [album id]
#
# Two clients watch while a third chooses an album, and both are to be told.
# IT MAKES SOUND: the album plays for about three seconds. Music is left stopped.
. "$(dirname "$0")/common.sh"
album=${1:-193085545}
"$BIN/remotectl" watch 14 > "$OUT/two-clients-a.txt" 2>&1 &
"$BIN/remotectl" watch 14 > "$OUT/two-clients-b.txt" 2>&1 &
sleep 1.5
"$BIN/remotectl" choose "$album" | grep -v '^[{} ]'
sleep 3
"$BIN/remotectl" pause > /dev/null
sleep 2.5
osascript -e 'tell application "Music" to stop'
sleep 1
echo "client A was told it was playing $(grep -ac '^state: playing' "$OUT/two-clients-a.txt") time(s), paused $(grep -ac '^state: paused' "$OUT/two-clients-a.txt")"
echo "client B was told it was playing $(grep -ac '^state: playing' "$OUT/two-clients-b.txt") time(s), paused $(grep -ac '^state: paused' "$OUT/two-clients-b.txt")"
