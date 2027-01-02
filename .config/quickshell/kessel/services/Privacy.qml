// SPDX-License-Identifier: GPL-3.0-or-later
// Privacy indicators: microphone, camera and screen sharing in use.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire

Singleton {
    id: root
    // Voxtype can capture via ALSA without appearing as a PipeWire app.
    readonly property bool mic: Dictation.recording || Audio.recorders.length > 0
    readonly property string micApps: {
        const apps = Audio.recorders.map(n => Audio.appName(n))
        if (Dictation.recording && !apps.some(name => /voxtype/i.test(name))) apps.push("Voxtype")
        return apps.join(", ")
    }
    property bool v4l2Open: false
    readonly property bool camera: Audio.cameras.length > 0 || v4l2Open
    property int screencasts: 0
    readonly property bool sharing: screencasts > 0 || Recorder.recording
    readonly property bool screen: sharing || screenshotPulse.running
    // Single-frame captures can finish before the island paints even once.
    function screenshotTaken() { screenshotPulse.restart() }
    Timer { id: screenshotPulse; interval: 2000 }
    readonly property bool any: mic || camera || screen

    // Cameras opened directly (not via PipeWire): our processes holding /dev/video*.
    // For each camera user (those, plus PipeWire camera clients passed as args)
    // the probe prints the process and its ancestors, so the pill can jump to the
    // app's window: browsers open the camera in a helper process, not the one
    // that owns the window.
    property var camChains: []        // [[pid, ppid, …], …]
    PwObjectTracker { objects: Audio.cameras }   // fills their application.process.id
    readonly property var pwCamPids: Audio.cameras.map(n => (n.properties ?? {})["application.process.id"] ?? "").filter(p => p !== "")
    Process {
        id: camProbe
        command: ["python", "-S", Quickshell.env("HOME") + "/.config/hypr/scripts/camera-users.py"].concat(root.pwCamPids)
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                root.v4l2Open = (lines.shift() ?? "") === "v4l2:yes"
                root.camChains = lines.filter(l => l.trim() !== "").map(l => l.trim().split(/\s+/).map(Number))
            }
        }
    }
    Timer { interval: 4000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!camProbe.running) camProbe.running = true }

    // Click on the camera icon: there's no general way to "mute" a webcam (only
    // killing the app stops it), so jump to the window of the app using it.
    function focusCamera() {
        if (!camProbe.running) camProbe.running = true
        for (const chain of camChains)
            for (const pid of chain) {
                const t = Hypr.toplevels.find(w => w.lastIpcObject?.pid === pid)
                if (t) { IslandState.closePanel(); Hypr.focusWindow(t); return true }
            }
        return false
    }

    // Hyprland: "screencast>>STATE,OWNER" (1 = started, 0 = stopped)
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "screencast") return
            const started = (event.data || "").split(",")[0] === "1"
            root.screencasts = Math.max(0, root.screencasts + (started ? 1 : -1))
        }
    }
}
