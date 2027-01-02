#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# vpn-exit.sh — switch only Tailscale exit routing, never the mesh or other VPNs.
#   vpn-exit.sh on    restore a pinned node, otherwise let Tailscale choose
#   vpn-exit.sh off   remember the selection for this device and stop routing
#   vpn-exit.sh list  list exit-node choices for the island (JSON)
#   vpn-exit.sh pick DEVICE_ID NODE_ID|auto:any   switch a running profile
set -euo pipefail
umask 077
fail() { notify-send -a Kessel 'Tailscale exit node' "$1"; exit 1; }
case ${1:-} in
    list)
        # Only the open picker needs the peer list. Never send unrelated peer
        # metadata, keys or the full preferences to the UI.
        auto=$(timeout 3 tailscale debug prefs | jq -c '(.AutoExitNode // "") != ""')
        timeout 5 tailscale status --json | jq -ec --argjson auto "$auto" '
            select(.BackendState == "Running" and (.Self.ID // "") != "") |
            {device: .Self.ID, automatic: $auto, nodes: [
                .Peer[]? | select(.ExitNodeOption and .ID and .TailscaleIPs[0]) |
                {id: .ID, host: (.HostName // .TailscaleIPs[0]), ip: .TailscaleIPs[0],
                 online: (.Online == true), country: (.Location.Country // ""),
                 code: (.Location.CountryCode // ""), city: (.Location.City // "")}
            ] | sort_by(.country, .city, .host)}'
        exit ;;
    pick) [[ $# == 3 && ( $3 == auto:any || $3 =~ ^[a-zA-Z0-9_-]+$ ) ]] || exit 2 ;;
    on|off) ;;
    *) echo 'Usage: vpn-exit.sh on|off|list|pick DEVICE_ID NODE_ID|auto:any' >&2; exit 2 ;;
esac

# Recheck at click time. Don't apply a stale toggle after a profile or route change.
status=$(timeout 4 tailscale status --json --peers=false) || fail 'Cannot read Tailscale status.'
self=$(jq -er 'select(.BackendState == "Running") | .Self.ID | select(type == "string" and test("^[a-zA-Z0-9_-]+$"))' <<<"$status") || fail 'Connect Tailscale first.'
state=${XDG_STATE_HOME:-$HOME/.local/state}/kessel
pin=$state/exit-node-$self
# Never write the full prefs to disk or pass them to the UI.
selection=$(timeout 4 tailscale debug prefs | jq -er '
    if (.AutoExitNode // "") != "" then "auto"
    elif (.ExitNodeID // "") != "" then .ExitNodeID
    elif (.ExitNodeIP // "") != "" then "unresolved"
    else "off" end') || fail 'Cannot read the exit-node selection.'

if [[ $1 == off ]]; then
    [[ $selection != off ]] || exit 0
    target=''
else
    prior=''
    if [[ $1 == pick ]]; then
        [[ $self == "$2" ]] || fail 'Tailscale profile changed. Reopen the exit picker.'
        if [[ $3 != auto:any ]]; then prior=$3; fi
        selection=${prior:-auto}
    else
        [[ $selection == off ]] || exit 0
        if [[ -f $pin ]]; then prior=$(<"$pin"); fi
    fi
    # Resolve the selected stable ID again, never trust an address from the UI.
    target=$(timeout 5 tailscale status --json | jq -er --arg prior "$prior" --arg self "$self" '
        select(.BackendState == "Running" and .Self.ID == $self) |
        first(.Peer[]? | select(.ExitNodeOption and .Online) |
            if $prior == "" then "auto:any" elif .ID == $prior then .TailscaleIPs[0] else empty end)') ||
        fail 'No matching exit node is online. Right-click the shield to choose another.'
    [[ $target == auto:any || $target =~ ^[0-9a-fA-F:.]+$ ]] || fail 'Invalid exit-node address.'
fi

# Only ask polkit for the fixed system CLI and this one preference, never a shell.
if ! error=$(LC_ALL=C timeout 8 tailscale set "--exit-node=$target" 2>&1); then
    case ${error,,} in
        *'access denied'*|*'permission denied'*|*'requires root'*)
            pkexec /usr/bin/tailscale set "--exit-node=$target" || fail 'Authorization cancelled or route change failed.' ;;
        *) fail 'Route change failed. Check Tailscale status and exit-node policy.' ;;
    esac
fi
if [[ $1 == off || $1 == pick ]]; then
    if [[ $selection == auto || $selection == unresolved ]]; then
        rm -f -- "$pin"
    else
        mkdir -p "$state"
        printf '%s\n' "$selection" > "$pin"
    fi
fi
