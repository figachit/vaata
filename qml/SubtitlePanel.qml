import QtQuick

// Subtitle picker beside the playing video. Moving through the list only
// highlights; A (or a click) switches to that track and the panel stays open
// so the result is visible. B closes. LB/RB or ▲ to the tab row switch tabs.
SidePanel {
    id: panel
    title: qsTr("Subtitles")
    // The card fits the open tab and grows or shrinks when the tab changes.
    bodyHeight: tabRow.height + (tab === 0 ? Theme.px(14) + trackList.contentHeight
                                 : tab === 1 ? Theme.px(14) + styleList.contentHeight
                                 : onlineEmpty.visible ? Theme.px(14) + onlineEmpty.height
                                 : onlineList.anchors.topMargin + Math.max(onlineList.contentHeight, 0))
                + (hint.shown ? hint.height + Theme.px(12) : 0)
    property var mpv
    property var info: ({})
    property int tab: 0                // 0 tracks, 1 style, 2 online
    property var onlineResults: []
    property string onlineStatus: ""
    // Why there are no online results, for an illustrated state: "nokey",
    // "none" or "error" ("" while searching, downloading or with results).
    property string onlineKind: ""
    property bool searchedOnline: false
    property string searchFor: ""       // video the last search was for
    property string downloadFor: ""     // video the running download is for
    signal closed()
    signal subtitleAdded(string path)
    onDismissRequested: close()

    function show() {
        tab = 0
        open = true
        var sel = 0
        for (var i = 0; i < tracks.length; ++i)
            if (String(tracks[i].id) === mpv.sid) sel = i
        trackList.currentIndex = sel
        trackList.forceActiveFocus()
    }
    function close() {
        open = false
        closed()
    }
    // A new video (Play next): the old search results are for the old one.
    onInfoChanged: {
        searchedOnline = false
        onlineResults = []
        onlineKind = ""
        onlineStatus = ""
        if (tab === 2 && open) searchOnline()
    }

    readonly property var tracks: {
        var out = [{ id: "no", label: qsTr("Off"), detail: "" }]
        var list = mpv ? mpv.tracks : []
        for (var i = 0; i < list.length; ++i) {
            var t = list[i]
            if (t.type !== "sub") continue
            var lang = t.lang ? mpv.languageName(t.lang) : qsTr("Unknown")
            var tags = []
            if (t.codec) tags.push(String(t.codec).toUpperCase().replace("SUBRIP", "SRT").replace("HDMV_PGS_SUBTITLE", "PGS"))
            if (t.external) tags.push(qsTr("External"))
            if (t.forced) tags.push(qsTr("Forced"))
            if (t["hearing-impaired"]) tags.push("SDH")
            if (t["default"]) tags.push(qsTr("Default"))
            out.push({ id: t.id, label: lang + (t.title ? " – " + t.title : ""), detail: tags.join(" · ") })
        }
        return out
    }

    // --- Tabs ----------------------------------------------------------------
    Row {
        id: tabRow
        spacing: Theme.px(6)
        ButtonGlyph { visible: app.hintsShown && !keyInjector.mouseActive; btn: "LB"; size: Theme.px(22); anchors.verticalCenter: parent.verticalCenter }
        Repeater {
            model: [qsTr("Tracks"), qsTr("Style"), qsTr("Online")]
            Rectangle {
                readonly property bool sel: index === panel.tab
                height: Theme.px(34)
                width: tabLabel.implicitWidth + Theme.px(24)
                radius: height / 2
                color: sel && tabFocus.activeFocus ? Theme.text : sel ? Theme.fillSelected : "transparent"
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { panel.switchTab(index - panel.tab); panel.focusContent() }
                    hoverEnabled: true
                }
                Text {
                    id: tabLabel
                    anchors.centerIn: parent
                    text: modelData
                    color: parent.sel && tabFocus.activeFocus ? Theme.bg : parent.sel ? Theme.text : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                }
            }
        }
        ButtonGlyph { visible: app.hintsShown && !keyInjector.mouseActive; btn: "RB"; size: Theme.px(22); anchors.verticalCenter: parent.verticalCenter }
    }
    // Focus target for the tab row (the pills highlight while it has focus).
    Item {
        id: tabFocus
        Keys.onLeftPressed: panel.switchTab(-1)
        Keys.onRightPressed: panel.switchTab(1)
        Keys.onDownPressed: panel.focusContent()
        Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; panel.focusContent() }
        Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; panel.focusContent() }
    }

    function switchTab(delta) {
        var t = Math.max(0, Math.min(2, tab + delta))
        if (t === tab) return
        tab = t
        if (tab === 2 && !searchedOnline) searchOnline()
    }
    function focusContent() {
        if (tab === 0) trackList.forceActiveFocus()
        else if (tab === 1) styleList.forceActiveFocus()
        else onlineList.forceActiveFocus()
    }

    // --- Tracks --------------------------------------------------------------
    ListView {
        id: trackList
        visible: panel.tab === 0
        anchors { top: tabRow.bottom; topMargin: Theme.px(14); left: parent.left; right: parent.right; bottom: hint.shown ? hint.top : parent.bottom }
        clip: true
        spacing: Theme.px(2)
        model: panel.tracks
        highlightMoveDuration: 120
        delegate: SettingRow {
            width: trackList.width
            label: modelData.label
            detail: modelData.detail
            selected: String(modelData.id) === panel.mpv.sid || (modelData.id === "no" && (panel.mpv.sid === "no" || panel.mpv.sid === ""))
            current: ListView.isCurrentItem && trackList.activeFocus
            onClicked: { trackList.forceActiveFocus(); trackList.currentIndex = index; trackList.activate() }
        }
        Keys.onUpPressed: if (currentIndex === 0) tabFocus.forceActiveFocus(); else decrementCurrentIndex()
        function activate() {
            var t = panel.tracks[currentIndex]
            if (t) panel.mpv.setProp("sid", t.id === "no" ? "no" : t.id)
        }
        Keys.onReturnPressed: (e) => { if (e.isAutoRepeat) return; activate() }
        Keys.onEnterPressed: (e) => { if (e.isAutoRepeat) return; activate() }
    }

    // --- Style ---------------------------------------------------------------
    readonly property var colors: [
        { name: qsTr("White"), value: "#FFFFFFFF" }, { name: qsTr("Yellow"), value: "#FFFFE14D" },
        { name: qsTr("Cyan"), value: "#FF7FE6FF" }, { name: qsTr("Green"), value: "#FF9BF29B" },
        { name: qsTr("Gray"), value: "#FFC8C8C8" },
    ]
    readonly property var backgrounds: [qsTr("Outline"), qsTr("Box"), qsTr("None")]
    function colorIndex() {
        for (var i = 0; i < colors.length; ++i) if (colors[i].value === settings.subColor) return i
        return 0
    }
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    readonly property var styleRows: [
        { key: "delay", label: qsTr("Delay") },
        { key: "size", label: qsTr("Size") },
        { key: "leading", label: qsTr("Line height") },
        { key: "pos", label: qsTr("Position") },
        { key: "color", label: qsTr("Color") },
        { key: "bg", label: qsTr("Background") },
        { key: "place", label: qsTr("Ignore embedded styling") },
        { key: "reset", label: qsTr("Reset to defaults") },
    ]
    function styleValue(key) {
        switch (key) {
        case "delay": var d = panel.mpv.subDelay; return (d > 0 ? "+" : "") + d.toFixed(1) + " s"
        case "size": return Math.round(settings.subScale * 100) + "%"
        case "leading": return settings.subLeading.toFixed(2)
        case "pos": return settings.subPos >= 100 ? qsTr("Bottom") : settings.subPos + "%"
        case "color": return colors[colorIndex()].name
        case "bg": return backgrounds[settings.subBackground] || backgrounds[0]
        case "place": return settings.subStandardPlacement ? qsTr("On") : qsTr("Off")
        }
        return ""
    }
    function adjust(key, dir, fast) {
        switch (key) {
        case "delay": mpv.setProp("sub-delay", Math.round((mpv.subDelay + dir * (fast ? 0.5 : 0.1)) * 10) / 10); break
        case "size": settings.subScale = Math.round(clamp(settings.subScale + dir * 0.1, 0.5, 2.5) * 10) / 10; break
        case "leading": settings.subLeading = Math.round(clamp(settings.subLeading + dir * 0.05, 1.0, 2.0) * 100) / 100; break
        case "pos": settings.subPos = clamp(settings.subPos + dir * 2, 50, 100); break
        case "color": settings.subColor = colors[(colorIndex() + dir + colors.length) % colors.length].value; break
        case "bg": settings.subBackground = (settings.subBackground + dir + 3) % 3; break
        case "place": settings.subStandardPlacement = !settings.subStandardPlacement; break
        }
    }

    ListView {
        id: styleList
        visible: panel.tab === 1
        anchors { top: tabRow.bottom; topMargin: Theme.px(14); left: parent.left; right: parent.right; bottom: hint.shown ? hint.top : parent.bottom }
        clip: true
        spacing: Theme.px(2)
        model: panel.styleRows
        delegate: SettingRow {
            width: styleList.width
            label: modelData.label
            value: panel.styleValue(modelData.key)
            adjustable: modelData.key !== "reset"
            current: ListView.isCurrentItem && styleList.activeFocus
            onClicked: { styleList.forceActiveFocus(); styleList.currentIndex = index; styleList.activate() }
            onAdjust: (dir) => { styleList.forceActiveFocus(); styleList.currentIndex = index; panel.adjust(panel.styleRows[index].key, dir, false) }
        }
        Keys.onUpPressed: if (currentIndex === 0) tabFocus.forceActiveFocus(); else decrementCurrentIndex()
        Keys.onLeftPressed: (e) => panel.adjust(panel.styleRows[currentIndex].key, -1, e.isAutoRepeat)
        Keys.onRightPressed: (e) => panel.adjust(panel.styleRows[currentIndex].key, 1, e.isAutoRepeat)
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        function activate() {
            if (panel.styleRows[currentIndex].key === "reset") {
                mpv.setProp("sub-delay", 0)
                settings.subScale = 1.0; settings.subPos = 100
                settings.subLeading = 1.4   // (the font is chosen in Settings only)
                settings.subColor = "#FFFFFFFF"; settings.subBackground = 0
                settings.subStandardPlacement = false
            } else {
                panel.adjust(panel.styleRows[currentIndex].key, 1, false)
            }
        }
    }

    // --- Online --------------------------------------------------------------
    function searchOnline() {
        searchedOnline = true
        searchFor = info.path || ""
        onlineResults = []
        if (!opensubs.configured) {
            onlineKind = "nokey"
            onlineStatus = ""
            return
        }
        onlineKind = ""
        onlineStatus = qsTr("Searching…")
        opensubs.search(info.path, info.searchTitle || info.title, info.season || 0, info.episode || 0)
    }
    // Always listening, also while closed: an answer that arrives after B
    // must still end "Searching…" and add a finished download.
    Connections {
        target: opensubs
        function onResults(items) {
            if (panel.searchFor !== (panel.info.path || "")) return   // answer for the previous video
            panel.onlineResults = items
            panel.onlineStatus = ""
            panel.onlineKind = items.length ? "" : "none"
        }
        function onError(message) { panel.onlineStatus = message; panel.onlineKind = "error" }
        function onDownloaded(path) {
            const forVideo = panel.downloadFor
            panel.downloadFor = ""
            if (forVideo !== panel.info.path) return   // video changed meanwhile; the file is kept next to it
            panel.onlineStatus = qsTr("Downloaded")
            panel.subtitleAdded(path)
        }
    }

    EmptyState {
        id: onlineEmpty
        visible: panel.tab === 2 && panel.onlineKind !== "" && !opensubs.busy
        anchors { top: tabRow.bottom; topMargin: Theme.px(14); horizontalCenter: parent.horizontalCenter }
        width: parent.width
        compact: true
        art: panel.onlineKind === "error" ? "offline" : "subtitles"
        error: panel.onlineKind === "error"
        title: panel.onlineKind === "nokey" ? qsTr("Online subtitles are off")
             : panel.onlineKind === "none" ? qsTr("No subtitles found")
             : qsTr("Couldn't search OpenSubtitles")
        message: panel.onlineKind === "nokey" ? qsTr("Add an OpenSubtitles API key in Settings to search online.")
               : panel.onlineKind === "none" ? qsTr("OpenSubtitles has nothing for this video yet.")
               : panel.onlineStatus
    }
    Text {
        visible: panel.tab === 2 && panel.onlineStatus !== "" && (panel.onlineKind === "" || opensubs.busy)
        anchors { top: tabRow.bottom; topMargin: Theme.px(18); left: parent.left; right: parent.right; leftMargin: Theme.px(14) }
        text: opensubs.busy ? qsTr("Working…") : panel.onlineStatus
        color: Theme.textDim
        wrapMode: Text.Wrap
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }
    ListView {
        id: onlineList
        visible: panel.tab === 2
        anchors { top: tabRow.bottom; topMargin: Theme.px(panel.onlineStatus !== "" ? 60 : 14); left: parent.left; right: parent.right; bottom: hint.shown ? hint.top : parent.bottom }
        clip: true
        spacing: Theme.px(2)
        model: panel.onlineResults
        delegate: SettingRow {
            width: onlineList.width
            label: panel.mpv.languageName(modelData.language) + (modelData.hashMatch ? "  ★" : "")
            detail: modelData.name
            value: modelData.downloads > 1000 ? Math.round(modelData.downloads / 1000) + "k" : modelData.downloads
            current: ListView.isCurrentItem && onlineList.activeFocus
            onClicked: { onlineList.forceActiveFocus(); onlineList.currentIndex = index; onlineList.activate() }
        }
        Keys.onUpPressed: if (currentIndex <= 0) tabFocus.forceActiveFocus(); else decrementCurrentIndex()
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) activate() }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) activate() }
        function activate() {
            var r = panel.onlineResults[currentIndex]
            if (r && !opensubs.busy) {
                panel.onlineStatus = qsTr("Downloading…")
                panel.downloadFor = panel.info.path
                opensubs.download(r.fileId, panel.info.path, r.language)
            }
        }
    }

    HintBar {
        id: hint
        visible: shown   // takes room only while it shows (hints are on demand)
        anchors { left: parent.left; leftMargin: Theme.px(8); bottom: parent.bottom }
        hints: panel.tab === 1
               ? [{ btn: "◀▶", text: qsTr("Adjust") }, { btn: "B", text: qsTr("Close") }]
               : [{ btn: "A", text: qsTr("Select") }, { btn: "B", text: qsTr("Close") }]
    }

    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_PageUp) { switchTab(-1); focusContent(); e.accepted = true }
        else if (e.key === Qt.Key_PageDown) { switchTab(1); focusContent(); e.accepted = true }
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace || e.key === Qt.Key_F1) close()
        else app.keyMissed(e)
        // Everything else stops here: unhandled arrows must not seek the
        // video or move focus to the player controls behind the panel.
        e.accepted = true
    }
}
