import QtQuick

// Progress on a picture: a thin bar flush with its bottom edge, the one pattern for covers (how far into a film or episode, episodes watched of a show) and the playing chapter's tile. Put it inside the picture; `cornerRadius` is the picture's own, which only the bottom corners follow. The dark track keeps the bar readable on light pictures.
Rectangle {
    id: root
    property real value: 0                     // 0 to 1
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
