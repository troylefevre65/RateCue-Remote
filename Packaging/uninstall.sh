#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/uninstall.sh [--dry-run] [--forget-everything]
#
# Stops the helper and removes the app and its launch agent from this account. The helper's
# certificate and its list of paired remotes are kept, so that a later install is the same helper
# to every remote. With --forget-everything they are removed too, and every remote must pair again.
# With --dry-run it prints what it would do and does nothing.
set -eu

dry=
everything=
for argument in "$@"; do
    case "$argument" in
        --dry-run) dry=1 ;;
        --forget-everything) everything=1 ;;
        --help | -h) sed -n '3,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'Unknown option %s. Nothing was removed.\n' "$argument" >&2; exit 1 ;;
    esac
done

label=org.ratecue.remote.helper
agent="$HOME/Library/LaunchAgents/$label.plist"
app="$HOME/Applications/RateCue Remote Helper.app"
kept="$HOME/Library/Application Support/RateCueRemote"
logs="$HOME/Library/Logs/RateCueRemote"

if [ -n "$dry" ]; then
    printf 'Would stop the helper: launchctl bootout gui/%s/%s\n' "$(id -u)" "$label"
    printf 'Would remove %s\n' "$agent" "$app"
    if [ -n "$everything" ]; then
        printf 'Would remove %s\n' "$kept" "$logs"
    else
        printf 'Would keep   %s\n' "$kept" "$logs"
    fi
    exit 0
fi

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$agent"
rm -rf "$app"
printf '%s\n' 'The helper is stopped and removed.'

if [ -n "$everything" ]; then
    rm -rf "$kept" "$logs"
    printf '%s\n' 'Its certificate, its list of remotes and its log are removed. Every remote must pair again.'
else
    printf '%s\n' 'Its certificate and its list of remotes are kept in ~/Library/Application Support/RateCueRemote.'
fi
