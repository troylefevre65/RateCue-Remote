#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Apple/check.sh
# Run the tests of the package that every screen stands on, and build the app for the iPhone and iPad and for the
# Apple TV. Nothing is signed, no simulator is started, and neither a helper nor Music is needed.
set -eu

cd "$(dirname "$0")"
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'The checks of the app for iPhone, iPad and Apple TV require macOS.' >&2
    exit 1
fi

plutil -lint App/*.plist App/PrivacyInfo.xcprivacy > /dev/null
swift build --package-path RemoteKit --build-tests
swift test --package-path RemoteKit --skip-build
# What Xcode makes goes beside what the package made, which Git does not keep.
for system in iOS tvOS; do
    xcodebuild -quiet -project RateCueRemote.xcodeproj -scheme 'RateCue Remote' -destination "generic/platform=$system" \
        -derivedDataPath RemoteKit/.build/xcode CODE_SIGNING_ALLOWED=NO build
    printf '%s\n' "The app builds for $system."
done
