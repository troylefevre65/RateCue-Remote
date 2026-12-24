#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Usage: sh Packaging/install.sh [--dry-run] [--no-setup]
#
# Installs the helper for the account that runs this, which must be the account that runs Music:
#   - the app, to ~/Applications/RateCue Remote Helper.app
#   - a launch agent, ~/Library/LaunchAgents/org.ratecue.remote.helper.plist, which starts the helper
#     at login and starts it again whenever it stops
# Nothing is installed for the whole Mac, nothing runs as root, and no administrator is needed, unless
# macOS's firewall is on and asks for one to let the helper accept connections.
#
# Build first: sh Packaging/build-helper.sh. Or take a helper that was built and notarized on another
# Mac: sh Packaging/install-release.sh, which ends here. With --dry-run it prints what it would do and
# does nothing.
#
# It ends with the helper's own setup, which brings up what macOS has to be asked for and says what
# is left: "ratecue-remote-helper setup". Somebody has to be at the Mac for macOS's questions. With
# --no-setup that is left for later.
set -eu

cd "$(dirname "$0")/.."
dry=
setup=1
for argument in "$@"; do
    case "$argument" in
        --dry-run) dry=1 ;;
        --no-setup) setup= ;;
        *) printf 'Unknown option %s.\n' "$argument" >&2; exit 1 ;;
    esac
done

label=org.ratecue.remote.helper
source_app="dist/RateCue Remote Helper.app"
apps="$HOME/Applications"
app="$apps/RateCue Remote Helper.app"
agent="$HOME/Library/LaunchAgents/$label.plist"
logs="$HOME/Library/Logs/RateCueRemote"
domain="gui/$(id -u)"

if [ ! -x "$source_app/Contents/MacOS/ratecue-remote-helper" ]; then
    printf '%s\n' 'There is no built helper. Run: sh Packaging/build-helper.sh' >&2
    exit 1
fi

plist=$(cat <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$label</string>
	<key>ProgramArguments</key>
	<array>
		<string>$app/Contents/MacOS/ratecue-remote-helper</string>
		<string>run</string>
	</array>
	<key>AssociatedBundleIdentifiers</key>
	<array>
		<string>$label</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ThrottleInterval</key>
	<integer>10</integer>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>ProcessType</key>
	<string>Interactive</string>
	<key>StandardOutPath</key>
	<string>$logs/launch.log</string>
	<key>StandardErrorPath</key>
	<string>$logs/launch.log</string>
</dict>
</plist>
PLIST
)

if [ -n "$dry" ]; then
    printf 'Would stop the helper if it is loaded: launchctl bootout %s/%s\n' "$domain" "$label"
    printf 'Would copy  %s\n        to  %s\n' "$source_app" "$app"
    printf 'Would write %s:\n%s\n' "$agent" "$plist"
    printf 'Would start it: launchctl bootstrap %s %s\n' "$domain" "$agent"
    [ -n "$setup" ] && printf 'Would set it up: "%s/Contents/MacOS/ratecue-remote-helper" setup\n' "$app"
    exit 0
fi

launchctl bootout "$domain/$label" 2>/dev/null || true
# launchd answers before a running helper has ended, and will not start the new one while the old is
# still on its way out: "Bootstrap failed: 5: Input/output error", met on Dec 22, 2026, the first
# time a running helper was replaced. So wait for it to be gone, ten seconds at most.
waited=0
while launchctl print "$domain/$label" > /dev/null 2>&1 && [ "$waited" -lt 50 ]; do
    sleep 0.2
    waited=$((waited + 1))
done
mkdir -p "$apps" "$HOME/Library/LaunchAgents" "$logs"
rm -rf "$app"
cp -R "$source_app" "$app"
codesign --verify --strict "$app"
printf '%s\n' "$plist" > "$agent"
plutil -lint "$agent" > /dev/null
launchctl bootstrap "$domain" "$agent"

helper="$app/Contents/MacOS/ratecue-remote-helper"
printf '\nInstalled. The helper starts now and at every login.\n\n'
if [ -n "$setup" ]; then
    # The helper brings up what macOS has to be asked for, and says what is left. Its ending with
    # something left is not a failed install.
    printf 'Setting it up. If macOS asks whether the helper may find devices on the local network, allow it.\n\n'
    "$helper" setup || true
    printf '\n'
else
    printf 'To set it up, with somebody at the Mac for macOS to ask:  "%s" setup\n' "$helper"
fi
printf 'To pair a handset:    "%s" pair\n' "$helper"
printf 'To see how it runs:   "%s" status\n' "$helper"
printf 'Its log:              %s/helper.log\n' "$logs"
printf '                      (what is printed before the helper can write there: %s/launch.log)\n' "$logs"
printf 'To remove it:         sh Packaging/uninstall.sh\n'
