import QtQuick

Rectangle {
    color: Theme.surface
    Icon {
        anchors.centerIn: parent
        name: "image"
        color: Theme.textFaint
        size: Math.max(2, Math.round(Math.min(Theme.px(32), Math.min(parent.width, parent.height) / 3) / 2) * 2)
    }
}
