#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/publish-helper.sh
#
# Makes a signed and notarized helper from this checkout (see notarize-helper.sh) and publishes it as
# a release of this repository, for the Macs that install a helper they do not build: on such a Mac,
# "sh Packaging/install-release.sh" takes the newest one. The release is tagged
# helper-<version>-<commit>, on that commit, and is marked a pre-release.
#
# Each release has a version of its own: the next after the newest release, which next-version.sh
# works out, or the version the source is at when that is greater. Nothing is edited for it.
#
# It is run on main, with nothing changed and nothing unpushed, so that the tag names what was built.
# It needs gh, the GitHub command line, signed in to an account that may publish here.
set -eu

cd "$(dirname "$0")/.."

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

command -v gh > /dev/null 2>&1 || fail 'gh, the GitHub command line, is not on the PATH.'
[ -z "$(git status --porcelain)" ] || fail 'This checkout has changes. A published helper is built from a commit as it is.'
commit=$(git rev-parse HEAD)
git fetch --quiet origin main
[ "$commit" = "$(git rev-parse origin/main)" ] || fail 'This checkout is not at main as GitHub has it. Publish from main.'

source_version=$(plutil -extract CFBundleShortVersionString raw -o - Packaging/Info.plist)
newest=$(gh release list --limit 100 --json tagName,createdAt \
    --jq '[.[] | select(.tagName | startswith("helper-"))] | sort_by(.createdAt) | last | .tagName // empty')
next=$(sh Packaging/next-version.sh "$source_version" "$newest")
build=$(git rev-list --count HEAD)

RATECUE_REMOTE_VERSION=$next RATECUE_REMOTE_BUILD=$build sh Packaging/notarize-helper.sh

app="dist/RateCue Remote Helper.app"
version=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
[ "$version" = "$next" ] || fail "The helper built says version $version, and $next was to be its version."
short=$(plutil -extract RateCueRemoteCommit raw -o - "$app/Contents/Info.plist")
name="RateCue-Remote-Helper-$version-$short"
tag="helper-$version-$short"
sum=$(cut -d' ' -f1 "dist/$name.zip.sha256")
# The app that was notarized is in the archive. Left in dist/ it would be a second copy of the helper
# on this Mac.
rm -rf "$app"

notes=$(mktemp "${TMPDIR:-/tmp}/ratecue-remote-notes.XXXXXX")
trap 'rm -f "$notes"' EXIT
cat > "$notes" <<NOTES
The helper of RateCue Remote, for the Mac that plays the music. A development preview. [What it cannot do yet, and which faults are known](https://github.com/troylefevre65/RateCue-Remote/blob/main/BETA-NOTES.md) is on one page, and [the changelog](https://github.com/troylefevre65/RateCue-Remote/blob/main/CHANGELOG.md#the-helper) has what this release changed.

**What it is**

- Version $version, build $build, built from \`main\` at \`$short\`, for the Mac it was built on: $(uname -m).${newest:+ The release before it is \`$newest\`.}
- Signed with a Developer ID and notarized by Apple, with \`Packaging/notarize-helper.sh\`. Apple accepted it, the ticket is stapled, and Gatekeeper took the app out of the archive as notarized.

**To install it,** in a clone of this repository on the Mac that plays the music, with \`main\` pulled:

\`\`\`sh
sh Packaging/install-release.sh
\`\`\`

It downloads this release, checks it, installs it, and ends with the helper's own setup, which brings up what macOS has to be asked for and says what is left.

SHA-256 of \`$name.zip\`: \`$sum\`
NOTES

gh release create "$tag" --target "$commit" --prerelease \
    --title "Helper $version (build $build)" --notes-file "$notes" \
    "dist/$name.zip" "dist/$name.zip.sha256"

# What was published is downloaded and held against what was made.
check=$(mktemp -d "${TMPDIR:-/tmp}/ratecue-remote-published.XXXXXX")
trap 'rm -f "$notes"; rm -rf "$check"' EXIT
gh release download "$tag" --dir "$check"
cmp "$check/$name.zip" "dist/$name.zip" || fail 'The archive GitHub has is not the one that was made.'
cmp "$check/$name.zip.sha256" "dist/$name.zip.sha256" || fail 'The checksum GitHub has is not the one that was made.'
printf 'Published %s, and what GitHub has is what was made.\n' "$tag"
