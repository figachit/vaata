import QtQuick

// A focusable list row: label on the left, value on the right. Used in the
// player panels and the settings page. Left/Right adjust when `adjustable`.
// With a mouse: click activates, the ◀ ▶ arrows adjust.
Rectangle {
    id: root
    property string label
    property string value
    property string detail
    property bool current: false
    property bool selected: false     // radio-style pick: a check at the right edge, so every label starts at the same left edge
    property bool adjustable: false
    property bool header: false
    readonly property bool hovered: mouse.containsMouse && app.hoverAt(root)   // see app.hoverAt
    signal clicked()
    // ◀▶ on a value (subtitle size, delay, …) ticks; a radio-style pick chooses.
    onValueChanged: if (adjustable && current) sounds.play("adjust")
    onSelectedChanged: if (selected && current) sounds.play("choose")
    signal adjust(int dir)

    // A long description wraps to a second line; the row grows by that line.
    // A header has room above it, so groups read as groups; its label sits
    // at the bottom, next to the rows it names.
    height: header ? Theme.px(52)
          : detail !== "" ? Theme.px(62) + (detailText.lineCount - 1) * Math.round(detailText.implicitHeight / Math.max(1, detailText.lineCount))
          : Theme.px(48)
    radius: Theme.radius
    color: current ? Theme.text : mouse.pressed && !header ? Theme.fillSelected : hovered && !header ? Theme.fillSubtle : "transparent"

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.header
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Text {
        anchors { left: parent.left; leftMargin: Theme.px(14); right: valueText.left; rightMargin: Theme.px(10)
                  top: parent.top; topMargin: root.detail !== "" ? Theme.px(9) : 0
                  bottom: root.detail !== "" ? undefined : parent.bottom; bottomMargin: root.header ? Theme.px(8) : 0 }
        verticalAlignment: root.header ? Text.AlignBottom : Text.AlignVCenter
        height: root.detail !== "" ? implicitHeight : undefined
        text: root.label
        color: root.header ? Theme.textFaint : root.current ? Theme.bg : Theme.text
        font.family: Theme.font
        font.pixelSize: root.header ? Theme.fontSmall : Theme.fontBody
        font.weight: root.header || root.selected ? Font.DemiBold : Font.Normal
        font.capitalization: root.header ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: root.header ? Theme.capsSpacing : 0
        elide: Text.ElideMiddle
    }
    Text {
        id: detailText
        visible: root.detail !== ""
        anchors { left: parent.left; leftMargin: Theme.px(14); right: valueText.left; rightMargin: Theme.px(10)
                  bottom: parent.bottom; bottomMargin: Theme.px(9) }
        text: root.detail
        color: root.current ? Theme.inkOnLight : Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontSmall   // reading text: not smaller than 13 px
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    Text {
        id: valueText
        anchors { right: parent.right; rightMargin: Theme.px(14) + (root.selected ? tick.width + Theme.px(8) : 0); verticalCenter: parent.verticalCenter }
        text: root.adjustable && (root.current || root.hovered) ? "◀  " + root.value + "  ▶" : root.value
        color: root.current ? Theme.bg : Theme.text   // values read as content, not as actions
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
        font.weight: Font.DemiBold
    }

    // The picked row's mark: a shape, not only a colour, dark on the lit row.
    Icon {
        id: tick
        visible: root.selected
        anchors { right: parent.right; rightMargin: Theme.px(14); verticalCenter: parent.verticalCenter }
        name: "check"
        color: root.current ? Theme.bg : Theme.accent
    }

    // Click targets over the ◀ / ▶ arrows.
    MouseArea {
        visible: root.adjustable && (root.current || root.hovered)
        anchors { left: valueText.left; top: parent.top; bottom: parent.bottom }
        width: Theme.px(30)
        cursorShape: Qt.PointingHandCursor
        onClicked: root.adjust(-1)
    }
    MouseArea {
        visible: root.adjustable && (root.current || root.hovered)
        anchors { right: valueText.right; top: parent.top; bottom: parent.bottom }
        width: Theme.px(30)
        cursorShape: Qt.PointingHandCursor
        onClicked: root.adjust(1)
    }
}
