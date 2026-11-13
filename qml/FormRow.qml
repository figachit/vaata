import QtQuick

// A row of the Settings form (see Settings.rows): a label, then its control:
// a value to change with ◀▶, a toggle, a button, or a value only.
Rectangle {
    id: formRow
    readonly property ListView list: ListView.view   // the list it's in
    property real labelWidth: 0   // where labels end
    signal selected()    // a click on it: it becomes the current row
    signal activated()   // a click on its button or the row itself
    required property var modelData
    required property int index
    readonly property var r: modelData
    readonly property bool cur: ListView.isCurrentItem && formRow.list.activeFocus
    readonly property bool isToggle: r.toggle !== undefined
    readonly property bool on: isToggle && r.toggle()
    // Only the row being changed: rows refreshing or the list
    // moving past them stay quiet.
    onOnChanged: if (cur) sounds.play(on ? "toggle-on" : "toggle-off")
    onValueChanged: if (cur && r.adjustable) sounds.play("adjust")
    readonly property string value: r.value ? r.value() : ""
    readonly property string detail: typeof r.detail === "function" ? r.detail() : (r.detail || "")
    readonly property string status: r.status ? r.status() : ""
    // A plain action ("Add folder…", "Rescan library"): a button in
    // the control column, no label, as Plasma does.
    readonly property bool isButton: r.button === true || (!isToggle && !r.adjustable && !r.value && !!r.action)
    readonly property color ink: cur ? Theme.bg : Theme.text
    readonly property color soft: cur ? Theme.inkOnLight : Theme.textDim
    width: formRow.list.width
    height: Math.max(Theme.px(52), control.height + Theme.px(20))
    radius: Theme.radius
    color: cur ? Theme.text : rowMouse.pressed ? Theme.fillSelected : rowMouse.containsMouse && app.hoverAt(rowMouse) ? Theme.fillSubtle : "transparent"

    // Divider under each row (not under the highlighted one).
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.px(12); rightMargin: Theme.px(12) }
        height: 1
        color: Theme.hairline
        visible: !formRow.cur && formRow.index < formRow.list.count - 1
    }

    Text {
        // Right-aligned against the centre line, level with the control.
        x: 0
        width: formRow.labelWidth - Theme.px(16)
        y: control.y + controlLine.y + Math.round((controlLine.height - height) / 2)
        visible: !formRow.isButton
        horizontalAlignment: Text.AlignRight
        text: formRow.r.label
        color: formRow.ink
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
        elide: Text.ElideMiddle
    }

    Column {
        id: control
        x: formRow.labelWidth
        width: parent.width - x - Theme.px(14)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.px(4)

        Item {
            id: controlLine
            width: parent.width
            height: Theme.px(32)

            // On/off: a switch.
            Rectangle {
                visible: formRow.isToggle
                anchors.verticalCenter: parent.verticalCenter
                width: Theme.px(46); height: Theme.px(26); radius: height / 2
                color: formRow.on ? Theme.accent : formRow.cur ? Qt.rgba(0, 0, 0, 0.18) : Theme.track
                Behavior on color { ColorAnimation { duration: Theme.anim } }
                Rectangle {
                    width: Theme.px(20); height: width; radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: formRow.on ? parent.width - width - Theme.px(3) : Theme.px(3)
                    Behavior on x { NumberAnimation { duration: Theme.move(140); easing.type: Easing.OutCubic } }
                    color: "white"
                }
            }

            // A choice: ◀ value ▶.
            Row {
                visible: formRow.r.adjustable === true
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.px(12)
                Text { text: "◀"; color: formRow.cur ? formRow.ink : Theme.textFaint; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter
                       MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { formRow.selected(); formRow.r.adjust(-1) } } }
                Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                       anchors.verticalCenter: parent.verticalCenter }
                Text { text: "▶"; color: formRow.cur ? formRow.ink : Theme.textFaint; font.pixelSize: Theme.fontSmall; anchors.verticalCenter: parent.verticalCenter
                       MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { formRow.selected(); formRow.r.adjust(1) } } }
            }

            // A value that opens an editor or a page: value ›.
            Row {
                visible: !formRow.isToggle && !formRow.r.adjustable && !formRow.isButton
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.px(8)
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: ["valid", "invalid", "offline", "error"].indexOf(formRow.status) >= 0
                    text: formRow.status === "valid" ? "✓" : "✕"
                    color: formRow.status === "valid" ? Theme.good : Theme.danger
                    font.pixelSize: Theme.fontBody
                    font.bold: true
                }
                Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                       anchors.verticalCenter: parent.verticalCenter }
                Text { visible: !!formRow.r.action; text: "›"; color: formRow.soft; font.pixelSize: Theme.fontTitle; anchors.verticalCenter: parent.verticalCenter
                       anchors.verticalCenterOffset: -Theme.px(2) }
            }

            // A plain action: a button.
            Rectangle {
                visible: formRow.isButton
                anchors.verticalCenter: parent.verticalCenter
                width: buttonText.implicitWidth + Theme.px(32)
                height: Theme.px(34)
                radius: height / 2
                color: formRow.cur ? Qt.rgba(0, 0, 0, 0.08) : Theme.fillControl
                Text {
                    id: buttonText
                    anchors.centerIn: parent
                    // A button's own value replaces its label while it runs ("Scanning…").
                    text: formRow.value || formRow.r.label
                    color: formRow.ink
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                }
            }
        }
        // What it does, under the control (Plasma puts help there).
        Text {
            width: parent.width
            visible: text !== ""
            text: formRow.detail
            color: formRow.cur ? Theme.inkOnLight : Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
        }
    }

    MouseArea {
        id: rowMouse
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: formRow.activated()
    }
}
