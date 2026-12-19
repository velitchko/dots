#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Opt in to Arch's headless Bridge on the next graphical login.
set -euo pipefail
unit=protonmail-bridge.service
entry="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/Proton Mail Bridge.desktop"
state="${XDG_STATE_HOME:-$HOME/.local/state}/dot-files/backups"
case ${1:-} in
    --dry-run|--enable) ;;
    *) echo "Usage: $0 --dry-run | --enable" >&2; exit 2 ;;
esac
systemd-analyze --user verify "$unit"
echo "Start $unit at graphical login (not now)."
if [[ -e $entry ]]; then
    echo "Back up and remove duplicate GUI autostart: $entry"
fi
[[ $1 == --enable ]] || exit 0
# Wait for the desktop session so the login keyring is available.
systemctl --user add-wants graphical-session.target "$unit"
if [[ -e $entry ]]; then
    mkdir -p "$state"
    backup=$(mktemp -d "$state/bridge.XXXXXXXX")
    mv -- "$entry" "$backup/"
    echo "GUI autostart saved in $backup"
fi
