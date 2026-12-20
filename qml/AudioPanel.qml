import QtQuick

// Audio track, night mode, speed and audio delay. Moving only highlights; ◀▶
// change the track (or the option) in place, A opens the list of tracks when
// there are several and picks in it. B goes back, then closes.
SidePanel {
    id: panel
    title: qsTr("Audio")
    // The hints take room only while they show (they're on demand).
    hintRoom: hint.shown ? hint.height + Theme.px(12) : 0
    bodyHeight: pageHeight + hintRoom
    property MpvItem mpv
    signal closed()
    onDismissRequested: close()

    function show() {
        resetPages()
        open = true
        rootList.focusStart()
    }
    function close() { open = false; closed() }
    // keep: coming back down from the title keeps the row you left, not the selected one
    function focusPage(keep) {
        if (!open) return
        if (page === "root") rootList.forceActiveFocus()
        else keep ? trackList.forceActiveFocus() : trackList.focusStart()
    }
    onPageChanged: Qt.callLater(focusPage)
    onFocusPageRequested: focusPage(true)

    readonly property var speeds: [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]
    property real audioDelay: 0

    readonly property var tracks: {
        const out = []
        const list = mpv ? mpv.tracks : []
        for (let i = 0; i < list.length; ++i) {
            const t = list[i]
            if (t.type !== "audio") continue
            const tags = []
            if (t.codec) tags.push(String(t.codec).toUpperCase())
            const ch = t["demux-channel-count"] || t["audio-channels"]
            if (ch) tags.push(ch === 1 ? qsTr("Mono") : ch === 2 ? qsTr("Stereo") : ch === 6 ? "5.1" : ch === 8 ? "7.1" : qsTr("%1 channels").arg(ch))
            if (t.external) tags.push(qsTr("External"))
            if (t["default"]) tags.push(qsTr("Default"))
            out.push({ id: t.id, label: mpv.trackName(t.lang || "", t.title || ""), detail: tags.join(" · ") })
        }
        return out
    }
    function trackIndex() {
        for (let i = 0; i < tracks.length; ++i) if (String(tracks[i].id) === mpv.aid) return i
        return 0
    }
    function trackLabel() { return tracks.length ? tracks[trackIndex()].label : "" }
    function cycleTrack(dir) {
        if (tracks.length < 2) return
        mpv.setProp("aid", tracks[(trackIndex() + dir + tracks.length) % tracks.length].id)
    }

    readonly property var rootRows: {
        const r = []
        if (tracks.length === 0) r.push({ id: "track", kind: "info", label: qsTr("Audio track"), value: qsTr("None in this video") })
        else if (tracks.length === 1) r.push({ id: "track", kind: "info", label: qsTr("Audio track"), value: tracks[0].label })
        else r.push({ id: "track", label: qsTr("Audio track"), adjustable: true, chevron: true, value: function() { return panel.trackLabel() } })
        r.push({ id: "sep", kind: "separator" })
        r.push({ id: "night", label: qsTr("Night mode"), detail: qsTr("Evens out loud and quiet scenes"),
                 toggle: function() { return settings.nightMode } })
        r.push({ id: "speed", label: qsTr("Playback speed"), adjustable: true, value: function() { return mpv.speed.toFixed(2).replace(/0$/, "") + "×" } })
        r.push({ id: "delay", label: qsTr("Audio delay"), adjustable: true,
                 value: function() { return (panel.audioDelay > 0 ? "+" : "") + panel.audioDelay.toFixed(2) + " s" } })
        return r
    }
    readonly property var trackRows: tracks.map(function(t) {
        return { id: "t" + t.id, kind: "opt", label: t.label, detail: t.detail, selected: function() { return String(t.id) === panel.mpv.aid } }
    })

    function adjust(row, dir) {
        switch (row.id) {
        case "track": cycleTrack(dir); break
        case "night": settings.nightMode = !settings.nightMode; break
        case "speed":
            let idx = speeds.indexOf(Math.round(mpv.speed * 100) / 100)
            if (idx < 0) idx = 2
            mpv.setProp("speed", speeds[Math.max(0, Math.min(speeds.length - 1, idx + dir))])
            break
        case "delay":
            audioDelay = Math.round((audioDelay + dir * 0.05) * 100) / 100
            mpv.setProp("audio-delay", audioDelay)
            break
        }
    }

    PanelPage {
        host: panel
        name: "root"
        wanted: rootList.contentHeight
        PanelList {
            id: rootList
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: panel.rootRows
            onActivated: (row) => {
                if (row.id === "track") panel.push("tracks", qsTr("Audio track"))
                else panel.adjust(row, 1)
            }
            onAdjusted: (row, dir) => { if (row.id !== "night") panel.adjust(row, dir) }   // a switch flips with A only
        }
    }
    PanelPage {
        host: panel
        name: "tracks"
        wanted: trackList.contentHeight
        PanelList {
            id: trackList
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: panel.trackRows
            onActivated: (row) => { for (let i = 0; i < panel.tracks.length; ++i) if ("t" + panel.tracks[i].id === row.id) panel.mpv.setProp("aid", panel.tracks[i].id) }
        }
    }

    HintBar {
        id: hint
        visible: shown
        anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
        hints: panel.page === "root" ? [{ btn: "A", text: qsTr("Choose") }, { btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Close") }]
                                     : [{ btn: "A", text: qsTr("Choose") }, { btn: "B", text: qsTr("Back") }]
    }

    // Space selects here, as Enter does: the player's play and pause is for the video.
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space) { keyInjector.spaceAsEnter(false, e.isAutoRepeat); e.accepted = true } }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Space) keyInjector.spaceAsEnter(true, e.isAutoRepeat)
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat && !pop()) close() }
        else if (e.key === Qt.Key_Up && depth > 0) focusCrumb()
        else if (e.key === Qt.Key_F2) close()
        else app.keyMissed(e)
        // Keep every key inside the panel (see SubtitlePanel).
        e.accepted = true
    }
}
