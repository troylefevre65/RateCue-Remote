#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Scripts/check.sh
# Build the helper package and run its tests. No test here needs Music or RateCue, and none makes
# a sound. Some run the helper over a connection on this Mac, to 127.0.0.1 and nowhere else.
set -eu

cd "$(dirname "$0")/../Helper"
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'RateCue Remote checks require macOS.' >&2
    exit 1
fi

swift build
swift test
bin=$(swift build --show-bin-path)
"$bin/remotectl" --help > /dev/null
"$bin/ratecue-remote-helper" --version > /dev/null
