import QtQuick

Rectangle {
    id: root
    function show(msg, ms) {
        sounds.notify("info")
        label.text = msg
        hideTimer.interval = ms || 2600
        if (root.opacity === 0 && !Theme.reduceMotion) dropAnim.restart()
        root.opacity = 1
        hideTimer.restart()
    }

    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.max(Theme.px(28), Theme.safeY)
    z: 1000
    width: label.implicitWidth + Theme.px(40)
    height: Theme.controlH - Theme.pad(2)
    radius: height / 2
    color: Theme.surfaceHi
    opacity: 0
    visible: opacity > 0
    Fade on opacity { duration: Theme.dur.change }
    transform: Translate { id: drop }
    NumberAnimation { id: dropAnim; target: drop; property: "y"; from: -Theme.px(10); to: 0; duration: Theme.dur.travel; easing.type: Theme.enterEasing }

    Label {
        id: label
        role: "body"
        anchors.centerIn: parent
    }
    Timer { id: hideTimer; interval: 2600; onTriggered: root.opacity = 0 }
}
