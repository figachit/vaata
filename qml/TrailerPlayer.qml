import QtQuick
import Kinazala

// A title's YouTube trailer, played by mpv from the stream URLs yt-dlp finds.
// No watch state; A / Space pauses, ◀▶ seek 10 s, B leaves.
FocusScope {
    id: page
    property string youtubeKey
    property string title
    property string error: ""
    property bool started: false

    Rectangle { anchors.fill: parent; color: "black" }

    MpvItem {
        id: mpv
        anchors.fill: parent
        onFileLoaded: { page.started = true; loadTimeout.stop() }
        onEofChanged: if (eof && page.started) app.back()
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

    // Loading / error / paused
    Column {
        anchors.centerIn: parent
        spacing: Theme.px(14)
        visible: !page.started || page.error !== "" || mpv.paused || mpv.buffering
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: page.error !== "" ? qsTr("Trailer couldn't load")
                  : !page.started || mpv.buffering ? qsTr("Loading trailer…") : "❚❚"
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

    // Title and progress while paused or just started.
    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.gutter }
        spacing: Theme.px(10)
        opacity: page.started && (mpv.paused || mpv.position < 4) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.anim } }
        Text {
            text: qsTr("%1 · Trailer").arg(page.title)
            color: "white"
            font.family: Theme.font
            font.pixelSize: Theme.fontTitle
            font.weight: Font.DemiBold
            style: Text.Raised; styleColor: "#80000000"
        }
        Rectangle {
            width: parent.width; height: Theme.px(4); radius: height / 2
            color: "#40ffffff"
            Rectangle {
                width: mpv.duration > 0 ? parent.width * mpv.position / mpv.duration : 0
                height: parent.height; radius: parent.radius
                color: Theme.accent
            }
        }
    }

    focus: true
    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: case Qt.Key_MediaPlay: case Qt.Key_MediaPause:
            if (page.started) mpv.togglePause()
            break
        case Qt.Key_Left: if (page.started) mpv.seek(-10); break
        case Qt.Key_Right: if (page.started) mpv.seek(10); break
        case Qt.Key_Escape: case Qt.Key_Back: case Qt.Key_Backspace: case Qt.Key_MediaStop:
            app.back()
            break
        default:
            return
        }
        e.accepted = true
    }
}
