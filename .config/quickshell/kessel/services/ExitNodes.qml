// SPDX-License-Identifier: GPL-3.0-or-later
// Load the full tailnet only while browsing. Persist stable IDs, never addresses
// or names, and keep each Tailscale profile's choices separate.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    readonly property bool open: IslandState.panel === "vpn"
    readonly property bool loading: fetch.running
    property bool failed: false
    property var directory: ({})
    readonly property var nodes: directory.nodes ?? []
    readonly property string device: directory.device ?? ""
    readonly property bool automatic: directory.automatic === true
    readonly property var current: nodes.find(n => n.id === Vpn.exitNode?.ID)
    readonly property int online: nodes.filter(n => n.online).length
    readonly property int countries: new Set(nodes.map(n => n.country).filter(Boolean)).size

    property var history: ({})
    readonly property var favorites: history[device]?.favorites ?? []
    readonly property var recent: history[device]?.recent ?? []
    FileView {
        id: store
        path: Quickshell.statePath("exit-nodes.json")
        printErrors: false // The file is created on the first favorite or pick.
        onLoaded: {
            try { root.history = JSON.parse(text()) ?? {} } catch (_) { root.history = {} }
        }
        onLoadFailed: root.history = {}
    }
    function save(key, favorites, recent) {
        const next = Object.assign({}, history)
        next[key] = { favorites, recent }
        history = next
        store.setText(JSON.stringify(next))
    }
    function star(id) {
        save(device, favorites.includes(id) ? favorites.filter(x => x !== id) : favorites.concat(id), recent)
    }
    function pick(id) {
        if (device && !Vpn.busy && Vpn.tailscaleUp) Vpn.changeExit(["pick", device, id])
    }
    Connections {
        target: Vpn
        function onExitPicked(device, node) {
            // Authorization may have hidden the panel. Only successful picks count.
            if (node !== "auto:any") {
                const prior = root.history[device] ?? {}
                root.save(device, prior.favorites ?? [], [node].concat((prior.recent ?? []).filter(x => x !== node)).slice(0, 8))
            }
            if (root.open && root.device === device) IslandState.closePanel()
        }
        function onTailscaleUpChanged() { root.refresh() }
    }

    function refresh() {
        if (!open || !Vpn.tailscaleUp) { directory = {}; return }
        if (!fetch.running) fetch.running = true
    }
    onOpenChanged: refresh()
    Component.onCompleted: refresh()
    Timer { running: root.open; interval: 15000; repeat: true; onTriggered: root.refresh() }
    Process {
        id: fetch
        command: [Vpn.exitScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.open || !Vpn.tailscaleUp) return
                try {
                    const data = JSON.parse(text)
                    if (JSON.stringify(root.directory) !== JSON.stringify(data)) root.directory = data
                    root.failed = false
                } catch (_) { root.directory = {}; root.failed = true }
            }
        }
    }
}
