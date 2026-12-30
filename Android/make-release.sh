#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Android/make-release.sh [--publish]
#
# Builds the app from this checkout as it is committed, with its tests and lint, signed with the
# release key, checks the signature, and writes Android/dist/RateCue-Remote-Android-<version>-<commit>.apk
# with its SHA-256 checksum beside it. Without --publish that is all it does.
#
# With --publish it then publishes the file as a release of this repository, for the phones that
# install an app they do not build: INSTALL.md beside this script is written for them. The release is
# tagged app-<version>-<commit>, on that commit, and is marked a pre-release. Its title has the
# build's number, which is where the helper's check for updates reads it. It is run on main, with
# nothing changed and nothing unpushed, so that the tag names what was built, and at the owner's
# word only. It needs gh, the GitHub command line, signed in to an account that may publish here.
#
# The key is not in the repository. Gradle's user properties name it, in gradle.properties in
# Gradle's user home, which is ~/.gradle unless GRADLE_USER_HOME names another folder:
#   ratecueRemote.release.storeFile, .storePassword, .keyAlias and .keyPassword
# Every release is signed with the one key, since a phone takes an update only from the key the
# app on it was signed with. So this script refuses a build signed with any other.
#
# It needs what the build needs: a JDK and the Android SDK, with JAVA_HOME and ANDROID_HOME set.
set -eu

# The SHA-256 of the certificate every released app is signed with. It is in each released file,
# for anybody to read, and INSTALL.md has it too.
certificate=f89b29140d11ab8a2f684046f8dd2c3811cef4c2db30b962120503812718ca7a

cd "$(dirname "$0")"

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

publish=
for argument in "$@"; do
    case "$argument" in
        --publish) publish=1 ;;
        *) fail "Unknown option $argument." ;;
    esac
done

[ -z "$(git status --porcelain)" ] || fail 'This checkout has changes. A released app is built from a commit as it is.'
commit=$(git rev-parse HEAD)
short=$(git rev-parse --short=7 HEAD)
if [ -n "$publish" ]; then
    command -v gh > /dev/null 2>&1 || fail 'gh, the GitHub command line, is not on the PATH.'
    # The release's words send the reader to these.
    for page in ../BETA-NOTES.md ../LICENSE ../NOTICE INSTALL.md USING.md; do
        [ -f "$page" ] || fail "The release's words link to $page, and this checkout has no such page."
    done
    git fetch --quiet origin main
    [ "$commit" = "$(git rev-parse origin/main)" ] || fail 'This checkout is not at main as GitHub has it. Publish from main.'
fi
: "${ANDROID_HOME:?ANDROID_HOME has to name the Android SDK.}"

# Git for Windows runs this script too, and there the programs are batch files.
case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) batch=.bat ;;
    *) batch= ;;
esac

# What an earlier build left is taken away first, so that the file read below is of this build.
outputs=app/build/outputs/apk/release
rm -rf "$outputs"
"./gradlew$batch" --console=plain -q build

built="$outputs/app-release.apk"
[ -f "$built" ] || fail 'The build made no signed app: Gradle has no release key. The top of this script says where one is named.'
version=$(sed -n 's/.*"versionName": *"\([^"]*\)".*/\1/p' "$outputs/output-metadata.json" | head -n 1)
number=$(sed -n 's/.*"versionCode": *\([0-9][0-9]*\).*/\1/p' "$outputs/output-metadata.json" | head -n 1)
[ -n "$version" ] && [ -n "$number" ] || fail 'The build does not say its version and its number.'

tools=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -n 1)
# What apksigner says of itself on a newer JDK goes to the second file, and is shown only when the
# signature does not hold.
"$tools/apksigner$batch" verify --print-certs "$built" > "$outputs/signature.txt" 2> "$outputs/signature-said.txt" || {
    cat "$outputs/signature-said.txt" >&2
    fail 'The signature of the app that was built does not hold.'
}
signer=$(tr -d '\r' < "$outputs/signature.txt" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')
[ "$signer" = "$certificate" ] || fail "The app is signed with another key than the released apps are. Its certificate is ${signer:-not said}."

name="RateCue-Remote-Android-$version-$short"
tag="app-$version-$short"
mkdir -p dist
cp "$built" "dist/$name.apk"
sum=$( (sha256sum "dist/$name.apk" 2> /dev/null || shasum -a 256 "dist/$name.apk") | cut -d' ' -f1)
printf '%s  %s\n' "$sum" "$name.apk" > "dist/$name.apk.sha256"

printf 'Made Android/dist/%s.apk: version %s, build %s, from %s, signed with the release key.\n' "$name" "$version" "$number" "$short"
printf 'SHA-256: %s\n' "$sum"
if [ -z "$publish" ]; then
    printf 'Nothing was published. With --publish, on main, it becomes the release %s.\n' "$tag"
    exit 0
fi

[ -z "$(gh release list --limit 100 --json tagName --jq ".[] | select(.tagName == \"$tag\") | .tagName")" ] \
    || fail "The release $tag is there already."
url=$(gh repo view --json url --jq .url)

notes=$(mktemp "${TMPDIR:-/tmp}/ratecue-remote-notes.XXXXXX")
trap 'rm -f "$notes"' EXIT
cat > "$notes" <<NOTES
RateCue Remote for an Android phone or tablet: the remote itself. It is a preview, and [what it cannot do yet, and which faults are known]($url/blob/$tag/BETA-NOTES.md) is on one page.

**What it is**

- Version $version, build $number, built from \`main\` at \`$short\`. For Android 6.0 and later.
- It is a remote for the Mac that plays the music, and does nothing alone. That Mac runs the helper, which is the release here whose name begins "Helper", on the same home network.
- It is not in Google's Play Store. It is installed from the file below.

**To install it,** on the phone:

1. Tap [\`$name.apk\`]($url/releases/download/$tag/$name.apk) and let the browser download it. A browser warns of every app that comes as a file. One on a phone with Android 7.0 or older may refuse it for its certificate, and [this helps]($url/blob/$tag/Android/INSTALL.md#if-the-file-does-not-come).
2. Open the downloaded file. Android asks once whether the browser may install apps: tap **Settings** and turn on **Allow from this source**. Where Android then asks nothing by itself, go back. On Android 6 and 7 the switch is **Unknown sources**, under Settings, Security, and the file is opened again after it.
3. Tap **Install**. If Google Play Protect asks for a scan, **More details** has **Install without scanning**.
4. Tap **Open**, and pair it with the Mac as the app says.

[Putting the app on a phone or tablet]($url/blob/$tag/Android/INSTALL.md) has each step with what the phone shows, and how to update the app and to remove it. [Using it]($url/blob/$tag/Android/USING.md) is one short page.

**When something is wrong,** [write a report]($url/issues/new/choose). Everybody can read it. What could let somebody in is reported [privately]($url/security/advisories/new).

**License:** the app is free software under [version 3 of the GNU General Public License]($url/blob/$tag/LICENSE), and its source is the commit this release is tagged on. [NOTICE]($url/blob/$tag/NOTICE) names the libraries in it, each with its license.

SHA-256 of \`$name.apk\`: \`$sum\`

SHA-256 of the certificate it is signed with, the same for every release: \`$certificate\`
NOTES

gh release create "$tag" --target "$commit" --prerelease \
    --title "App $version (build $number)" --notes-file "$notes" \
    "dist/$name.apk" "dist/$name.apk.sha256"

# What was published is downloaded and held against what was made.
check=$(mktemp -d "${TMPDIR:-/tmp}/ratecue-remote-published.XXXXXX")
trap 'rm -f "$notes"; rm -rf "$check"' EXIT
gh release download "$tag" --dir "$check"
cmp "$check/$name.apk" "dist/$name.apk" || fail 'The file GitHub has is not the one that was made.'
cmp "$check/$name.apk.sha256" "dist/$name.apk.sha256" || fail 'The checksum GitHub has is not the one that was made.'
printf 'Published %s, and what GitHub has is what was made.\n' "$tag"
