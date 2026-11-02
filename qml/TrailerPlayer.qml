import QtQuick
import Kinazala

// A title's YouTube trailer, played by mpv from the stream URLs yt-dlp finds.
// Same overlay as the movie player (without subtitle/audio buttons); no watch
// state. A / Space pauses, ◀▶ seek 10 s, ▲▼ show the controls, B hides
// them and then leaves. While loading, the title logo breathes.
FocusScope {
    id: page
    property string youtubeKey
    property string title
    property string logo
    property string error: ""
    property bool started: false

    Rectangle { anchors.fill: parent; color: "black" }

    MpvItem {
        id: mpv
        anchors.fill: parent
        onFileLoaded: { page.started = true; loadTimeout.stop() }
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
        app.volume = Math.max(0, Math.min(130, Math.round(v / 5) * 5))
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
        onTriggered: if (!page.started) page.error = qsTr("Trailer couldn't load")
    }

    // Loading: the title logo (or name) slowly fades in and out.
    TitleLogo {
        id: loadingLogo
        anchors.centerIn: parent
        width: Math.min(parent.width * 0.6, Theme.px(640))
        maxLogoWidth: width
        maxLogoHeight: Theme.px(200)
        title: page.title
        logo: page.logo
        centered: true
        visible: page.error === "" && (!page.started || mpv.buffering)
        SequentialAnimation on opacity {
            running: loadingLogo.visible
            loops: Animation.Infinite
            NumberAnimation { from: 1; to: 0.25; duration: 1400; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.25; to: 1; duration: 1400; easing.type: Easing.InOutSine }
        }
    }

    // Error
    Column {
        anchors.centerIn: parent
        spacing: Theme.px(14)
        visible: page.error !== ""
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Trailer couldn't load")
            color: "white"
            font.family: Theme.font
            font.pixelSize: page.error !== "" || !page.started ? Theme.fontTitle : Theme.px(30)
            horizontalAlignment: Text.AlignHCenter
            width: Math.min(implicitWidth, page.width - Theme.gutter * 2)
            wrapMode: Text.Wrap
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.error !== "" && page.error !== qsTr("Trailer couldn't load")
            text: page.error.replace(/^ERROR:\s*/, "")
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
            horizontalAlignment: Text.AlignHCenter
            width: Math.min(implicitWidth, page.width - Theme.gutter * 2)
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: page.error !== ""
            text: qsTr("Press B to go back")
            color: Theme.textDim
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
        }
    }

    Osd {
        id: osd
        anchors.fill: parent
        mpv: mpv
        title: page.title
        subtitle: qsTr("Trailer")
        showTrackButtons: false
        volume: app.volume
        muted: app.muted
        showRemaining: app.showRemaining
        onToggleRemaining: app.showRemaining = !app.showRemaining
        onActivity: osdTimer.restart()
        onHideRequested: page.hideOsd()
        onSeekKey: (dir, autoRepeat) => mpv.seek(dir * 10)
        onVolumeStep: (dir) => page.setVolume(app.volume + dir * 5)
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
