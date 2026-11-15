import QtQuick

Rectangle {
    id: root
    // ms: how long it stays (news that matters, like a drive coming or
    // going, stays longer than a confirmation).
    function show(msg, ms) {
        sounds.notify("info")
        label.text = msg
        hideTimer.interval = ms || 2600
        // A new toast drops in; one replacing a toast on screen just swaps text.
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
    Behavior on opacity { NumberAnimation { duration: 200 } }
    // Arrives from the top edge it sits under; leaves with a plain fade.
    transform: Translate { id: drop }
    NumberAnimation { id: dropAnim; target: drop; property: "y"; from: -Theme.px(10); to: 0; duration: 260; easing.type: Theme.enterEasing }

    Text {
        id: label
        anchors.centerIn: parent
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }
    Timer { id: hideTimer; interval: 2600; onTriggered: root.opacity = 0 }
}
