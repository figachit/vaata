import QtQuick

// Audio track choice, night mode, speed and audio delay. Moving only
// highlights; A (or a click) switches track, ◀▶ adjust options.
SidePanel {
    id: panel
    title: qsTr("Audio")
    // The hints take room only while they show (they're on demand).
    bodyHeight: list.contentHeight + (hint.shown ? hint.height + Theme.px(12) : 0)
    property var mpv
    signal closed()
    onDismissRequested: close()

    function show() {
        open = true
        var sel = -1
        for (var i = 0; i < rows.length; ++i) {
            if (rows[i].kind === "track" && String(rows[i].id) === mpv.aid) { sel = i; break }
            if (sel < 0 && rows[i].kind !== "header") sel = i   // else the first row that isn't a heading
        }
        list.currentIndex = Math.max(0, sel)
        list.forceActiveFocus()
    }
    function close() { open = false; closed() }

    readonly property var speeds: [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]
    property real audioDelay: 0

    readonly property var rows: {
        var out = []
        var list = mpv ? mpv.tracks : []
        for (var i = 0; i < list.length; ++i) {
            var t = list[i]
            if (t.type !== "audio") continue
            var tags = []
            if (t.codec) tags.push(String(t.codec).toUpperCase())
            var ch = t["demux-channel-count"] || t["audio-channels"]
            if (ch) tags.push(ch === 2 ? qsTr("Stereo") : ch === 6 ? "5.1" : ch === 8 ? "7.1" : ch + " ch")
            if (t.external) tags.push(qsTr("External"))
            if (t["default"]) tags.push(qsTr("Default"))
            out.push({ kind: "track", id: t.id, label: (t.lang ? mpv.languageName(t.lang) : qsTr("Unknown")) + (t.title ? " – " + t.title : ""), detail: tags.join(" · ") })
        }
        // The heading names the options below the tracks; with no tracks it would head the whole list.
        if (out.length > 0) out.push({ kind: "header", label: qsTr("Options") })
        out.push({ kind: "night", label: qsTr("Night mode"), detail: qsTr("Evens out loud and quiet scenes") })
        out.push({ kind: "speed", label: qsTr("Speed") })
        out.push({ kind: "delay", label: qsTr("Audio delay") })
        return out
    }

    function valueFor(r) {
        switch (r.kind) {
        case "night": return settings.nightMode ? qsTr("On") : qsTr("Off")
        case "speed": return mpv.speed.toFixed(2).replace(/0$/, "") + "×"
        case "delay": return (audioDelay > 0 ? "+" : "") + audioDelay.toFixed(2) + " s"
        }
        return ""
    }
    function adjust(r, dir) {
        switch (r.kind) {
        case "night": settings.nightMode = !settings.nightMode; break
        case "speed":
            var idx = speeds.indexOf(Math.round(mpv.speed * 100) / 100)
            if (idx < 0) idx = 2
            mpv.setProp("speed", speeds[Math.max(0, Math.min(speeds.length - 1, idx + dir))])
            break
        case "delay":
            audioDelay = Math.round((audioDelay + dir * 0.05) * 100) / 100
            mpv.setProp("audio-delay", audioDelay)
            break
        }
    }

    ListView {
        id: list
        anchors { top: parent.top; left: parent.left; right: parent.right; bottom: hint.shown ? hint.top : parent.bottom }
        clip: true
        spacing: Theme.pad(2)
        model: panel.rows
        delegate: SettingRow {
            width: list.width
            header: modelData.kind === "header"
            label: modelData.label
            detail: modelData.detail || ""
            value: panel.valueFor(modelData)
            adjustable: modelData.kind === "speed" || modelData.kind === "delay"
            selected: modelData.kind === "track" && String(modelData.id) === panel.mpv.aid
            current: ListView.isCurrentItem && list.activeFocus && modelData.kind !== "header"
            onClicked: { list.forceActiveFocus(); list.currentIndex = index; list.activate() }
            onAdjust: (dir) => { list.forceActiveFocus(); list.currentIndex = index; panel.adjust(panel.rows[index], dir) }
        }
        function step(dir) {
            var i = currentIndex + dir
            while (i >= 0 && i < count && panel.rows[i].kind === "header") i += dir
            if (i >= 0 && i < count) currentIndex = i
        }
        Keys.onUpPressed: step(-1)
        Keys.onDownPressed: step(1)
        Keys.onLeftPressed: panel.adjust(panel.rows[currentIndex], -1)
        Keys.onRightPressed: panel.adjust(panel.rows[currentIndex], 1)
        Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; activate() }
        Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; activate() }
        function activate() {
            var r = panel.rows[currentIndex]
            if (r.kind === "track") panel.mpv.setProp("aid", r.id)
            else panel.adjust(r, 1)
        }
    }

    HintBar {
        id: hint
        visible: shown
        anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
        hints: [{ btn: "A", text: qsTr("Select") }, { btn: "◀▶", text: qsTr("Adjust") }, { btn: "B", text: qsTr("Close") }]
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace || e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        // Keep every key inside the panel (see SubtitlePanel).
        e.accepted = true
    }
}
