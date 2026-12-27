import QtQuick

// The list keeps the focus: the row is only told it is `current`.
Pressable {
    id: row
    property bool current: false
    property bool pressFeedback: true
    property bool divider: false
    holdsFocus: current
    focusPolicy: Qt.NoFocus
    Accessible.role: Accessible.ListItem
    property bool dimmed: !enabled
    opacity: dimmed ? 0.38 : 1

    // Pressable puts hover above a click's focus; a row keeps its clicked fill.
    readonly property string rowLook: previewState !== "" ? previewState
        : !enabled ? "disabled"
        : isPressed && pressFeedback ? "pressed"
        : keyLit ? "focus" : clickLit ? "clickFocus" : hoverLook ? "hover" : "rest"
    readonly property bool keyFocus: rowLook === "focus"
    readonly property color fillColor: rowLook === "pressed" ? Theme.fillRowPressed : rowLook === "focus" ? Theme.fillRow
        : rowLook === "clickFocus" ? Theme.fillRowSelected : rowLook === "hover" ? Theme.fillRowHover : "transparent"

    background: Rectangle {
        radius: Theme.radius
        color: row.fillColor
        border.width: row.keyFocus ? Theme.ringRowWidth : 0
        border.color: Theme.ringRow
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.pad(12); rightMargin: Theme.pad(12) }
            height: 1
            color: Theme.hairline
            visible: row.divider && !row.current
        }
    }
}
