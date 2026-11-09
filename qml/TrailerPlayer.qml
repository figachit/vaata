import QtQuick
import Kinazala

// A title's YouTube trailer, played by mpv from the stream URLs yt-dlp finds.
// Same overlay as the movie player (without subtitle/audio buttons); no watch
// state. A / Space pauses, ◀▶ seek 10 s, ▲▼ show the controls, B hides
// them and then leaves. While loading, the title logo breathes.
FocusScope {
    id: page
    Binding { target: sounds; property: "suppressed"; value: true }   // nothing over a trailer
    property string youtubeKey
    property string title
    property string logo
    property string error: ""
    property bool started: false

    Rectangle { anchors.fill: parent; color: "black" }

    MpvItem {
        id: mpv
        anchors.fill: parent
        onFileLoaded: { page.started = true; page.error = ""; loadTimeout.stop() }
        onEofChanged: if (eof && page.started) app.back()
        onPausedChanged: if (paused) page.showOsd(); else osdTimer.restart()
    }

    function showOsd(zone) {
        if (!page.started) return
        osd.shown = true
        osdTimer.restart()
        if (zone) osd.focusZone(zone)
    }
    function hideOsd() {
        osd.shown = false
        osd.focus = false
        page.forceActiveFocus()
    }
    function setVolume(v) {
        app.volume = Math.max(0, Math.min(Theme.maxVolume, Math.round(v / 5) * 5))
        app.muted = false
        mpv.setProp("volume", app.volume)
        mpv.setProp("mute", false)
    }
    Timer { id: osdTimer; interval: 4000; onTriggered: if (!mpv.paused) page.hideOsd() }

    // Mouse: move to show the controls, click to pause, wheel for volume.
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: page.showOsd()
        onClicked: { if (page.started) { mpv.togglePause(); page.showOsd() } }
        onWheel: (w) => { if (w.angleDelta.y !== 0) page.setVolume(app.volume + (w.angleDelta.y > 0 ? 5 : -5)) }
    }

    Component.onCompleted: {
        mpv.setProp("volume", app.volume)
        mpv.setProp("mute", app.muted)
        trailers.resolve(youtubeKey)
        inhibitor.active = true
        library.playing = true
    }
    Component.onDestruction: {
        sounds.suppressed = false   // (a Binding going away doesn't put the old value back)
        trailers.cancel()
        inhibitor.active = false
        library.playing = false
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
            mpv.stop()   // a late load must not play under the message
            page.error = qsTr("Trailer couldn't load")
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
        title: qsTr("Trailer couldn't load")
        message: page.error !== qsTr("Trailer couldn't load") ? page.error.replace(/^ERROR:\s*/, "") : ""
        actionText: qsTr("Back")
        onAction: app.back()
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
        onActivity: osdTimer.restart()
        onHideRequested: page.hideOsd()
        onSeekKey: (dir, autoRepeat) => mpv.seek(dir * 10)
        onVolumeStep: (dir) => page.setVolume(app.volume + dir * 5)
        onVolumeSet: (level) => page.setVolume(level)
        onChapterSeek: (t) => mpv.seek(t, true)
        onAction: (key) => {
            switch (key) {
            case "pause": mpv.togglePause(); break
            case "back10": mpv.seek(-10); break
            case "fwd10": mpv.seek(10); break
            case "chapterPrev": mpv.command(["add", "chapter", -1]); break
            case "chapterNext": mpv.command(["add", "chapter", 1]); break
            case "volume": app.muted = !app.muted; mpv.setProp("mute", app.muted); break
            case "exit": app.back(); return
            }
            osdTimer.restart()
        }
    }

    focus: true
    Keys.onPressed: (e) => {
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
            else app.back()
            break
        case Qt.Key_MediaStop:
            app.back()
            break
        default:
            return
        }
        e.accepted = true
    }
}
