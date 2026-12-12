// SPDX-License-Identifier: GPL-3.0-or-later
// Europe/Vienna and Europe/Sofia clocks, via `TZ=<zone> date` (no Intl in
// this QML engine -- confirmed), plus the machine's own zone ("here"), read
// fresh each time so a timezone change while travelling shows up without a
// restart. Polls only while `wanted` is true (or on refresh()).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root
    property bool wanted: false
    property string vienna: ""
    property string sofia: ""
    property string here: ""        // HH:mm in the system timezone
    property string hereZone: ""    // its city, e.g. "Vienna" (from /etc/localtime)

    function refresh() { viennaProc.running = true; sofiaProc.running = true; hereProc.running = true }
    onWantedChanged: if (wanted) refresh()
    Connections { target: Time; function onTimeChanged() { if (root.wanted) root.refresh() } }

    Process {
        id: viennaProc
        command: ["env", "TZ=Europe/Vienna", "date", "+%H:%M"]
        stdout: StdioCollector { onStreamFinished: root.vienna = text.trim() }
    }
    Process {
        id: hereProc
        command: ["sh", "-c", "date +%H:%M; readlink /etc/localtime"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                root.here = lines[0] ?? ""
                const zone = (lines[1] ?? "").replace(/^.*zoneinfo\//, "")
                root.hereZone = zone.split("/").pop().replace(/_/g, " ")
            }
        }
    }
    Process {
        id: sofiaProc
        command: ["env", "TZ=Europe/Sofia", "date", "+%H:%M"]
        stdout: StdioCollector { onStreamFinished: root.sofia = text.trim() }
    }
}
