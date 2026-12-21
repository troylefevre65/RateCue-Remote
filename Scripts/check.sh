#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Scripts/check.sh
# Build the helper package and run its tests. No test here needs Music, RateCue or the network,
# and none makes a sound.
set -eu

cd "$(dirname "$0")/../Helper"
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'RateCue Remote checks require macOS.' >&2
    exit 1
fi

swift build
swift test
"$(swift build --show-bin-path)/remotectl" --help > /dev/null
