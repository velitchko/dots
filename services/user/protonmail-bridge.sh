#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Opt in to Arch's headless Bridge on the next graphical login.
set -euo pipefail
unit=protonmail-bridge.service
config=${XDG_CONFIG_HOME:-$HOME/.config}
entry="$config/autostart/Proton Mail Bridge.desktop"
source_file="$(dirname "$(realpath "$0")")/$unit.d/keyring.conf"
dropin="$config/systemd/user/$unit.d/keyring.conf"
state="${XDG_STATE_HOME:-$HOME/.local/state}/dot-files/backups"
case ${1:-} in
    --dry-run|--enable) ;;
    *) echo "Usage: $0 --dry-run | --enable" >&2; exit 2 ;;
esac
if [[ ! -r $source_file || ! -x /usr/bin/gdbus || ! -f /usr/share/dbus-1/services/org.kde.secretservicecompat.service ]]; then
    echo 'Bridge requires the keyring drop-in, glib2 and kwallet.' >&2
    exit 1
fi
systemd-analyze --user verify "$unit"
if [[ ! $dropin -ef $source_file ]]; then
    if [[ -d $dropin ]]; then
        echo "Expected a file, found a directory: $dropin" >&2
        exit 1
    fi
    if [[ -e $dropin || -L $dropin ]]; then
        echo "Back up existing drop-in: $dropin"
    fi
    echo "Link $dropin → $source_file"
fi
echo "Start $unit at graphical login (not now)."
if [[ -e $entry ]]; then
    echo "Back up and remove duplicate GUI autostart: $entry"
fi
[[ $1 == --enable ]] || exit 0
if [[ ! $dropin -ef $source_file ]]; then
    mkdir -p "$(dirname "$dropin")"
    if [[ -e $dropin || -L $dropin ]]; then
        mkdir -p "$state"
        backup=$(mktemp -d "$state/bridge.XXXXXXXX")
        mv -- "$dropin" "$backup/"
        echo "Previous drop-in saved in $backup"
    fi
    ln -s "$source_file" "$dropin"
fi
systemctl --user daemon-reload
systemctl --user add-wants graphical-session.target "$unit"
if [[ -e $entry ]]; then
    mkdir -p "$state"
    backup=$(mktemp -d "$state/bridge.XXXXXXXX")
    mv -- "$entry" "$backup/"
    echo "GUI autostart saved in $backup"
fi
