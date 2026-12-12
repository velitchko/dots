// SPDX-License-Identifier: GPL-3.0-or-later
// Calendar (the day-number bubble right of the island): month grid, today,
// world clocks, and the running countdown if there is one.
import QtQuick
import "../.."
import "../../services"
import "../../components"

PanelBase {
    id: root
    title: "Calendar"
    icon: Icons.calendar
    contentWidth: 590

    // ISO 8601 week number (weeks start Monday; week 1 holds the first Thursday).
    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
        const day = t.getUTCDay() || 7
        t.setUTCDate(t.getUTCDate() + 4 - day)
        const jan1 = new Date(Date.UTC(t.getUTCFullYear(), 0, 1))
        return Math.ceil(((t - jan1) / 86400000 + 1) / 7)
    }
    function dayOfYear(d) {
        return Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - new Date(d.getFullYear(), 0, 1)) / 86400000) + 1
    }

    // Timezones polls only on request; refresh directly instead of binding its
    // `wanted` flag, which SummaryView already drives.
    Component.onCompleted: Timezones.refresh()
    Connections { target: Time; function onTimeChanged() { Timezones.refresh() } }

    Row {
        spacing: 12

        Rectangle {
            width: 304
            height: cal.height + 24
            radius: Theme.radiusCard
            color: Theme.card
            Calendar { id: cal; y: 12; width: parent.width - 24; anchors.horizontalCenter: parent.horizontalCenter }
        }

        Column {
            width: 274
            spacing: 12

            // Today
            Rectangle {
                width: parent.width
                height: today.height + 24
                radius: Theme.radiusCard
                color: Theme.card
                Column {
                    id: today
                    x: 16; y: 12
                    width: parent.width - 32
                    spacing: 2
                    Label { text: Time.time; size: Theme.fontBig; font.bold: true; font.features: { "tnum": 1 } }
                    Label { text: Time.dateLong; width: parent.width; elide: Text.ElideRight; color: Theme.subtext }
                    Label {
                        text: `Week ${root.isoWeek(Time.now)} · day ${root.dayOfYear(Time.now)}`
                        color: Theme.subtext
                        size: Theme.fontSmall
                    }
                }
            }

            // Clocks: here (system timezone), then the fixed ones
            Rectangle {
                width: parent.width
                height: clocks.height + 24
                radius: Theme.radiusCard
                color: Theme.card
                Column {
                    id: clocks
                    x: 16; y: 12
                    width: parent.width - 32
                    spacing: 8
                    Repeater {
                        model: [{ name: "Here", zone: Timezones.hereZone, time: Timezones.here !== "" ? Timezones.here : Time.time, icon: Icons.place, tint: Theme.accent2 },
                                { name: "Vienna", zone: "", time: Timezones.vienna, icon: Icons.earth, tint: Theme.accent },
                                { name: "Sofia", zone: "", time: Timezones.sofia, icon: Icons.earth, tint: Theme.accent }]
                        Item {
                            required property var modelData
                            width: clocks.width
                            height: 20
                            Row {
                                spacing: 8
                                anchors.verticalCenter: parent.verticalCenter
                                Glyph { text: modelData.icon; color: modelData.tint; size: Theme.fontSmall + 1; optical: true; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: modelData.name; anchors.verticalCenter: parent.verticalCenter }
                                Label { visible: modelData.zone !== ""; text: modelData.zone; color: Theme.subtext; size: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter }
                            }
                            Label {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.time !== "" ? modelData.time : "--:--"
                                font.bold: true
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }

            // Countdown, only while one runs or is paused; click opens the timer panel.
            Rectangle {
                visible: Timers.cdActive
                width: parent.width
                height: 44
                radius: Theme.radiusCard
                color: tma.containsMouse ? Theme.cardHi : Theme.card
                Row {
                    x: 16
                    spacing: 8
                    anchors.verticalCenter: parent.verticalCenter
                    Glyph { text: Timers.cdRunning ? Icons.sand : Icons.pause; color: Theme.purple; size: Theme.fontSmall + 1; optical: true; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: "Countdown"; anchors.verticalCenter: parent.verticalCenter }
                }
                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: Time.hms(Timers.cdLeft)
                    font.bold: true
                    font.features: { "tnum": 1 }
                    color: Timers.cdRunning ? Theme.text : Theme.subtext
                }
                MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: IslandState.openPanel("timer") }
            }
        }
    }
}
