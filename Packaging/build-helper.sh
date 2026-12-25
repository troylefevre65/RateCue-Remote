#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/build-helper.sh
# Optional: RATECUE_REMOTE_SIGN_IDENTITY="signing identity" sh Packaging/build-helper.sh
#           The identity is given by its name, or by the SHA-1 fingerprint of its certificate.
#           RATECUE_REMOTE_VERSION="0.3.1", which publish-helper.sh sets: the version a released
#           helper is given. Without it the build says the version the source is at.
#
# Builds dist/RateCue Remote Helper.app: the helper as a small background app, with remotectl beside
# it. It is an app, and not a bare program, so that macOS has a name and a reason to show when it asks
# whether the helper may control Music and may be found on the local network.
#
# It is signed with the identity RateCue uses, "RateCue Local Development", when this Mac has it.
# macOS ties those permissions to the signature, so a stable identity keeps them across updates.
# Without one the app is signed ad hoc, and macOS asks again after every build.
#
# For a helper that Apple notarizes, signed with a Developer ID, see notarize-helper.sh.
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
# The icon, which the Finder, System Settings and macOS's questions show, under the name that
# Info.plist gives it.
icon=$(plutil -extract CFBundleIconFile raw -o - "$app/Contents/Info.plist")
rm -rf Helper/.build/Helper.iconset
swift Packaging/draw-icon.swift Helper/.build/Helper.iconset
iconutil -c icns Helper/.build/Helper.iconset -o "$app/Contents/Resources/$icon.icns"
# A released helper has a version of its own, the next after the release before it, which
# publish-helper.sh works out and hands over here. Any other build says the source's version.
if [ -n "${RATECUE_REMOTE_VERSION:-}" ]; then
    case "$RATECUE_REMOTE_VERSION" in
        *[!0-9.]* | .* | *. | *..*)
            printf 'RATECUE_REMOTE_VERSION is not a version: %s\n' "$RATECUE_REMOTE_VERSION" >&2
            exit 1
            ;;
    esac
    plutil -replace CFBundleShortVersionString -string "$RATECUE_REMOTE_VERSION" "$app/Contents/Info.plist"
fi
# The build's number is how many commits led to this one, so it rises with every change.
build=${RATECUE_REMOTE_BUILD:-$(git rev-list --count HEAD 2>/dev/null || true)}
case "$build" in
    '' | *[!0-9]*) build= ;;
    *) plutil -replace CFBundleVersion -string "$build" "$app/Contents/Info.plist" ;;
esac
# The commit this is built from, which the helper gives with `status`. "-dirty" is added for a tree
# with changes.
commit=$(git rev-parse --short=7 HEAD 2>/dev/null || true)
if [ -n "$commit" ] && [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    commit="$commit-dirty"
fi
if [ -n "$commit" ]; then
    plutil -insert RateCueRemoteCommit -string "$commit" "$app/Contents/Info.plist"
fi

sign_identity=${RATECUE_REMOTE_SIGN_IDENTITY:-RateCue Local Development}
# Found by its name, or by the fingerprint of its certificate, which names one certificate and no
# person. The fingerprint also tells apart two certificates with one name, as a renewed one and the
# one before it are.
identity_line=$(security find-identity -v -p codesigning 2>/dev/null \
    | grep -F -e "\"$sign_identity\"" -e ") $sign_identity \"" | head -n 1 || true)
if [ -n "$identity_line" ]; then
    :
elif [ -n "${RATECUE_REMOTE_SIGN_IDENTITY:-}" ]; then
    printf 'Missing signing identity "%s".\n' "$sign_identity" >&2
    exit 1
else
    printf '%s\n' 'No stable signing identity on this Mac: signing ad hoc. macOS will ask for its permissions again after each build.' >&2
    sign_identity=-
fi
set -- --force --options runtime
# Apple notarizes only what carries a secure timestamp, which is asked of its timestamp server.
# Every other build is signed as before and needs no network.
case "$identity_line" in
    *'"Developer ID Application: '*) set -- "$@" --timestamp ;;
esac
codesign "$@" --sign "$sign_identity" "$app/Contents/MacOS/remotectl"
codesign "$@" --entitlements Packaging/Helper.entitlements --sign "$sign_identity" "$app"
codesign --verify --strict "$app"

version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
test "$("$app/Contents/MacOS/ratecue-remote-helper" --version)" = "ratecue-remote-helper $version"
printf 'Built %s, version %s%s%s.\n' "$app" "$version" "${build:+ (build $build)}" "${commit:+, from $commit}"
