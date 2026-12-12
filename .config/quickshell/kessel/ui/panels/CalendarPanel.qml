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

    // Clicked day in the grid (null = show what's coming up).
    property var selDay: null
    Binding { target: Agenda; property: "viewMonth"; value: cal.month }

    function dayLabel(ms) {
        const d = new Date(ms); d.setHours(0, 0, 0, 0)
        const t = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate())
        const diff = Math.round((d - t) / 86400000)
        return diff === 0 ? "Today" : diff === 1 ? "Tomorrow" : Qt.formatDate(d, "ddd d")
    }
    function whenText(e) {
        if (e.allDay) return "All day"
        return Qt.formatTime(new Date(e.start), "HH:mm") + "–" + Qt.formatTime(new Date(e.end), "HH:mm")
    }
    readonly property var shown: selDay ? Agenda.eventsOn(selDay) : Agenda.upcoming(6)

    Column {
        spacing: 12
        Row {
            spacing: 12

            Rectangle {
                width: 304
                height: cal.height + 24
                radius: Theme.radiusCard
                color: Theme.card
                Calendar {
                    id: cal; y: 12; width: parent.width - 24; anchors.horizontalCenter: parent.horizontalCenter
                    marks: Config.calendarEnabled ? (d => Agenda.colorsOn(d)) : null
                    selected: root.selDay
                    onPicked: day => root.selDay = (root.selDay && root.selDay.getTime() === day.getTime()) ? null : day
                }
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

        // Agenda: the clicked day, or what's coming up
        Rectangle {
            visible: Config.calendarEnabled
            width: root.contentWidth
            height: agenda.height + 24
            radius: Theme.radiusCard
            color: Theme.card
            Column {
                id: agenda
                x: 16; y: 12
                width: parent.width - 32
                spacing: 6
                Item {
                    width: parent.width; height: 22
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.selDay ? Qt.formatDate(root.selDay, "dddd, d MMMM") : "Upcoming"
                        font.bold: true
                    }
                    Label {
                        visible: root.selDay !== null
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        text: "Show upcoming"; color: Theme.accent; size: Theme.fontSmall
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.selDay = null }
                    }
                }
                Label {
                    visible: !Agenda.ok && Agenda.error !== ""
                    width: parent.width; wrapMode: Text.WordWrap
                    text: "Calendar unavailable: " + Agenda.error; color: Theme.subtext; size: Theme.fontSmall
                }
                Label {
                    visible: Agenda.ok && root.shown.length === 0
                    text: root.selDay ? "Nothing that day" : "Nothing coming up"
                    color: Theme.subtext; size: Theme.fontSmall
                }
                Repeater {
                    model: root.shown
                    Item {
                        required property var modelData
                        required property int index
                        readonly property bool newDay: !root.selDay && (index === 0 || root.dayLabel(root.shown[index - 1].start) !== root.dayLabel(modelData.start))
                        width: agenda.width
                        height: 34
                        Label {
                            visible: !root.selDay
                            width: 78
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.newDay ? root.dayLabel(modelData.start) : ""
                            color: Theme.subtext; size: Theme.fontSmall; font.bold: true
                        }
                        Rectangle {
                            id: bar
                            x: root.selDay ? 0 : 82
                            width: 3; height: 26; radius: 1.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: modelData.color
                        }
                        Label {
                            id: when
                            x: bar.x + 12; width: 104
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.whenText(modelData)
                            size: Theme.fontSmall; font.features: { "tnum": 1 }
                            color: Theme.subtext
                        }
                        Column {
                            x: when.x + when.width + 6
                            width: parent.width - x
                            anchors.verticalCenter: parent.verticalCenter
                            Label { width: parent.width; text: modelData.title; size: Theme.fontSmall + 0.5 }
                            Label {
                                width: parent.width
                                text: modelData.cal + (modelData.location ? " · " + modelData.location : "")
                                color: Theme.subtext; size: Theme.fontSmall - 1.5
                            }
                        }
                    }
                }
                Label {
                    visible: Agenda.missing.length > 0
                    width: parent.width; wrapMode: Text.WordWrap
                    text: "Not in Thunderbird's offline cache: " + Agenda.missing.join(", ")
                        + ". Tick “Offline support” in the calendar's Properties."
                    color: Theme.subtext; size: Theme.fontSmall - 1
                }
            }
        }
    }
}
