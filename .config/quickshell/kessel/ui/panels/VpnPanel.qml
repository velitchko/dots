// SPDX-License-Identifier: GPL-3.0-or-later
// Browsing never changes a route. Only a concrete server or an explicit
// automatic choice starts the change (and the system authorization prompt).
import QtQuick
import "../.."
import "../../services"
import "../../components"

PanelBase {
    id: root
    title: "Exit nodes"
    icon: Icons.shieldLock
    contentWidth: 500
    contentHeight: 494
    property int tab: 0
    property string country: ""
    property string city: ""
    readonly property string query: search.text.trim().toLowerCase()
    readonly property bool browsing: country !== "" && !query
    readonly property string place: city || country
    readonly property var results: rows()
    headerExtra: Label {
        height: 26
        size: Theme.fontSmall
        color: Theme.subtext
        text: ExitNodes.nodes.length ? `${ExitNodes.online} online · ${ExitNodes.countries} countries` : ""
    }

    function flag(code) {
        const cc = code.toUpperCase()
        return /^[A-Z]{2}$/.test(cc) ? String.fromCodePoint(127397 + cc.charCodeAt(0), 127397 + cc.charCodeAt(1)) : ""
    }
    function location(n) { return [n.city, n.country].filter(Boolean).join(", ") || "Other devices" }
    function server(n) {
        return { kind: "node", title: n.host, detail: location(n), code: n.code, online: n.online, id: n.id }
    }
    function groups(nodes, field) {
        const groups = new Map()
        for (const n of nodes) {
            const name = n[field] || "Other devices"
            if (!groups.has(name)) groups.set(name, { kind: field, title: name, code: n.code, count: 0, total: 0 })
            const item = groups.get(name)
            item.total++
            if (n.online) item.count++
            item.online = item.count > 0
            item.detail = `${item.count} / ${item.total} online`
        }
        return Array.from(groups.values())
    }
    function areaChoice(name, nodes) {
        const choices = nodes.filter(n => n.online)
        return { kind: "area", title: "Use any in " + name, detail: "Pick one online server and keep it pinned",
                 online: choices.length > 0, choices }
    }
    function rows() {
        const nodes = ExitNodes.nodes
        if (!nodes.length) return []
        if (query) {
            const terms = query.split(/\s+/)
            const matches = nodes.filter(n => {
                const hay = [n.country, n.code, n.city, n.host, n.ip].join(" ").toLowerCase()
                return terms.every(t => hay.includes(t))
            })
            const items = matches.map(server)
            // Scope the shortcut to exact location matches, not a hostname that
            // happens to contain the same letters. Disambiguate namesakes.
            const areas = new Map()
            for (const n of matches) {
                const name = n.country.toLowerCase() === query || n.code.toLowerCase() === query ? n.country
                    : n.city.toLowerCase() === query ? location(n) : ""
                if (!name) continue
                if (!areas.has(name)) areas.set(name, [])
                areas.get(name).push(n)
            }
            return Array.from(areas, ([name, group]) => areaChoice(name, group)).concat(items)
        }
        if (tab !== 0) {
            const ids = tab === 1 ? ExitNodes.favorites : ExitNodes.recent
            return ids.map(id => nodes.find(n => n.id === id)).filter(Boolean).map(server)
        }
        if (!country) return [{ kind: "auto", title: "Automatic", detail: "Let Tailscale choose and switch", online: ExitNodes.online > 0 }]
            .concat(groups(nodes, "country"))
        const area = nodes.filter(n => (n.country || "Other devices") === country && (!city || n.city === city))
        if (!area.length) return []
        const items = !city && area.every(n => n.city) ? groups(area, "city") : area.map(server)
        if (area[0].country && (!city || area.length > 1)) items.unshift(areaChoice(place, area))
        return items
    }
    function activate(row) {
        if (!row || Vpn.busy) return
        if (row.kind === "country") country = row.title
        else if (row.kind === "city") city = row.title
        else if (row.online) {
            if (row.kind === "area") ExitNodes.pick(row.choices[Math.floor(Math.random() * row.choices.length)].id)
            else ExitNodes.pick(row.kind === "auto" ? "auto:any" : row.id)
        }
    }
    function back() {
        if (query) search.text = ""
        else if (city) city = ""
        else if (country) country = ""
        else IslandState.closePanel()
    }
    onActiveFocusChanged: if (activeFocus) search.focusInput()
    onResultsChanged: { list.currentIndex = results.length ? 0 : -1; list.positionViewAtBeginning() }
    SearchField {
        id: search
        width: parent.width
        placeholder: "Search country, city, hostname or IP"
        onAccepted: root.activate(root.results[list.currentIndex])
        onUp: list.decrementCurrentIndex()
        onDown: list.incrementCurrentIndex()
        input.Keys.onEscapePressed: root.back()
    }
    Row {
        y: 50
        spacing: 6
        visible: !root.browsing && !root.query
        Repeater {
            model: ["Locations", "★ Favorites", "Recent"]
            Rectangle {
                id: tabButton
                required property int index
                required property string modelData
                width: (root.contentWidth - 12) / 3
                height: 32
                radius: 11
                color: root.tab === index ? Theme.a(Theme.accent, 0.18) : tabMouse.containsMouse ? Theme.cardHi : Theme.card
                Label {
                    anchors.centerIn: parent
                    size: Theme.fontSmall
                    text: tabButton.modelData
                    color: root.tab === tabButton.index ? Theme.accent : Theme.subtext
                }
                MouseArea {
                    id: tabMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    onClicked: root.tab = tabButton.index
                }
            }
        }
    }
    Row {
        y: 50
        spacing: 8
        visible: root.browsing || !!root.query
        IconButton { icon: Icons.back; onClicked: root.back() }
        Label {
            height: 32
            text: root.query ? `${root.results.filter(r => r.kind === "node").length} matching servers` : [root.country, root.city].filter(Boolean).join("  /  ")
            color: Theme.accent
        }
    }
    ListView {
        id: list
        y: 92
        width: parent.width
        height: 368
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results
        highlightMoveDuration: 100
        highlight: Rectangle { radius: 12; color: Theme.card }
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool node: modelData.kind === "node"
            readonly property bool group: modelData.kind === "country" || modelData.kind === "city"
            readonly property bool selected: node ? modelData.id === Vpn.exitNode?.ID : modelData.kind === "auto" && ExitNodes.automatic
            readonly property bool starred: node && ExitNodes.favorites.includes(modelData.id)
            width: list.width
            height: 46
            radius: 12
            color: hover.containsMouse ? Theme.cardHi : "transparent"
            opacity: modelData.online || group ? 1 : 0.55
            MouseArea {
                id: hover
                anchors.fill: parent
                hoverEnabled: true
                enabled: !Vpn.busy && (row.group || row.modelData.online)
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activate(row.modelData)
            }
            Label {
                x: 8; width: 32; height: parent.height
                horizontalAlignment: Text.AlignHCenter
                size: Theme.fontUi + 2
                text: root.flag(row.modelData.code || "") || (row.group || row.node ? Icons.earth : Icons.shuffleOn)
                color: Theme.accent
            }
            Column {
                x: 50; width: parent.width - 156
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; textFormat: Text.PlainText; text: row.modelData.title; color: row.selected ? Theme.accent : Theme.text }
                Label { width: parent.width; textFormat: Text.PlainText; text: row.modelData.detail; size: Theme.fontSmall - 1; color: Theme.subtext }
            }
            Rectangle {
                visible: row.node
                x: parent.width - 92; anchors.verticalCenter: parent.verticalCenter
                width: 7; height: 7; radius: 4
                color: row.modelData.online ? Theme.green : Theme.red
            }
            Glyph {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right; anchors.rightMargin: row.node ? 52 : 14
                text: row.group ? Icons.chevronR : row.selected ? Icons.check : ""
                color: row.selected ? Theme.accent : Theme.subtext
            }
            IconButton {
                anchors.right: parent.right; anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                visible: row.node
                icon: row.starred ? "★" : "☆"
                active: row.starred
                onClicked: ExitNodes.star(row.modelData.id)
            }
        }
        Label {
            anchors.centerIn: parent
            visible: !root.results.length
            color: Theme.subtext
            text: !Vpn.tailscaleUp ? "Connect Tailscale first" : ExitNodes.loading ? "Loading exit nodes…"
                : ExitNodes.failed ? "Could not read Tailscale status" : root.query ? "No matching nodes"
                : root.tab === 1 ? "Star servers to save them here" : root.tab === 2 ? "No recent selections" : "No exit nodes available"
        }
    }
    Label {
        y: 468; height: 26; width: parent.width
        textFormat: Text.PlainText
        color: Vpn.busy ? Theme.yellow : Theme.subtext
        size: Theme.fontSmall
        text: Vpn.busy ? "Applying exit route…" : Vpn.exitNodeSelected ? "Current: " + (ExitNodes.current?.host || Vpn.exitAddress || "Connecting…")
            : "Exit routing off · Choose a destination to connect"
    }
}
