import QtQuick

// Subtitle picker beside the playing video. The first page is short: the
// track (◀▶ change it in place, A opens the list when there are several),
// Find online, and, while a subtitle is on, its delay and Appearance. A list
// or page slides in from the right; moving only highlights, A picks and the
// panel stays open so the result is visible. B goes back, then closes.
SidePanel {
    id: panel
    title: qsTr("Subtitles")
    // The card fits the page on show and grows or shrinks when the page changes.
    hintRoom: hint.shown ? hint.height + Theme.px(12) : 0
    bodyHeight: pageHeight + hintRoom
    property MpvItem mpv
    property var info: ({})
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
    // What they are searched for and named after; a film split over files has a name of its own, not one of the files'.
    readonly property string videoFile: info.subtitlesFor || info.path || ""
    onDismissRequested: close()

    function show() {
        resetPages()
        open = true
        rootList.focusStart()
    }
    function close() {
        open = false
        closed()
    }
    // keep: coming back down from the title keeps the row you left, not the selected one
    function focusPage(keep) {
        if (!open) return
        if (page === "root") rootList.forceActiveFocus()
        else if (page === "tracks") keep ? trackList.forceActiveFocus() : trackList.focusStart()
        else if (page === "look") lookList.forceActiveFocus()
        else if (onlineKind === "" && onlineRows.length > 0) onlineList.forceActiveFocus()
        else panel.forceActiveFocus()   // nothing to pick: keys still reach the panel (B goes back)
    }
    onPageChanged: Qt.callLater(focusPage)
    onFocusPageRequested: focusPage(true)
    // A new video (Play next): the old search results are for the old one.
    onInfoChanged: {
        searchedOnline = false
        onlineResults = []
        onlineKind = ""
        onlineStatus = ""
        if (page === "online" && open) searchOnline()
    }

    readonly property var tracks: {
        const out = [{ id: "no", label: qsTr("Off"), detail: "" }]
        const list = mpv ? mpv.tracks : []
        for (let i = 0; i < list.length; ++i) {
            const t = list[i]
            if (t.type !== "sub") continue
            const tags = []
            if (t.codec) tags.push(String(t.codec).toUpperCase().replace("SUBRIP", "SRT").replace("HDMV_PGS_SUBTITLE", "PGS"))
            if (t.external) tags.push(qsTr("External"))
            if (t.forced) tags.push(qsTr("Forced"))
            if (t["hearing-impaired"]) tags.push("SDH")
            if (t["default"]) tags.push(qsTr("Default"))
            out.push({ id: t.id, label: mpv.trackName(t.lang || "", t.title || ""), detail: tags.join(" · ") })
        }
        return out
    }
    readonly property bool hasSubs: tracks.length > 1
    // Delay and Appearance do nothing without a subtitle, so they show only with one.
    readonly property bool subOn: hasSubs && !!mpv && mpv.sid !== "no" && mpv.sid !== ""
    function isPicked(t) { return String(t.id) === mpv.sid || (t.id === "no" && (mpv.sid === "no" || mpv.sid === "")) }
    function trackIndex() {
        for (let i = 0; i < tracks.length; ++i) if (isPicked(tracks[i])) return i
        return 0
    }
    function pickTrack(t) { mpv.setProp("sid", t.id) }
    function cycleTrack(dir) { pickTrack(tracks[(trackIndex() + dir + tracks.length) % tracks.length]) }

    // --- Root ----------------------------------------------------------------
    SubtitleLook { id: look }
    function delayText() { const d = mpv.subDelay; return (d > 0 ? "+" : "") + d.toFixed(1) + " s" }

    readonly property var rootRows: {
        let r = []
        // Off and one subtitle: ◀▶ or A flips between them, there is no list to open.
        if (!hasSubs) r.push({ id: "track", kind: "info", label: qsTr("Track"), value: qsTr("None in this video") })
        else r.push({ id: "track", label: qsTr("Track"), adjustable: true, chevron: tracks.length > 2,
                      value: function() { return panel.tracks[panel.trackIndex()].label } })
        r.push({ id: "online", label: qsTr("Find online"), chevron: true,
                 detail: function() { return opensubs.configured ? "" : qsTr("Needs a free API key") } })
        if (subOn) {
            r.push({ id: "sep", kind: "separator" })
            r.push({ id: "delay", label: qsTr("Delay"), adjustable: true, value: function() { return panel.delayText() } })
            r.push({ id: "look", label: qsTr("Appearance"), chevron: true,
                     value: function() { return Math.round(settings.subScale * 100) + "% · " + look.colors[look.colorIndex()].name } })
        }
        return r
    }
    function openOnline() {
        push("online", qsTr("Find online"))
        if (!searchedOnline || onlineKind === "nokey") searchOnline()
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
                if (row.id === "track") { if (panel.tracks.length > 2) panel.push("tracks", qsTr("Track")); else panel.cycleTrack(1) }
                else if (row.id === "online") panel.openOnline()
                else if (row.id === "look") panel.push("look", qsTr("Appearance"))
            }
            onAdjusted: (row, dir, fast) => {
                if (row.id === "track") panel.cycleTrack(dir)
                else if (row.id === "delay") panel.mpv.setProp("sub-delay", Math.round((panel.mpv.subDelay + dir * (fast ? 0.5 : 0.1)) * 10) / 10)
            }
        }
    }

    // --- Tracks --------------------------------------------------------------
    readonly property var trackRows: tracks.map(function(t) {
        return { id: "t" + t.id, kind: "opt", label: t.label, detail: t.detail, selected: function() { return panel.isPicked(t) } }
    })
    PanelPage {
        host: panel
        name: "tracks"
        wanted: trackList.contentHeight
        PanelList {
            id: trackList
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: panel.trackRows
            onActivated: (row) => { for (let i = 0; i < panel.tracks.length; ++i) if ("t" + panel.tracks[i].id === row.id) panel.pickTrack(panel.tracks[i]) }
        }
    }

    // --- Appearance ----------------------------------------------------------
    PanelPage {
        host: panel
        name: "look"
        wanted: lookList.contentHeight
        PanelList {
            id: lookList
            anchors.fill: parent
            onUpAtTop: panel.focusCrumb()
            rows: look.rows
            onAdjusted: (row, dir) => { if (row.id !== "reset" && row.id !== "place") look.adjust(row.id, dir) }
            onActivated: (row) => {
                if (row.id === "reset") {
                    look.reset(panel.mpv)
                } else {
                    look.adjust(row.id, 1)
                }
            }
        }
    }

    // --- Online --------------------------------------------------------------
    function searchOnline() {
        searchedOnline = true
        searchFor = videoFile
        onlineResults = []
        if (!opensubs.configured) {
            onlineKind = "nokey"
            onlineStatus = ""
            return
        }
        onlineKind = ""
        onlineStatus = qsTr("Searching for subtitles…")
        opensubs.search(videoFile, info.searchTitle || info.title, info.season || 0, info.episode || 0)
    }
    // Always listening, also while closed: an answer that arrives after B
    // must still end "Searching…" and add a finished download.
    Connections {
        target: opensubs
        function onResults(items) {
            if (panel.searchFor !== panel.videoFile) return   // answer for the previous video
            panel.onlineResults = items
            panel.onlineStatus = ""
            panel.onlineKind = items.length ? "" : "none"
            if (panel.page === "online") Qt.callLater(panel.focusPage)
        }
        function onError(message) {
            if (panel.downloadFor !== "") {
                // A download's error: the results stay, to pick another one. While the client is still busy it is
                // only a warning (the login failed, the download goes on anonymously).
                panel.onlineStatus = message
                if (!opensubs.busy) panel.downloadFor = ""
                return
            }
            if (panel.searchFor !== panel.videoFile) return   // a search for the previous video
            panel.onlineStatus = message
            panel.onlineKind = "error"
        }
        function onDownloaded(path) {
            const forVideo = panel.downloadFor
            panel.downloadFor = ""
            if (forVideo !== panel.videoFile) return   // video changed meanwhile; the file is kept next to it
            panel.onlineStatus = qsTr("Downloaded")
            panel.subtitleAdded(path)
            if (panel.open && panel.page === "online") panel.pop()   // the new subtitle is on; show it on the first page
        }
    }
    readonly property var onlineRows: onlineResults.map(function(res, i) {
        return { id: "r" + i, label: mpv.languageName(res.language) + (res.hashMatch ? "  ★" : ""), detail: res.name,
                 value: Theme.shortCount(res.downloads) }
    })

    PanelPage {
        id: onlinePage
        host: panel
        name: "online"
        wanted: panel.onlineKind === "nokey" ? keyCard.height
              : onlineEmpty.visible ? onlineEmpty.height
              : (statusText.visible ? statusText.height + Theme.pad(14) : 0) + onlineList.contentHeight

        // No key: what online subtitles are and how to turn them on.
        Column {
            id: keyCard
            visible: panel.onlineKind === "nokey"
            // The text lines up with the title above it (the page starts 8 in from the title's edge).
            anchors { left: parent.left; right: parent.right; leftMargin: Theme.gap(8); rightMargin: Theme.gap(8) }
            spacing: Theme.gap(14)
            Label {
                role: "body"
                width: parent.width
                text: qsTr("Online subtitles aren't set up")
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            Label {
                role: "body"
                width: parent.width
                text: qsTr("To find subtitles, the app needs a free OpenSubtitles API key. You only add it once.")
                color: Theme.textDim
                lineHeight: 1.15
                wrapMode: Text.Wrap
            }
            Repeater {
                model: [qsTr("Make a free account at opensubtitles.com. Then get an API key at opensubtitles.com/consumers."),
                        qsTr("In Settings, open Online subtitles and paste the key."),
                        qsTr("Come back here. The search starts on its own.")]
                Item {
                    width: keyCard.width
                    height: Math.max(Theme.chipH, stepText.implicitHeight)
                    Rectangle {
                        width: Theme.chipH
                        height: width
                        radius: width / 2
                        color: Theme.fillControl
                        Label {
                            role: "caption"
                            anchors.centerIn: parent
                            text: index + 1
                            color: Theme.text
                            font.weight: Font.DemiBold
                        }
                    }
                    Label {
                        id: stepText
                        role: "body"
                        anchors { left: parent.left; leftMargin: Theme.chipH + Theme.pad(10); right: parent.right }
                        text: modelData
                        color: Theme.textDim
                        lineHeight: 1.15
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        EmptyState {
            id: onlineEmpty
            visible: (panel.onlineKind === "none" || panel.onlineKind === "error") && !opensubs.busy
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            compact: true
            art: panel.onlineKind === "error" ? "offline" : "subtitles"
            error: panel.onlineKind === "error"
            title: panel.onlineKind === "none" ? qsTr("No subtitles found") : qsTr("Couldn't reach OpenSubtitles")
            message: panel.onlineKind === "none" ? qsTr("Try again later.") : (panel.onlineStatus || qsTr("Check your connection and API key, then try again."))
        }
        Label {
            id: statusText
            role: "body"
            visible: panel.onlineStatus !== "" && (panel.onlineKind === "" || opensubs.busy)
            anchors { left: parent.left; right: parent.right; leftMargin: Theme.gap(8) }
            text: opensubs.busy ? qsTr("Searching…") : panel.onlineStatus
            color: Theme.textDim
            wrapMode: Text.Wrap
        }
        PanelList {
            id: onlineList
            visible: panel.onlineKind === ""
            y: statusText.visible ? statusText.height + Theme.pad(14) : 0
            width: parent.width
            height: parent.height - y
            onUpAtTop: panel.focusCrumb()
            rows: panel.onlineRows
            onActivated: (row) => {
                const res = panel.onlineResults[panel.onlineRows.indexOf(row)]
                if (res && !opensubs.busy) {
                    panel.onlineStatus = qsTr("Downloading subtitles…")
                    panel.downloadFor = panel.videoFile
                    opensubs.download(res.fileId, panel.videoFile, res.language)
                }
            }
        }
    }

    HintBar {
        id: hint
        visible: shown   // takes room only while it shows (hints are on demand)
        anchors { left: parent.left; leftMargin: Theme.pad(8); bottom: parent.bottom }
        hints: panel.page === "root" ? [{ btn: "A", text: qsTr("Choose") }, { btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Close") }]
             : panel.page === "look" ? [{ btn: "◀▶", text: qsTr("Change") }, { btn: "B", text: qsTr("Back") }]
             : panel.page === "online" && panel.onlineRows.length > 0 ? [{ btn: "A", text: qsTr("Download") }, { btn: "B", text: qsTr("Back") }]
             : panel.page === "online" ? [{ btn: "B", text: qsTr("Back") }]
             : [{ btn: "A", text: qsTr("Choose") }, { btn: "B", text: qsTr("Back") }]
    }

    // Space selects here, as Enter does: the player's play and pause is for the video.
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space) { keyInjector.spaceAsEnter(false, e.isAutoRepeat); e.accepted = true } }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Space) keyInjector.spaceAsEnter(true, e.isAutoRepeat)
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) { if (!e.isAutoRepeat && !pop()) close() }
        else if (e.key === Qt.Key_Up && depth > 0) focusCrumb()   // a page with nothing to pick (no key yet)
        else if (e.key === Qt.Key_F1) close()
        else app.keyMissed(e)
        // Everything else stops here: unhandled arrows must not seek the
        // video or move focus to the player controls behind the panel.
        e.accepted = true
    }
}
