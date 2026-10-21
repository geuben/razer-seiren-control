#!/bin/zsh
# Removes SeirenMute. Leaves the signing identity in the login keychain
# unless --remove-identity is given.
set -uo pipefail
label=local.seiren-mute

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$label.plist"
rm -rf "$HOME/Applications/SeirenMute.app"
tccutil reset All "$label" >/dev/null 2>&1
if [[ ${1:-} == --remove-identity ]]; then
    security delete-identity -c "SeirenMute Local Signing" "$HOME/Library/Keychains/login.keychain-db"
fi
echo "SeirenMute removed."
