import QtQuick
import QtQuick.Templates as T

// A row of the Settings list (see Settings.rows), on Qt Quick Controls' list row: the label, and under it what it does,
// on the left; the control on the right edge: a switch, ‹ value › (or a few short options side by side), a value that
// opens something, or nothing for a plain action. With a mouse, a click on a switch, value or options row only selects
// it and its own control acts; a row that runs an action or opens something acts on a click. A library folder has a
// Remove button. The row takes no focus itself: the list keeps it, for the controller.
T.ItemDelegate {
    id: formRow
    readonly property ListView list: ListView.view   // the list it's in
    signal selected()    // a click on it: it becomes the current row
    signal activated()   // a click on its button or the row itself
    required property var modelData
    required property int index
    readonly property var r: modelData
    readonly property bool cur: ListView.isCurrentItem && formRow.list.activeFocus
    // The full focus look: the current row while keys or the controller are in use. After a click or tap it is faint.
    readonly property bool keyFocus: cur && !keyInjector.mouseActive
    readonly property bool hoverLook: hovered && app.hoverAt(formRow)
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
    // A plain action ("Add folder…", "Update library"): a plain row like the others (Android TV: no button inside a list row, the row's ring is the focus); its value ("Updating…") stands in for the label while it runs.
    readonly property bool isButton: r.button === true || (!isToggle && !r.adjustable && !r.value && !!r.action)
    // A click on the row itself acts: a plain action, or a value that opens an editor or a page (›).
    readonly property bool opens: isButton || (!!r.action && !isToggle && !r.adjustable)
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    padding: 0
    onClicked: opens ? formRow.activated() : formRow.selected()
    Accessible.role: Accessible.ListItem
    Accessible.name: r.label
    Accessible.description: detail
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
    height: Theme.even(Math.max(Theme.formRowMin, texts.height + 2 * Theme.formRowPad, control.height + 2 * Theme.pad(10)))
    background: Rectangle {
        radius: Theme.radius
        color: formRow.keyFocus ? Theme.fillRow : formRow.cur ? Theme.fillRowSelected
             : formRow.pressed && formRow.opens ? Theme.fillSelected : formRow.hoverLook ? Theme.fillRowHover : "transparent"
        border.width: formRow.keyFocus ? Theme.ringRowWidth : 0
        border.color: Theme.ringRow

        // Divider under each row (not under the highlighted one).
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: Theme.pad(12); rightMargin: Theme.pad(12) }
            height: 1
            color: Theme.hairline
            visible: !formRow.cur && formRow.index < formRow.list.count - 1
        }
    }

    // The label, and what it does under it.
    Column {
        id: texts
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(24); verticalCenter: parent.verticalCenter }
        spacing: Theme.formRowSpacing
        Text {
            width: parent.width
            text: formRow.isButton ? (formRow.value || formRow.r.label) : formRow.r.label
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

    // The control, at the right edge.
    Row {
        id: control
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(12)

        // A library folder: removed with this, or with X / F2 on the row.
        Button {
            visible: !!formRow.r.remove
            anchors.verticalCenter: parent.verticalCenter
            icon.name: "trash"
            iconSize: Theme.px(20)
            implicitHeight: Theme.controlH - Theme.pad(10)
            tip: qsTr("Remove")
            tipDelay: 0
            flat: true
            quietDanger: true
            focusPolicy: Qt.NoFocus
            // ◀ past the folder's first type moves here (see FormList).
            selected: formRow.cur && formRow.list.onRemove === true && !keyInjector.mouseActive   // qmllint disable missing-property
            onActivated: { formRow.selected(); formRow.r.remove() }
        }

        // On/off: a switch.
        Switch {
            visible: formRow.isToggle
            anchors.verticalCenter: parent.verticalCenter
            checked: formRow.on
            accessibleName: formRow.r.label
            onClicked: { formRow.selected(); formRow.r.action() }
        }

        // A choice among few, short options: all of them, the picked one lit.
        Segmented {
            visible: formRow.segmented
            anchors.verticalCenter: parent.verticalCenter
            options: formRow.options
            currentIndex: formRow.optionIndex
            accessibleName: formRow.r.label
            onChosen: (i) => { formRow.selected(); formRow.r.choose(i) }
        }

        // A choice among many, or long, options: ‹ value ›.
        Stepper {
            visible: formRow.r.adjustable === true && !formRow.segmented
            anchors.verticalCenter: parent.verticalCenter
            value: formRow.value
            accessibleName: formRow.r.label
            onStep: (dir) => { formRow.selected(); formRow.r.adjust(dir) }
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

    HoverHandler { cursorShape: formRow.opens ? Qt.PointingHandCursor : Qt.ArrowCursor }
}
