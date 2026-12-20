import QtQuick
import Kinazala

// A title's YouTube trailer, played by mpv from the stream URLs yt-dlp finds.
// Same overlay as the movie player (without subtitle/audio buttons); no watch
// state. A / Space pauses, ◀▶ seek 10 s, ▲▼ show the controls, B hides
// them and then leaves. While loading, the title logo breathes.
PlaybackOverlay {
    id: page
    video: mpv
    controls: osd
    osdAllowed: started && panel === ""
    awake: !mpv.paused && error === ""
    onVideoClicked: if (page.started) { mpv.togglePause(); page.showOsd() }
    // Nothing over a trailer.
    Binding { target: sounds; property: "suppressed"; value: true }
    property string youtubeKey
    property string title
    property string logo
    property string error: ""
    property bool started: false
    // What YouTube has to offer for this trailer (see TrailerResolver): captions, picture sizes, the size now.
    property var captions: []
    property var qualities: []
    property int autoHeight: 0          // the size Auto picked
    property int quality: 0             // 0 = Auto, else the size chosen from the list; for this trailer only
    property string autoUrl             // what Auto plays
    property string captionLang: ""     // "" = off
    property bool resumePaused: false   // a size change reloads the file: a paused trailer stays paused
    property string panel: ""           // "", "subs" or "quality"
    property string panelFrom: ""       // the OSD button that opened it, focused again on close
    readonly property int heightNow: quality > 0 ? quality : autoHeight
    // Once only, and not while the page is already closing: the end of the file, B and a button can all ask.
    property bool exiting: false
    function leave() {
        if (exiting || leaving) return
        exiting = true
        app.back()
    }

    Rectangle { anchors.fill: parent; color: "black" }

    MpvItem {
        id: mpv
        anchors.fill: parent
        onFileLoaded: {
            page.started = true; page.error = ""; loadTimeout.stop()
            // A new size is a new file: the caption is added again, and a pause stays.
            if (page.captionLang !== "") page.showCaption(page.captionLang)
            if (page.resumePaused) { page.resumePaused = false; mpv.paused = true }
        }
        onEofChanged: if (eof && page.started) page.leave()
        onPausedChanged: if (paused) page.showOsd(); else page.restartOsdTimer()
    }


    Component.onCompleted: {
        trailers.resolve(youtubeKey)
    }
    // Not when the next page has taken over (a new trailer's search is under way).
    Component.onDestruction: {
        if (app.playbackOwner === null || app.playbackOwner === page) trailers.cancel()
    }

    Connections {
        target: trailers
        function onResolved(key, video, audio, userAgent, error) {
            if (key !== page.youtubeKey) return
            if (error !== "") { page.error = error; return }
            if (userAgent !== "") mpv.setProp("user-agent", userAgent)
            mpv.setProp("audio-files", audio !== "" ? [audio] : [])
            page.autoUrl = video
            mpv.loadFile(video, 0)
            loadTimeout.start()
        }
        function onDetailsResolved(key, caps, sizes, height) {
            if (key !== page.youtubeKey) return
            page.captions = caps
            page.qualities = sizes
            page.autoHeight = height
        }
    }
    Timer {
        id: loadTimeout
        interval: 20000
        onTriggered: if (!page.started) {
            // A late load must not play under the message.
            mpv.stop()
            page.error = qsTr("Couldn't load the trailer. Check your connection and try again.")
        }
    }

    // Loading / buffering: the title logo (or name) breathes.
    LoadingLogo {
        active: page.error === "" && (!page.started || mpv.buffering || mpv.seeking)
        overVideo: page.started
        title: page.title
        logo: page.logo
    }

    // Error: the trailer site said no, or nothing played in time.
    EmptyState {
        id: errorState
        anchors.centerIn: parent
        visible: page.error !== ""
        onVisibleChanged: if (visible) forceActiveFocus()
        art: "film"
        error: true
        title: qsTr("Couldn't load the trailer")
        message: page.error.indexOf("Couldn't") === 0 ? qsTr("Check your connection and try again.") : page.error
        actionText: qsTr("Back")
        onAction: page.leave()
    }

    SubtitleStyle { mpv: mpv }

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        title: page.title
        subtitle: qsTr("Trailer")
        showTrackButtons: false
        showSubsButton: page.captions.length > 0
        qualityText: page.qualities.length > 0 && page.heightNow > 0 ? qsTr("%1p").arg(page.heightNow) : ""
        canGoto: false
        volume: app.volume
        muted: app.muted
        showRemaining: app.showRemaining
        onToggleRemaining: app.showRemaining = !app.showRemaining
        onActivity: page.restartOsdTimer()
        onHideRequested: page.hideOsd()
        onSeekKey: (dir, autoRepeat, step) => { if (!autoRepeat || !step) mpv.seek(dir * (step || 10)) }
        onVolumeStep: (dir) => page.setVolume(app.volume + dir * 5)
        onVolumeSet: (level) => page.setVolume(level)
        onChapterSeek: (t) => mpv.seek(t, true)
        onAction: (key) => {
            switch (key) {
            case "pause": mpv.togglePause(); break
            case "back30": mpv.seek(-30); break
            case "fwd30": mpv.seek(30); break
            case "chapterPrev": mpv.command(["add", "chapter", -1]); break
            case "chapterNext": mpv.command(["add", "chapter", 1]); break
            case "volume": page.toggleMute(); break
            case "subs": case "quality": page.openPanel(key); return
            case "exit": page.leave(); return
            }
            page.restartOsdTimer()
        }
    }

    // Captions: Off, or one of the languages YouTube has. The file is read from YouTube when picked.
    function showCaption(lang) {
        captionLang = lang
        if (lang === "") { mpv.setProp("sid", "no"); return }
        for (let i = 0; i < captions.length; ++i)
            if (captions[i].lang === lang) mpv.command(["sub-add", captions[i].url, "cached", lang, lang])
    }
    // A size from the list plays from here; Auto goes back to what the trailer started with.
    function setQuality(h) {
        if (h === quality) return
        quality = h
        let url = autoUrl
        for (let i = 0; i < qualities.length; ++i) if (qualities[i].height === h) url = qualities[i].url
        resumePaused = mpv.paused
        mpv.loadFile(url, mpv.position)
    }

    property TrailerChoicePanel subPanel: null
    property TrailerChoicePanel qualityPanel: null
    // The panels are SidePanels, which have a `page` of their own: inside them `page` is not this item.
    readonly property Item trailer: page
    readonly property MpvItem mpvItem: mpv   // the panels have an `mpv` of their own too
    Component {
        id: subPanelComp
        TrailerChoicePanel {
            z: 10   // above the video and overlay, so its outside-click catcher is too
            title: qsTr("Subtitles")
            withLook: true
            mpv: trailer.mpvItem
            current: trailer.captionLang
            choices: {
                const out = [{ id: "", label: qsTr("Off") }]
                for (let i = 0; i < trailer.captions.length; ++i)
                    out.push({ id: trailer.captions[i].lang, label: trailer.mpvItem.languageName(trailer.captions[i].code), detail: trailer.captions[i].auto ? qsTr("Automatic") : "" })
                return out
            }
            onChosen: (id) => trailer.showCaption(id)
            onClosed: trailer.closePanel()
        }
    }
    Component {
        id: qualityPanelComp
        TrailerChoicePanel {
            z: 10
            title: qsTr("Quality")
            current: String(trailer.quality)
            choices: {
                const out = [{ id: "0", label: qsTr("Auto"), detail: trailer.autoHeight > 0 ? qsTr("%1p").arg(trailer.autoHeight) : "" }]
                for (let i = 0; i < trailer.qualities.length; ++i)
                    out.push({ id: String(trailer.qualities[i].height), label: qsTr("%1p").arg(trailer.qualities[i].height) })
                return out
            }
            onChosen: (id) => trailer.setQuality(parseInt(id))
            onClosed: trailer.closePanel()
        }
    }
    function openPanel(name) {
        panelFrom = osd.shown && osd.activeFocus ? name : ""
        osd.shown = false
        osd.focus = false
        panel = name
        // Shown through the typed property: createObject() returns a plain QObject, which has no show().
        if (name === "subs") {
            if (!subPanel) subPanel = subPanelComp.createObject(page)
            subPanel.show()
        } else {
            if (!qualityPanel) qualityPanel = qualityPanelComp.createObject(page)
            qualityPanel.show()
        }
    }
    function closePanel() {
        panel = ""
        if (panelFrom !== "") showOsd(panelFrom)
        else page.forceActiveFocus()
    }

    focus: true
    Keys.onPressed: (e) => {
        if (page.ignoreRepeat(e)) return
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: case Qt.Key_MediaPlay: case Qt.Key_MediaPause:
            if (page.started) { mpv.togglePause(); page.showOsd("bar") }
            break
        case Qt.Key_Left: if (page.started) { mpv.seek(-10); page.showOsd("bar") } break
        case Qt.Key_Right: if (page.started) { mpv.seek(10); page.showOsd("bar") } break
        case Qt.Key_Up: case Qt.Key_Down: case Qt.Key_Menu: case Qt.Key_F10:
            page.showOsd("controls")
            break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace:
            // First press hides the controls, the next one leaves.
            if (osd.shown) page.hideOsd()
            else page.leave()
            break
        case Qt.Key_MediaStop:
            page.leave()
            break
        default:
            return
        }
        e.accepted = true
    }
}
