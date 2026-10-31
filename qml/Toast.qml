import QtQuick

Rectangle {
    id: root
    function show(msg) {
        label.text = msg
        root.opacity = 1
        hideTimer.restart()
    }

    anchors.horizontalCenter: parent.horizontalCenter
    y: Theme.px(28)
    z: 1000
    width: label.implicitWidth + Theme.px(40)
    height: Theme.px(42)
    radius: height / 2
    color: Theme.surfaceHi
    opacity: 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 200 } }

    Text {
        id: label
        anchors.centerIn: parent
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }
    Timer { id: hideTimer; interval: 2600; onTriggered: root.opacity = 0 }
}
