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

plutil -lint ../Packaging/Info.plist ../Packaging/Helper.entitlements > /dev/null
swift build
swift test
bin=$(swift build --show-bin-path)
"$bin/remotectl" --help > /dev/null
# The number a release is given is worked out by a script, which checks itself.
sh ../Packaging/next-version.sh --self-test
# The helper's icon can be drawn, and macOS makes an icon of the sizes drawn.
rm -rf .build/Helper.iconset
swift ../Packaging/draw-icon.swift .build/Helper.iconset
iconutil -c icns .build/Helper.iconset -o .build/Helper.icns
# The helper says the version its package says.
version=$(plutil -extract CFBundleShortVersionString raw -o - ../Packaging/Info.plist)
test "$("$bin/ratecue-remote-helper" --version)" = "ratecue-remote-helper $version"
