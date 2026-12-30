import QtQuick

Rectangle {
    id: root
    property string message: ""
    // Clear of the buttons in the top corners.
    readonly property real room: Math.min(Theme.fs(720, 0.5), parent.width - 2 * (Theme.gutter + Theme.controlH + Theme.pad(12))) - Theme.px(40)
    function show(msg, ms) {
        sounds.notify("info")
        root.message = msg
        hideTimer.interval = ms || 2600
        if (root.opacity === 0 && !Theme.reduceMotion) dropAnim.restart()
        root.opacity = 1
        hideTimer.restart()
    }

    // Only the title in quotes gets shorter. Without room for a useful part of it, the message wraps.
    function fitted(msg) {
        const m = /^(.*?“)(.+)(”.*)$/.exec(msg)
        if (!m || metrics.advanceWidth(msg) <= room) return msg
        const left = Math.floor(room - metrics.advanceWidth(m[1] + m[3])) - 2
        return left < Theme.px(100) ? msg : m[1] + metrics.elidedText(m[2], Qt.ElideRight, left).replace(/\s+…$/, "…") + m[3]
    }

    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.max(Theme.px(28), Theme.safeY)
    z: 1000
    width: label.width + Theme.px(40)
    height: Theme.controlH - Theme.pad(2) + Theme.even(label.height - label.height / Math.max(1, label.lineCount))
    radius: (Theme.controlH - Theme.pad(2)) / 2
    color: Theme.surfaceHi
    opacity: 0
    visible: opacity > 0
    Fade on opacity { duration: Theme.dur.change }
    transform: Translate { id: drop }
    NumberAnimation { id: dropAnim; target: drop; property: "y"; from: -Theme.px(10); to: 0; duration: Theme.dur.travel; easing.type: Theme.enterEasing }

    FontMetrics { id: metrics; font: label.font }
    Label {
        id: label
        text: root.fitted(root.message)
        role: "body"
        anchors.centerIn: parent
        width: Math.min(Math.ceil(implicitWidth), root.room)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: 3
        elide: Text.ElideRight
    }
    Timer { id: hideTimer; interval: 2600; onTriggered: root.opacity = 0 }
}
