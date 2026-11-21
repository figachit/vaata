import QtQuick

// A row of the Settings list (see Settings.rows): the label, and under it what it does, on the left; the control on the
// right edge: a switch, a value to change with ◀▶ (or a few short options side by side), a value that opens something, or
// a button on the left.
Rectangle {
    id: formRow
    readonly property ListView list: ListView.view   // the list it's in
    signal selected()    // a click on it: it becomes the current row
    signal activated()   // a click on its button or the row itself
    property bool editing: false   // A has opened this row for changing: ◀▶ now change the value (otherwise ◀ goes back to the categories)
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
    // A setting that differs from its default says what the default is, at the end of its help line.
    readonly property bool changed: r.changed ? r.changed() : false
    readonly property string detailStyled: Theme.escapeHtml(detail)
        + (changed ? (detail !== "" ? "&nbsp;&nbsp;·&nbsp;&nbsp;" : "")
                     + "<font color=\"" + (cur ? Theme.textSoft : Theme.textDim) + "\">" + Theme.escapeHtml(qsTr("Default: %1").arg(r.defaultText)) + "</font>" : "")
    // A plain action ("Add folder…", "Rescan library"): a button at the left, no label.
    readonly property bool isButton: r.button === true || (!isToggle && !r.adjustable && !r.value && !!r.action)
    readonly property color ink: Theme.text
    readonly property color soft: cur ? Theme.textSoft : Theme.textDim

    // A choice with few, short options shows them all side by side (r.options() and r.choose(i); the text of each is what r.value() returns when it is picked). More than maxSegments, or wider than maxSegmentsWidth (long labels, a larger text size), and it keeps ◀ value ▶: a crowded bar is harder to read than cycling.
    readonly property int maxSegments: 4
    readonly property real maxSegmentsWidth: Theme.px(380)
    readonly property int segInset: Theme.pad(2)   // the lit segment sits this far inside its pill
    readonly property var options: r.options ? r.options() : []
    readonly property int optionIndex: options.indexOf(value)
    readonly property bool segmented: r.adjustable === true && !!r.choose && options.length >= 2 && options.length <= maxSegments
                                      && measure.width + 2 * segInset <= maxSegmentsWidth
    // The width the segments would take, measured whether or not they show.
    Row {
        id: measure
        visible: false
        spacing: Theme.pad(2)
        Repeater {
            model: formRow.options
            Text { required property string modelData; text: modelData; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                   width: implicitWidth + 2 * Theme.pad(12) }
        }
    }

    width: formRow.list.width
    height: Theme.even(Math.max(Theme.controlH + Theme.pad(8), (isButton ? 0 : texts.height + 2 * Theme.pad(10)), control.height + 2 * Theme.pad(10)))
    radius: Theme.radius
    color: cur ? Theme.fillRow : rowMouse.pressed ? Theme.fillSelected : rowMouse.containsMouse && app.hoverAt(rowMouse) ? Theme.fillSubtle : "transparent"

    border.width: cur ? Theme.ringRowWidth : 0
    border.color: editing ? Theme.accent : Theme.ringRow

    // Divider under each row (not under the highlighted one).
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.pad(12); rightMargin: Theme.pad(12) }
        height: 1
        color: Theme.hairline
        visible: !formRow.cur && formRow.index < formRow.list.count - 1
    }

    // The label, and what it does under it.
    Column {
        id: texts
        visible: !formRow.isButton
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(24); verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(2)
        Text {
            width: parent.width
            text: formRow.r.label
            color: formRow.ink
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: formRow.detail !== "" || formRow.changed
            text: formRow.detailStyled
            textFormat: Text.StyledText
            color: formRow.cur ? Theme.textDim : Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.fontCaption
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: formRow.changed ? 3 : 2
            elide: Text.ElideRight
        }
    }

    // A plain action: a button.
    Rectangle {
        visible: formRow.isButton
        anchors { left: parent.left; leftMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        width: buttonText.implicitWidth + 2 * Theme.pad(16)
        height: Theme.controlH - Theme.pad(10)
        radius: height / 2
        color: formRow.cur ? Theme.fillSelected : Theme.fillControl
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

    // The control, at the right edge.
    Row {
        id: control
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(12)

        // On/off: a switch.
        Rectangle {
            visible: formRow.isToggle
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.px(48); height: Theme.px(28); radius: height / 2
            color: formRow.on ? Theme.accent : Theme.track
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            Rectangle {
                width: Theme.px(24); height: width; radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: formRow.on ? parent.width - width - Theme.px(2) : Theme.px(2)
                Behavior on x { NumberAnimation { duration: Theme.move(140); easing.type: Easing.OutCubic } }
                color: "white"
            }
        }

        // A choice among few, short options: all of them, the picked one lit.
        Rectangle {
            visible: formRow.segmented
            anchors.verticalCenter: parent.verticalCenter
            width: segRow.width + 2 * formRow.segInset
            height: Theme.controlH - Theme.pad(10)
            radius: height / 2
            color: Theme.fillControl
            Row {
                id: segRow
                x: formRow.segInset
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.pad(2)
                Repeater {
                    model: formRow.options
                    Rectangle {
                        id: seg
                        required property string modelData
                        required property int index
                        readonly property bool picked: index === formRow.optionIndex
                        width: segText.implicitWidth + 2 * Theme.pad(12)
                        height: Theme.controlH - Theme.pad(10) - 2 * formRow.segInset
                        radius: height / 2
                        color: picked ? Theme.text : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.anim } }
                        Text {
                            id: segText
                            anchors.centerIn: parent
                            text: seg.modelData
                            color: seg.picked ? Theme.bg : Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBody
                            font.weight: Font.DemiBold
                            Behavior on color { ColorAnimation { duration: Theme.anim } }
                        }
                        MouseArea { anchors.fill: parent; onClicked: { formRow.selected(); formRow.r.choose(seg.index) } }
                    }
                }
            }
        }

        // A choice among many, or long, options: ◀ value ▶.
        Row {
            visible: formRow.r.adjustable === true && !formRow.segmented
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.pad(12)
            Text { text: "◀"; color: formRow.editing ? Theme.accent : formRow.cur ? Theme.textDim : Theme.textFaint; font.pixelSize: Theme.fontCaption; anchors.verticalCenter: parent.verticalCenter
                   MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { formRow.selected(); formRow.r.adjust(-1) } } }
            Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                   anchors.verticalCenter: parent.verticalCenter }
            Text { text: "▶"; color: formRow.editing ? Theme.accent : formRow.cur ? Theme.textDim : Theme.textFaint; font.pixelSize: Theme.fontCaption; anchors.verticalCenter: parent.verticalCenter
                   MouseArea { anchors { fill: parent; margins: -Theme.px(10) } onClicked: { formRow.selected(); formRow.r.adjust(1) } } }
        }

        // A value that opens an editor or a page: value ›.
        Row {
            visible: !formRow.isToggle && !formRow.r.adjustable && !formRow.isButton
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.pad(8)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: ["valid", "invalid", "offline", "error"].indexOf(formRow.status) >= 0
                text: formRow.status === "valid" ? "✓" : "✕"
                color: formRow.status === "valid" ? Theme.good : Theme.danger
                font.pixelSize: Theme.fontBody
                font.weight: Font.DemiBold
            }
            Text { text: formRow.value; color: formRow.ink; font.family: Theme.font; font.pixelSize: Theme.fontBody; font.weight: Font.DemiBold
                   anchors.verticalCenter: parent.verticalCenter }
            Text { visible: !!formRow.r.action; text: "›"; color: formRow.soft; font.pixelSize: Theme.fontTitle; anchors.verticalCenter: parent.verticalCenter
                   anchors.verticalCenterOffset: -Theme.px(2) }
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
