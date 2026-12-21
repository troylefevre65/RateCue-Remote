# SPDX-License-Identifier: GPL-3.0-only
# Read by the scripts beside it. It finds the two programs and a place for what a run writes.
#
# The programs are taken from RATECUE_REMOTE_BIN when that is set, and otherwise from the installed
# app. To use a build that is not installed:
#   RATECUE_REMOTE_BIN="$(cd Helper && swift build -c release --show-bin-path)" sh Trials/Hardening/soak.sh 20
BIN=${RATECUE_REMOTE_BIN:-$HOME/Applications/RateCue Remote Helper.app/Contents/MacOS}
OUT=${RATECUE_REMOTE_OUT:-${TMPDIR:-/tmp}/ratecue-remote-hardening}
if [ ! -x "$BIN/remotectl" ] || [ ! -x "$BIN/ratecue-remote-helper" ]; then
    printf 'No remotectl and ratecue-remote-helper in %s. Set RATECUE_REMOTE_BIN.\n' "$BIN" >&2
    exit 1
fi
PID=$(pgrep -x ratecue-remote-helper | head -1)
if [ -z "$PID" ]; then
    printf '%s\n' 'No helper is running. Start one first: these scripts watch a helper, they do not start it.' >&2
    exit 1
fi
mkdir -p "$OUT"
LOG="$HOME/Library/Logs/RateCueRemote/helper.log"

# The helper's memory as Activity Monitor counts it.
footprint_of() {
    footprint "$1" 2>/dev/null | grep -i "phys_footprint:" | head -1 | awk '{print $2, $3}'
}
