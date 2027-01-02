// SPDX-License-Identifier: GPL-3.0-or-later
// Spectrum for music, amplitude history for dictation. Inputs are normalized.
import QtQuick
import ".."

Row {
    id: root
    required property int bars
    required property var values
    property bool active: true
    spacing: 2
    height: 22
    Repeater {
        model: root.bars
        Rectangle {
            required property int index
            readonly property real v: root.active ? (root.values[index] ?? 0) : 0
            width: 3
            height: Math.max(3, v * root.height)
            radius: 1.5
            anchors.verticalCenter: parent.verticalCenter
            color: Qt.rgba(Theme.accent.r + (Theme.accent3.r - Theme.accent.r) * index / root.bars,
                           Theme.accent.g + (Theme.accent3.g - Theme.accent.g) * index / root.bars,
                           Theme.accent.b + (Theme.accent3.b - Theme.accent.b) * index / root.bars, 1)
            opacity: root.active ? 0.55 + 0.45 * v : 0.35
            Behavior on height { NumberAnimation { duration: 60 } }
        }
    }
}
