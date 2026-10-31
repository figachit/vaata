import QtQuick

// A focusable list row: label on the left, value on the right. Used in the
// player panels and the settings page. Left/Right adjust when `adjustable`.
Rectangle {
    id: root
    property string label
    property string value
    property string detail
    property bool current: false
    property bool selected: false     // radio-style tick
    property bool adjustable: false
    property bool header: false

    height: header ? Theme.px(36) : (detail !== "" ? Theme.px(62) : Theme.px(48))
    radius: Theme.radius
    color: current ? Theme.text : "transparent"

    Text {
        anchors { left: parent.left; leftMargin: Theme.px(14); right: valueText.left; rightMargin: Theme.px(10)
                  top: parent.top; topMargin: root.detail !== "" ? Theme.px(9) : 0
                  bottom: root.detail !== "" ? undefined : parent.bottom }
        verticalAlignment: Text.AlignVCenter
        height: root.detail !== "" ? implicitHeight : undefined
        text: (root.selected ? "●  " : "") + root.label
        color: root.header ? Theme.textFaint : root.current ? Theme.bg : Theme.text
        font.family: Theme.font
        font.pixelSize: root.header ? Theme.fontSmall : Theme.fontBody
        font.weight: root.header || root.selected ? Font.DemiBold : Font.Normal
        font.capitalization: root.header ? Font.AllUppercase : Font.MixedCase
        elide: Text.ElideMiddle
    }
    Text {
        visible: root.detail !== ""
        anchors { left: parent.left; leftMargin: Theme.px(14) + (root.selected ? Theme.px(22) : 0); right: valueText.left; rightMargin: Theme.px(10)
                  bottom: parent.bottom; bottomMargin: Theme.px(9) }
        text: root.detail
        color: root.current ? Qt.rgba(0, 0, 0, 0.6) : Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.px(12)
        elide: Text.ElideRight
    }
    Text {
        id: valueText
        anchors { right: parent.right; rightMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
        text: root.adjustable && root.current ? "◀  " + root.value + "  ▶" : root.value
        color: root.current ? Theme.bg : Theme.accent
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
        font.weight: Font.DemiBold
    }
}
