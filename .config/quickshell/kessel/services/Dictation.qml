// SPDX-License-Identifier: GPL-3.0-or-later
// The island owns the opt-in daemon. No systemd unit or global input reader.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string phase: "stopped"
    readonly property bool recording: phase === "recording" || phase === "streaming"
    readonly property bool active: recording || phase === "transcribing"
    property double started: 0
    property int seconds: 0
    property var samples: []
    readonly property int bars: 28
    property real peak: 0
    property double lastFrame: 0

    Process {
        running: true
        command: ["test", "-f", (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/voxtype/kessel.enabled"]
        onExited: code => { if (code === 0) daemon.running = true }
    }
    Process {
        id: daemon
        command: ["voxtype", "--engine", "whisper", "--whisper-mode", "local", "--no-hotkey",
                  "--no-wait-for-modifier-release", "--no-auto-submit", "--no-smart-auto-submit", "daemon"]
        // During a Quickshell reload the outgoing daemon can still own the
        // lock. Retry once after shutdown, not in a persistent restart loop.
        property bool retried: false
        onExited: {
            root.phase = "stopped"
            if (!retried) { retried = true; retry.restart() }
        }
    }
    Timer { id: retry; interval: 1500; onTriggered: daemon.running = true }
    Process {
        id: watcher
        running: daemon.running
        command: ["voxtype", "status", "--follow", "--format", "json"]
        stdout: SplitParser {
            onRead: line => {
                try { root.phase = JSON.parse(line).class ?? "stopped" } catch (_) {}
            }
        }
        onExited: root.phase = "stopped"
    }
    IpcHandler {
        target: "dictation"
        function toggle(): void { root.request(false) }
        function cancel(): void { root.request(true) }
    }
    function request(cancel) {
        if (!daemon.running || !watcher.running || phase === "stopped") {
            Quickshell.execDetached(["notify-send", "Dictation unavailable", "Check Voxtype setup and restart the island."])
            return
        }
        if (control.running || (cancel ? !active : phase === "transcribing")) return
        control.command = ["voxtype", "record"].concat(cancel ? ["cancel"] :
            ["toggle", "--no-auto-submit", "--no-smart-auto-submit", "--no-osd"])
        control.running = true
    }
    Process {
        id: control
        onExited: code => {
            if (code !== 0) Quickshell.execDetached(["notify-send", "Dictation failed", "Check the microphone and voxtype doctor."])
        }
    }

    // The bridge reads Voxtype's audio socket, not a second capture stream.
    // If unavailable, reuse the existing privacy indicator's CAVA meter.
    Process {
        running: root.recording
        command: ["sh", "-c", "if test -x /usr/lib/voxtype/voxtype-audio-bridge; then exec /usr/lib/voxtype/voxtype-audio-bridge; elif command -v voxtype-audio-bridge >/dev/null; then exec voxtype-audio-bridge; fi"]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = JSON.parse(line).peak
                    if (typeof value !== "number") return
                    root.peak = Math.max(root.peak, value)
                    root.lastFrame = Date.now()
                } catch (_) {}
            }
        }
    }
    onRecordingChanged: {
        if (!recording) return
        started = Date.now()
        seconds = 0
        lastFrame = 0
        peak = 0
        samples = []
    }
    Timer {
        running: root.recording
        interval: 50
        repeat: true
        onTriggered: {
            const now = Date.now()
            root.seconds = Math.floor((now - root.started) / 1000)
            const bridged = now - root.lastFrame < 250
            if (bridged || MicLevel.wanted) {
                const v = bridged ? Math.sqrt(Math.min(1, root.peak)) : MicLevel.level
                const previous = root.samples.length ? root.samples : Array(root.bars).fill(0)
                root.samples = previous.slice(1).concat(v)
            } else root.samples = []
            root.peak = 0
        }
    }
}
