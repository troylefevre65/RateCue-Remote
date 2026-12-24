#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/install-release.sh [<tag>] [--dry-run] [--no-setup] [--again]
#
# Installs a helper that was built, signed and notarized on another Mac and published as a release of
# this repository. Nothing is built here. With no tag it takes the newest release whose tag begins
# "helper-". It needs gh, the GitHub command line, signed in to a GitHub account: gh asks for one
# before it downloads, also from a public repository.
#
# It downloads the archive and its checksum into a folder of its own, checks the one against the
# other, checks the app's signature and that Gatekeeper takes it as notarized, puts it in dist/, and
# goes on with install.sh, which ends with the helper's setup. The copy in dist/ is removed after,
# so that the Mac is left with the one helper, in ~/Applications. With --dry-run it does the checks
# and installs nothing. When the helper installed here was built from the release's own commit, it says so
# and installs nothing, unless --again is given.
set -eu

cd "$(dirname "$0")/.."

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

command -v gh > /dev/null 2>&1 || fail 'gh, the GitHub command line, is not on the PATH. The release is downloaded with it.'
if [ -z "$tag" ]; then
    tag=$(gh release list --limit 50 --json tagName,createdAt \
        --jq '[.[] | select(.tagName | startswith("helper-"))] | sort_by(.createdAt) | last | .tagName // empty')
    [ -n "$tag" ] || fail 'This repository has no release whose tag begins "helper-".'
fi

# A release is tagged helper-<version>-<commit>, and a helper says which commit it was built from.
installed="$HOME/Applications/RateCue Remote Helper.app/Contents/Info.plist"
have=$(plutil -extract RateCueRemoteCommit raw -o - "$installed" 2>/dev/null || true)
if [ -z "$again" ] && [ -n "$have" ] && [ "$have" = "${tag##*-}" ]; then
    printf 'The helper installed here is the release %s already. Nothing to do. With --again it is installed once more.\n' "$tag"
    exit 0
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/ratecue-remote-release.XXXXXX")
trap 'rm -rf "$work"' EXIT
gh release download "$tag" --dir "$work" --pattern 'RateCue-Remote-Helper-*.zip' --pattern 'RateCue-Remote-Helper-*.zip.sha256'
archive=$(find "$work" -maxdepth 1 -name 'RateCue-Remote-Helper-*.zip' | head -n 1)
[ -n "$archive" ] || fail "The release $tag has no helper archive."
[ -f "$archive.sha256" ] || fail "The release $tag has no checksum for its archive."
(cd "$work" && /usr/bin/shasum -a 256 -c "$(basename "$archive").sha256" > /dev/null) \
    || fail 'The archive does not agree with its checksum. Nothing installed.'

mkdir "$work/unpacked"
/usr/bin/ditto -x -k "$archive" "$work/unpacked"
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
