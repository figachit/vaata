import QtQuick

Item {
    id: root
    property var overlay
    readonly property real at: overlay.seekPreview
    // On a short seek the time says enough.
    property int after: 1000
    property real away: 120
    readonly property bool shown: due && at >= 0 && seekFrames.source !== ""
    property bool due: false
    property bool late: false
    property real from: -1

    width: Theme.even(Theme.px(288))
    height: Theme.even(width * 9 / 16)
    opacity: shown ? 1 : 0
    visible: opacity > 0
    Fade on opacity { duration: Theme.dur.fade }

    onAtChanged: {
        if (at < 0) { from = -1; wait.stop(); return }
        if (from < 0) {
            due = late = false
            from = overlay.mpv ? overlay.mpv.position : at
            seekFrames.clear()
            wait.restart()
        }
        look()
    }
    function look() {
        if (late && Math.abs(at - from) > away) due = true
        const file = due ? overlay.fileAt(at) : null
        if (file && file.path !== "") seekFrames.want(file.path, at - file.start, Math.ceil(width * Screen.devicePixelRatio))
    }
    Timer { id: wait; interval: root.after; onTriggered: { root.late = true; root.look() } }

    RoundedImage {
        anchors.fill: parent
        source: seekFrames.source
        cache: false
        asynchronous: false
        failedLook: false
        radius: Theme.radius
    }
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.clear
        border.width: 1
        border.color: Theme.hairline
    }
}
