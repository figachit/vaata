import QtQuick

Rectangle {
    id: root
    property real value: 0
    property real cornerRadius: Theme.coverRadius

    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: Theme.px(6)
    bottomLeftRadius: cornerRadius
    bottomRightRadius: cornerRadius
    color: Theme.trackOnArt

    Rectangle {
        width: Math.max(1, Math.round(parent.width * Math.min(1, Math.max(0, root.value))))
        height: parent.height
        bottomLeftRadius: parent.bottomLeftRadius
        bottomRightRadius: width >= parent.width ? parent.bottomRightRadius : 0
        color: Theme.accent
    }
}
