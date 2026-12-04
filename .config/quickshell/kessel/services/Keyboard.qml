// SPDX-License-Identifier: GPL-3.0-or-later
// Keyboard layout of the main keyboard (the one Hyprland marks "main"), read
// from `hyprctl devices -j` and re-read on Hyprland's activelayout event.
// The island's layout pill only shows when more than one layout is configured.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root
    property var layouts: []          // e.g. ["us", "bg", "de"]
    property int index: 0
    property string keymap: ""        // e.g. "Bulgarian (traditional phonetic)"
    readonly property bool multi: layouts.length > 1
    readonly property string code: (layouts[index] ?? "").toUpperCase()

    function refresh() { probe.running = true }
    function next() { cycle.running = true }

    Process {
        id: probe
        running: true
        command: ["sh", "-c", "hyprctl devices -j | jq -c '[.keyboards[] | select(.main)][0] // .keyboards[0] | {layout, active_layout_index, active_keymap}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text)
                    root.layouts = (j.layout || "").split(",").map(s => s.trim()).filter(s => s !== "")
                    root.index = Math.max(0, j.active_layout_index ?? 0)
                    root.keymap = j.active_keymap ?? ""
                } catch (e) {}
            }
        }
    }
    Process { id: cycle; command: ["hyprctl", "switchxkblayout", "all", "next"] }
    Connections {
        target: Hyprland
        // activelayout: switch happened; configreloaded: layouts may have changed
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded") root.refresh()
        }
    }
}
