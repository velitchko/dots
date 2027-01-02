// SPDX-License-Identifier: GPL-3.0-or-later
// Separate layer so focus mode can hide the island without hiding the mic.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import ".."
import "../services"
import "../components"

PanelWindow {
    id: root
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors.bottom: true
    margins.bottom: 40
    implicitWidth: 268
    implicitHeight: Theme.islandHeight
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "kessel-dictation"
    visible: Dictation.active || pill.opacity > 0

    Rectangle {
        id: pill
        anchors.centerIn: parent
        width: content.width + 2 * Theme.pad
        height: parent.height
        radius: Theme.radius
        color: Theme.island
        border.width: Theme.borderWidth
        border.color: Theme.a(Theme.accent, 0.55)
        opacity: Dictation.active ? 1 : 0
        scale: 0.94 + 0.06 * opacity
        Behavior on opacity { NumberAnimation { duration: Theme.fadeMs } }
        Behavior on width { NumberAnimation { duration: Theme.fadeMs; easing.type: Easing.OutCubic } }
        Row {
            id: content
            anchors.centerIn: parent
            spacing: 12
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.iconFont
                font.pixelSize: 20
                color: Theme.accent
                text: Icons.mic
            }
            SignalBars {
                anchors.verticalCenter: parent.verticalCenter
                visible: Dictation.recording && Dictation.samples.length > 0
                bars: Dictation.bars
                values: Dictation.samples
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.font
                font.pointSize: Theme.fontSmall
                color: Theme.text
                text: Dictation.phase === "transcribing" ? "Transcribing…" :
                    String(Math.floor(Dictation.seconds / 60)).padStart(2, "0") + ":" + String(Dictation.seconds % 60).padStart(2, "0")
            }
        }
    }
}
