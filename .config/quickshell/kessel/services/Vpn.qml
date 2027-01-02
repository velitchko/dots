// SPDX-License-Identifier: GPL-3.0-or-later
// VPN status: Tailscale (mesh + exit-node mode), a non-Tailscale kernel
// WireGuard tunnel (e.g. a wg-quick ProtonVPN config), and OpenConnect.
// Tailscale mesh alone never sets fullTunnel -- it doesn't change the
// egress IP. `ip -o link show type wireguard` is used instead of `wg show`
// specifically because Tailscale's tailscale0 is a userspace TUN, not a
// kernel wireguard-type link, so it never shows up there.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property bool tailscaleAvailable: _tailscaleAvailable
    readonly property bool tailscaleUp: _tailscaleUp
    readonly property string tailscaleIp: _tailscaleIp
    readonly property bool exitNodeSelected: exitNode !== null
    readonly property bool exitNodeActive: exitNodeSelected && exitNode.Online === true
    readonly property string exitAddress: (exitNode?.TailscaleIPs?.[0] ?? "").split("/")[0]
    readonly property bool busy: change.running
    readonly property bool wgAvailable: _wgAvailable
    readonly property string wgInterface: _wgInterface
    readonly property bool openconnectAvailable: _openconnectAvailable
    readonly property bool openconnectUp: _openconnectUp

    readonly property bool fullTunnel: exitNodeActive || wgInterface !== "" || openconnectUp
    readonly property bool anyBackendAvailable: tailscaleAvailable || wgAvailable || openconnectAvailable

    readonly property string tooltip: {
        const lines = []
        if (exitNodeSelected) {
            const label = exitAddress ? " · " + exitAddress : ""
            const state = exitNodeActive ? "" : exitNode.Online === false ? " offline" : " connecting…"
            lines.push("Tailscale exit" + state + label)
        } else if (wgInterface !== "") lines.push(`WireGuard (${wgInterface})`)
        else if (openconnectUp) lines.push("OpenConnect")
        else lines.push(tailscaleUp ? "Tailscale mesh · exit off" : "VPN disconnected")
        if (geoIp) lines.push(geoIp + (geoLabel ? " · " + geoLabel : ""))
        if (busy) lines.push("Updating exit route…")
        else if (tailscaleUp) {
            lines.push(exitNodeSelected ? "Click to disable · Right-click to switch" : "Click to choose an exit node")
        }
        else if (tailscaleAvailable) lines.push("Connect Tailscale to use an exit node")
        return lines.join("\n")
    }
    readonly property string exitScript: Quickshell.env("HOME") + "/.config/hypr/scripts/vpn-exit.sh"
    signal exitPicked(string device, string node)
    function toggleExit() {
        if (busy) return
        if (exitNodeSelected) changeExit(["off"])
        else IslandState.openPanel("vpn")
    }
    function changeExit(args) {
        if (busy || !tailscaleUp) return
        change.command = [exitScript].concat(args)
        change.running = true
    }
    Process {
        id: change
        onExited: code => {
            if (code === 0 && command[1] === "pick") root.exitPicked(command[2], command[3])
            refreshAfterChange.restart()
        }
    }
    // Let an in-flight pre-click probe finish before reading the new route.
    Timer {
        id: refreshAfterChange
        interval: 200
        onTriggered: { if (proc.running) restart(); else root.refresh() }
    }

    // The automatic exit can change without the tunnel ever going down. Don't
    // show an old location while the new route settles, even on A → B → A.
    readonly property string backendKey: exitNodeSelected
        ? (exitNodeActive ? `exit:${exitNode.ID ?? ""}:${exitAddress}` : "")
        : wgInterface !== "" ? "wg:" + wgInterface : openconnectUp ? "oc" : ""
    property string geoIp: ""
    property string geoLabel: ""
    property int generation: 0
    property double lastLookup: 0
    onBackendKeyChanged: {
        generation++
        geoIp = ""
        geoLabel = ""
        lookup.stop()
        if (backendKey) lookup.restart()
    }
    Timer {
        id: lookup
        interval: 750
        onTriggered: {
            if (!root.backendKey) return
            if (geoProc.running) { restart(); return }
            geoProc.generation = root.generation
            root.lastLookup = Date.now()
            geoProc.running = true
        }
    }
    Process {
        id: geoProc
        property int generation: -1
        command: ["curl", "-fs", "--max-time", "3", "https://ipinfo.io/json"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (geoProc.generation === root.generation && root.backendKey) {
                    try {
                        const j = JSON.parse(text)
                        root.geoIp = j.ip ?? ""
                        root.geoLabel = (j.city && j.country) ? `${j.city}, ${j.country}` : ""
                    } catch (e) { root.geoIp = ""; root.geoLabel = "" }
                }
            }
        }
    }

    property bool _tailscaleAvailable: false
    property bool _tailscaleUp: false
    property string _tailscaleIp: ""
    property var exitNode: null
    property bool _wgAvailable: false
    property string _wgInterface: ""
    property bool _openconnectAvailable: false
    property bool _openconnectUp: false

    Process {
        id: proc
        command: ["sh", "-c", `
if command -v tailscale >/dev/null 2>&1; then
  # While automatic selection is unresolved, status has no ExitNodeStatus.
  # Forward only a boolean from prefs, never the full preferences.
  ts=$(timeout 3 tailscale status --json --peers=false 2>/dev/null)
  state=available
  case "$ts" in
    *'"ExitNodeStatus"'*) ;;
    *'"Running"'*)
      timeout 2 tailscale debug prefs 2>/dev/null |
        jq -e '[.AutoExitNode, .ExitNodeID, .ExitNodeIP] | any(. != null and . != "")' >/dev/null && state=pending ;;
  esac
  printf '%s\\n' "$state" "$ts"
else
  echo unavailable
fi
echo "==END_TS=="
if command -v ip >/dev/null 2>&1; then
  echo "WGAVAIL=1"
  ip -o link show type wireguard 2>/dev/null
else
  echo "WGAVAIL=0"
fi
echo "==END_WG=="
if command -v openconnect >/dev/null 2>&1; then
  echo "OCAVAIL=1"
else
  echo "OCAVAIL=0"
fi
if pgrep -x openconnect >/dev/null 2>&1; then
  echo "OCPROC=1"
  ip -o link show type tun 2>/dev/null | grep -v ' tailscale0:' | grep -q 'UP' && echo "OCTUN=1" || echo "OCTUN=0"
else
  echo "OCPROC=0"
  echo "OCTUN=0"
fi
`]
        stdout: StdioCollector { onStreamFinished: root.parse(text) }
    }
    function refresh() { if (!proc.running && !busy) proc.running = true }
    function hovered() {
        refresh()
        // Catch a changed public IP after a reboot too short to see offline.
        if (backendKey && Date.now() - lastLookup > 60000 && !geoProc.running) lookup.restart()
    }
    Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

    function parse(t) {
        const [tsBlock, afterTs] = t.split("==END_TS==\n")
        if (afterTs === undefined) return // truncated probe output: skip this tick, retry next
        const [wgBlock, ocBlock] = afterTs.split("==END_WG==\n")
        if (ocBlock === undefined) return

        const tsNl = tsBlock.indexOf("\n")
        const tsFirst = tsNl === -1 ? tsBlock : tsBlock.slice(0, tsNl)
        root._tailscaleAvailable = tsFirst === "available" || tsFirst === "pending"
        let tsUp = false, tsIp = "", node = null
        if (root._tailscaleAvailable) {
            try {
                const json = JSON.parse(tsBlock.slice(tsNl + 1))
                tsUp = json.BackendState === "Running"
                tsIp = (json.Self && json.Self.TailscaleIPs && json.Self.TailscaleIPs[0]) || ""
                // tailscale status --json keeps reporting the last-selected
                // ExitNodeStatus even once Tailscale is fully Stopped, so
                // this must also require the backend to actually be running.
                if (tsUp) node = json.ExitNodeStatus ?? (tsFirst === "pending" ? {} : null)
            } catch (e) { /* daemon down / bad JSON: keep defaults */ }
        }
        root._tailscaleUp = tsUp
        root._tailscaleIp = tsIp
        root.exitNode = node

        const wgLines = wgBlock.split("\n")
        root._wgAvailable = wgLines[0] === "WGAVAIL=1"
        let wgIface = ""
        for (const l of wgLines.slice(1)) {
            const m = l.match(/^\d+:\s+(\S+?)[@:]/)
            if (m) { wgIface = m[1]; break }
        }
        root._wgInterface = wgIface

        const ocLines = ocBlock.split("\n")
        root._openconnectAvailable = ocLines[0] === "OCAVAIL=1"
        // both the process and its tunnel interface must be up: pgrep alone
        // is true for the whole auth/handshake window before any tunnel
        // exists, which would light the icon and cache the real, non-VPN
        // egress IP under the OpenConnect label
        root._openconnectUp = ocLines[1] === "OCPROC=1" && ocLines[2] === "OCTUN=1"
    }
}
