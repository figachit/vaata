import QtQuick

// The base of a list row (SettingRow in the player panels, FormRow in Settings): the states and the fill, once. The list
// keeps the key focus, so the row is told it is `current` (the list's current item while the list has the focus) instead
// of taking focus. States: rest, hover (the real pointer only), pressed (only on a row that acts on a click), focus (the
// current row while keys or the controller are in use: a fill and a ring), clickFocus (current after a click or tap: a
// fainter fill), disabled (dimmed, ignores input). The gallery pins one with previewState.
Pressable {
    id: row
    property bool current: false
    // A press shows only on a row that acts on a click; one that only selects (its own control acts) does not flash.
    property bool pressFeedback: true
    // A thin line under the row (not under the current one).
    property bool divider: false
    holdsFocus: current
    focusPolicy: Qt.NoFocus
    Accessible.role: Accessible.ListItem
    // Disabled is dimmed; a row that is not clickable by design (a header) turns that off.
    property bool dimmed: !enabled
    opacity: dimmed ? 0.38 : 1

    // Pressable's own order puts hover above a click's focus; a row keeps its clicked fill under the pointer.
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
