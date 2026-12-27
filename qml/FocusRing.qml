import QtQuick

Rectangle {
    property real cornerRadius: Theme.coverRadius
    anchors { fill: parent; margins: -Theme.px(3) }
    radius: cornerRadius + Theme.px(3)
    color: "transparent"
    // One pixel under the cover's feathered edge, or the backdrop shows between them.
    border.width: Theme.px(3) + Theme.px(1)
    border.color: Theme.text
}
