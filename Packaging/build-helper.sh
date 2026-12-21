#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/build-helper.sh
# Optional: RATECUE_REMOTE_SIGN_IDENTITY="signing identity" sh Packaging/build-helper.sh
#
# Builds dist/RateCue Remote Helper.app: the helper as a small background app, with remotectl beside
# it. It is an app, and not a bare program, so that macOS has a name and a reason to show when it asks
# whether the helper may control Music and may be found on the local network.
#
# It is signed with the identity RateCue uses, "RateCue Local Development", when this Mac has it.
# macOS ties those permissions to the signature, so a stable identity keeps them across updates.
# Without one the app is signed ad hoc, and macOS asks again after every build.
set -eu

cd "$(dirname "$0")/.."
if [ "$(uname -s)" != Darwin ]; then
    printf '%s\n' 'RateCue Remote is built on macOS.' >&2
    exit 1
fi

plutil -lint Packaging/Info.plist Packaging/Helper.entitlements > /dev/null
(cd Helper && swift build -c release)
bin=$(cd Helper && swift build -c release --show-bin-path)

app="dist/RateCue Remote Helper.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Packaging/Info.plist "$app/Contents/Info.plist"
cp "$bin/ratecue-remote-helper" "$bin/remotectl" "$app/Contents/MacOS/"
cp LICENSE NOTICE "$app/Contents/Resources/"

sign_identity=${RATECUE_REMOTE_SIGN_IDENTITY:-RateCue Local Development}
if security find-identity -v -p codesigning 2>/dev/null | grep -F "\"$sign_identity\"" > /dev/null; then
    :
elif [ -n "${RATECUE_REMOTE_SIGN_IDENTITY:-}" ]; then
    printf 'Missing signing identity "%s".\n' "$sign_identity" >&2
    exit 1
else
    printf '%s\n' 'No stable signing identity on this Mac: signing ad hoc. macOS will ask for its permissions again after each build.' >&2
    sign_identity=-
fi
codesign --force --options runtime --sign "$sign_identity" "$app/Contents/MacOS/remotectl"
codesign --force --options runtime --entitlements Packaging/Helper.entitlements --sign "$sign_identity" "$app"
codesign --verify --strict "$app"

version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
test "$("$app/Contents/MacOS/ratecue-remote-helper" --version)" = "ratecue-remote-helper $version"
printf 'Built %s, version %s.\n' "$app" "$version"
