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
    osdAllowed: started
    awake: !mpv.paused && error === ""
    onVideoClicked: if (page.started) { mpv.togglePause(); page.showOsd() }
    // Nothing over a trailer.
    Binding { target: sounds; property: "suppressed"; value: true }
    property string youtubeKey
    property string title
    property string logo
    property string error: ""
    property bool started: false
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
        onFileLoaded: { page.started = true; page.error = ""; loadTimeout.stop() }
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
            mpv.loadFile(video, 0)
            loadTimeout.start()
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

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        title: page.title
        subtitle: qsTr("Trailer")
        showTrackButtons: false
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
            case "exit": page.leave(); return
            }
            page.restartOsdTimer()
        }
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
