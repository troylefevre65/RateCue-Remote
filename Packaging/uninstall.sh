#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/uninstall.sh [--forget-everything]
#
# Stops the helper and removes the app and its launch agent from this account. The helper's
# certificate and its list of paired handsets are kept, so that a later install is the same helper
# to every handset. With --forget-everything they are removed too, and every handset must pair again.
set -eu

label=org.ratecue.remote.helper
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$label.plist"
rm -rf "$HOME/Applications/RateCue Remote Helper.app"
printf '%s\n' 'The helper is stopped and removed.'

if [ "${1:-}" = "--forget-everything" ]; then
    rm -rf "$HOME/Library/Application Support/RateCueRemote" "$HOME/Library/Logs/RateCueRemote"
    printf '%s\n' 'Its certificate, its list of handsets and its log are removed. Every handset must pair again.'
else
    printf '%s\n' 'Its certificate and its list of handsets are kept in ~/Library/Application Support/RateCueRemote.'
fi
