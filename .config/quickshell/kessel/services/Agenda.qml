// SPDX-License-Identifier: GPL-3.0-or-later
// Calendar events, read from Thunderbird's offline cache by
// scripts/desktop/calendar-events.sh (read-only; Thunderbird stays the place
// to create and edit events). Refreshes every Config.calendarRefreshMin, when
// the day changes, and when the calendar panel shows another month. Also sends
// the "starts in 10 min" notification and feeds the island's next-event chip.
// (Named Agenda, not Calendar: components/Calendar.qml is the month grid.)
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

Singleton {
    id: root
    readonly property string script: Quickshell.env("HOME") + "/.config/hypr/scripts/calendar-events.sh"

    property bool ok: false
    property string error: ""
    property var events: []         // { id, cal, color, title, allDay, start, end (ms), location }
    property var missing: []        // requested calendars not in the offline cache
    property var byDay: ({})        // "yyyy-MM-dd" → events touching that local day
    property var next: null         // timed event starting within Config.calendarChipMin (or just started)

    // First day of the month the panel shows; the fetch window always covers it and the next two weeks.
    property date viewMonth: new Date(Time.now.getFullYear(), Time.now.getMonth(), 1)
    onViewMonthChanged: refresh()

    function key(d) { return Qt.formatDate(d, "yyyy-MM-dd") }
    function eventsOn(d) { return byDay[key(d)] || [] }
    function colorsOn(d) {
        const seen = []
        for (const e of eventsOn(d)) if (seen.indexOf(e.color) < 0) seen.push(e.color)
        return seen.slice(0, 3)
    }
    // Events from today on, at most `limit`, for the "Upcoming" list.
    function upcoming(limit) {
        const now = Time.now.getTime()
        return events.filter(e => e.end > now).slice(0, limit)
    }

    function refresh() {
        if (!Config.calendarEnabled || proc.running) { pending = proc.running; return }
        const today = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate())
        const from = viewMonth < today ? viewMonth : today
        const monthEnd = new Date(viewMonth.getFullYear(), viewMonth.getMonth() + 1, 1)
        const soon = new Date(today.getTime() + 15 * 86400000)
        const to = monthEnd > soon ? monthEnd : soon
        const days = Math.ceil((to - from) / 86400000) + 1
        proc.command = [script, "--json", "--from", key(from), "--days", String(days),
                        "--calendars", Config.calendarNames.join(",")]
        proc.running = true
    }
    property bool pending: false

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                let d
                try { d = JSON.parse(text) } catch (e) { root.ok = false; root.error = "calendar-events.sh gave no JSON"; return }
                root.ok = d.ok
                root.error = d.error || ""
                root.missing = d.missing || []
                root.events = d.events || []
                const m = {}
                for (const e of root.events) {
                    // every local day the event touches (end is exclusive)
                    const day = new Date(e.start); day.setHours(0, 0, 0, 0)
                    for (let t = day; t.getTime() < Math.max(e.end, e.start + 1); t = new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1)) {
                        const k = root.key(t); (m[k] = m[k] || []).push(e)
                    }
                }
                root.byDay = m
                root.tick()
            }
        }
        onRunningChanged: if (!running && root.pending) { root.pending = false; root.refresh() }
    }

    // ── per-minute: next-event chip + reminders ─────────────────────────────
    property var notified: ({})     // id@start → true; in memory, so a restart may repeat one reminder
    function tick() {
        const now = Time.now.getTime()
        let nx = null
        for (const e of events) {
            if (e.allDay) continue
            if (e.start > now - 5 * 60000 && e.start - now <= Config.calendarChipMin * 60000) { nx = e; break }
        }
        next = nx
        const lead = Config.calendarReminderMin * 60000
        if (lead <= 0) return
        for (const e of events) {
            if (e.allDay || e.start <= now || e.start - now > lead) continue
            const k = e.id + "@" + e.start
            if (notified[k]) continue
            notified[k] = true
            const mins = Math.max(1, Math.round((e.start - now) / 60000))
            const body = `in ${mins} min · ${Qt.formatTime(new Date(e.start), "HH:mm")}–${Qt.formatTime(new Date(e.end), "HH:mm")} · ${e.cal}`
                + (e.location ? `\n${e.location}` : "")
            Quickshell.execDetached(["notify-send", "-a", "Calendar", "-i", "x-office-calendar", e.title, body])
        }
    }
    Connections {
        target: Time
        function onTimeChanged() {
            root.tick()
            if (Time.time === "00:00") root.refresh()   // new day: today's window moves
        }
    }
    Timer { interval: Math.max(1, Config.calendarRefreshMin) * 60000; running: Config.calendarEnabled; repeat: true; onTriggered: root.refresh() }
    Component.onCompleted: refresh()
}
