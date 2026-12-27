#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/install-release.sh [<tag>] [--dry-run] [--no-setup] [--again]
#
# Installs a helper that was built, signed and notarized on another Mac and published as a release of
# this project. Nothing is built here. With no tag it takes the newest release whose tag begins
# "helper-". It needs a Mac with Apple silicon, which is what a released helper is built for, and
# macOS 15 or later. It uses nothing that such a Mac does not have: no developer tools, and no GitHub
# account, since GitHub gives a public project's releases to anybody.
#
# It downloads the archive and its checksum into a folder of its own, checks the one against the
# other, checks the app's signature and that Gatekeeper takes it as notarized, puts it in dist/, and
# goes on with install.sh, which ends with the helper's setup. The copy in dist/ is removed after,
# so that the Mac is left with the one helper, in ~/Applications. With --dry-run it does the checks
# and installs nothing. When the helper installed here is that release already, it says so and installs
# nothing, unless --again is given.
set -eu

cd "$(dirname "$0")/.."
repository=troylefevre65/RateCue-Remote

fail() {
    printf '%s\n' "$1" >&2
    exit 1
}

tag=
dry=
setup=
again=
for argument in "$@"; do
    case "$argument" in
        --dry-run) dry=1 ;;
        --no-setup) setup=--no-setup ;;
        --again) again=1 ;;
        -*) fail "Unknown option $argument." ;;
        *) tag=$argument ;;
    esac
done

[ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ] \
    || fail 'A released helper is built for Macs with Apple silicon, and this Mac has an Intel processor. Nothing installed.'
macos=$(sw_vers -productVersion)
[ "${macos%%.*}" -ge 15 ] || fail "The helper needs macOS 15 or later, and this Mac has $macos. Nothing installed."

if [ -z "$tag" ]; then
    # GitHub's list is not in the order of the releases' days, so it is sorted here.
    releases=$(curl -fsSL --proto '=https' "https://api.github.com/repos/$repository/releases?per_page=100") \
        || fail 'GitHub did not give the list of releases. Nothing installed. Is this Mac on the network? GitHub also stops answering after 60 such questions in an hour.'
    tag=$(printf '%s' "$releases" \
        | jq -r '[.[] | select(.tag_name | startswith("helper-"))] | sort_by(.created_at) | last | .tag_name // empty')
    [ -n "$tag" ] || fail 'This project has no release whose tag begins "helper-".'
fi
case "$tag" in
    *[!0-9a-z.-]*) fail "That is no released helper's tag: $tag" ;;
    helper-?*-?*) ;;
    *) fail "That is no released helper's tag: $tag" ;;
esac

# A release is tagged helper-<version>-<commit>, and a helper says both of itself. A build of the same
# commit that was made by hand, as for a trial, has the version the source is at.
installed="$HOME/Applications/RateCue Remote Helper.app/Contents/Info.plist"
have=$(plutil -extract RateCueRemoteCommit raw -o - "$installed" 2>/dev/null || true)
have="helper-$(plutil -extract CFBundleShortVersionString raw -o - "$installed" 2>/dev/null || true)-$have"
if [ -z "$again" ] && [ "$have" = "$tag" ]; then
    printf 'The helper installed here is the release %s already. Nothing to do. With --again it is installed once more.\n' "$tag"
    exit 0
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/ratecue-remote-release.XXXXXX")
trap 'rm -rf "$work"' EXIT
# publish-helper.sh names the archive after the tag, and its checksum after the archive.
archive="RateCue-Remote-Helper-${tag#helper-}.zip"
for file in "$archive" "$archive.sha256"; do
    curl -fsSL --proto '=https' -o "$work/$file" "https://github.com/$repository/releases/download/$tag/$file" \
        || fail "GitHub did not give $file, of the release $tag. Nothing installed."
done
(cd "$work" && /usr/bin/shasum -a 256 -c "$archive.sha256" > /dev/null) \
    || fail 'The archive does not agree with its checksum. Nothing installed.'

mkdir "$work/unpacked"
/usr/bin/ditto -x -k "$work/$archive" "$work/unpacked"
app="$work/unpacked/RateCue Remote Helper.app"
[ -x "$app/Contents/MacOS/ratecue-remote-helper" ] || fail 'The archive holds no RateCue Remote Helper.app. Nothing installed.'
codesign --verify --deep --strict "$app" || fail 'The app in the archive does not verify. Nothing installed.'
# Gatekeeper's word, which is what stands between a download and its first start. Its second line of
# detail names the signer, so one is asked for.
assessment=$(spctl --assess --type execute --verbose=1 "$app" 2>&1) || true
case "$assessment" in
    *'source=Notarized Developer ID'*) ;;
    *)
        printf '%s\n' "$assessment" | grep -v '^origin=' >&2 || true
        fail 'Gatekeeper does not take the app as notarized. Nothing installed.'
        ;;
esac
version=$("$app/Contents/MacOS/ratecue-remote-helper" --version)
printf 'Release %s: %s, checked against its checksum, signed, and notarized.\n' "$tag" "$version"

if [ -n "$dry" ]; then
    printf 'Would put it in dist/ and run: sh Packaging/install.sh %s\n' "$setup"
    exit 0
fi

mkdir -p dist
rm -rf "dist/RateCue Remote Helper.app"
/usr/bin/ditto "$app" "dist/RateCue Remote Helper.app"
# install.sh copies it from dist/ to ~/Applications. The copy in dist/ is then a second application
# with the helper's identifier on this Mac, which macOS could start in the other's place, and which
# was left behind until Dec 24, 2026. It is removed whether the install went through or not.
status=0
# shellcheck disable=SC2086
sh Packaging/install.sh $setup || status=$?
rm -rf "dist/RateCue Remote Helper.app"
exit "$status"
