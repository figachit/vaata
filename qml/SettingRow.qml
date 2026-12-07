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
    property bool switchable: false   // an on/off switch at the right edge instead of a value; A flips it
    property bool on: false
    onOnChanged: if (switchable && current) sounds.play(on ? "toggle-on" : "toggle-off")
    property bool header: false
    property bool separator: false    // a thin line between groups of rows
    property bool chevron: false      // › at the right edge: A opens a list or page
    readonly property bool plain: header || separator
    readonly property bool hovered: mouse.containsMouse && app.hoverAt(root)
    signal clicked()
    // ◀▶ on a value (subtitle size, delay, …) ticks; a radio-style pick chooses.
    onValueChanged: if (adjustable && current) sounds.play("adjust")
    onSelectedChanged: if (selected && current) sounds.play("choose")
    signal adjust(int dir)

    // A long description wraps to a second line. A header has room above it so groups read as groups; its label sits at the bottom, next to its rows.
    height: separator ? Theme.px(18)
          : header ? Theme.even(Theme.controlH * 1.2)
          : detail !== "" ? Theme.even(Theme.controlH + Theme.pad(14) + (detailText.lineCount - 1) * Math.round(detailText.implicitHeight / Math.max(1, detailText.lineCount)))
          : Theme.controlH + Theme.pad(4)
    radius: Theme.radius
    border.width: current ? Theme.ringRowWidth : 0
    border.color: Theme.ringRow
    color: current ? Theme.fillRow : mouse.pressed && !plain ? Theme.fillSelected : hovered && !plain ? Theme.fillRowHover : "transparent"

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.plain
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    Text {
        id: labelText
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: root.switchable ? sw.left : valueRow.left; rightMargin: Theme.pad(10)
                  top: parent.top; topMargin: root.detail !== "" ? Theme.pad(8) : 0
                  bottom: root.detail !== "" ? undefined : parent.bottom; bottomMargin: root.header ? Theme.pad(8) : 0 }
        verticalAlignment: root.header ? Text.AlignBottom : Text.AlignVCenter
        height: root.detail !== "" ? implicitHeight : undefined
        text: root.label
        color: root.header ? Theme.textFaint : Theme.text
        font.family: Theme.font
        font.pixelSize: root.header ? Theme.fontCaption : Theme.fontBody
        font.weight: root.header ? Font.DemiBold : Font.Normal
        font.capitalization: root.header ? Font.AllUppercase : Font.MixedCase
        font.letterSpacing: root.header ? Theme.capsSpacing : 0
        elide: Text.ElideMiddle
    }
    Text {
        id: detailText
        visible: root.detail !== ""
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: root.switchable ? sw.left : valueRow.left; rightMargin: Theme.pad(10)
                  bottom: parent.bottom; bottomMargin: Theme.pad(8) }
        text: root.detail
        color: root.current ? Theme.textDim : Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontCaption   // reading text: not smaller than 13 px
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    // The ◀ ▶ are small beside the value: they point at it, they are not the value.
    // The value gives way before the label: a long one (a track name with a long title) is cut with …, and the label keeps at least its own width.
    // Where the value ends: the row's padding plus the check or › after it.
    readonly property real rightEdge: Theme.pad(14) + (selected ? tick.width + Theme.pad(8) : 0) + (chevron ? next.width + Theme.pad(6) : 0)
    readonly property bool showArrows: adjustable && (current || hovered)
    // On/off: the same switch as in Settings.
    Rectangle {
        id: sw
        visible: root.switchable
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        width: Theme.px(48); height: Theme.px(28); radius: height / 2
        color: root.on ? Theme.accent : Theme.track
        Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        Rectangle {
            width: Theme.px(24); height: width; radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: root.on ? parent.width - width - Theme.px(2) : Theme.px(2)
            Behavior on x { NumberAnimation { duration: Theme.move(140); easing.type: Easing.OutCubic } }
            color: "white"
        }
    }
    Row {
        id: valueRow
        visible: !root.switchable
        anchors { right: parent.right; rightMargin: root.rightEdge; verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(8)
        Text {
            id: arrowLeft
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showArrows
            text: "◀"
            color: valueText.color
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            font.weight: Font.Normal
        }
        Text {
            id: valueText
            width: Math.min(implicitWidth, Math.max(Theme.px(96), root.width - Theme.pad(14) - root.rightEdge - Theme.pad(10) - labelText.implicitWidth
                                                              - (root.showArrows ? 2 * (arrowLeft.implicitWidth + valueRow.spacing) : 0)))
            text: root.value
            elide: Text.ElideRight
            color: Theme.text   // values read as content, not as actions
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.showArrows
            text: "▶"
            color: valueText.color
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            font.weight: Font.Normal
        }
    }

    // The picked row's mark: a shape, not only a colour.
    Icon {
        id: tick
        visible: root.selected
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        name: "check"
        color: Theme.accent
    }

    Icon {
        id: next
        visible: root.chevron
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        name: "chevron"
        size: Theme.px(18)
        color: root.current ? Theme.textSoft : Theme.textFaint
    }
    Rectangle {
        visible: root.separator
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        height: 1
        color: Theme.hairline
    }

    // Click targets over the ◀ / ▶ arrows.
    MouseArea {
        visible: root.showArrows
        anchors { left: valueRow.left; top: parent.top; bottom: parent.bottom }
        width: Theme.px(30)
        cursorShape: Qt.PointingHandCursor
        onClicked: root.adjust(-1)
    }
    MouseArea {
        visible: root.showArrows
        anchors { right: valueRow.right; top: parent.top; bottom: parent.bottom }
        width: Theme.px(30)
        cursorShape: Qt.PointingHandCursor
        onClicked: root.adjust(1)
    }
}
