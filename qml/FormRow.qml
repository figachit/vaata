import QtQuick

// A row of the Settings list (see Settings.rows), on ListRow: the label, and under it what it does,
// on the left; the control on the right edge: a switch, ‹ value › (or a few short options side by side), a value that
// opens something, or nothing for a plain action. With a mouse, a click on a switch, value or options row only selects
// it and its own control acts; a row that runs an action or opens something acts on a click. A library folder has a
// Remove button. The row takes no focus itself: the list keeps it, for the controller.
ListRow {
    id: formRow
    readonly property ListView list: ListView.view   // the list it's in
    signal picked()      // a click on it: it becomes the current row
    signal activated()   // a click on its button or the row itself
    required property var modelData
    required property int index
    readonly property var r: modelData
    readonly property bool cur: ListView.isCurrentItem && formRow.list.activeFocus
    current: cur
    enabled: r.enabled !== false
    divider: index < list.count - 1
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
    pressFeedback: opens
    pointer: opens
    onClicked: opens ? formRow.activated() : formRow.picked()
    Accessible.name: r.label
    Accessible.description: detail
    readonly property color ink: Theme.text

    // A choice among named options is a pop-out select (r.options() and r.choose(i); the text of each is what r.value()
    // returns when it is picked). Other adjustable rows (numbers) keep ‹ value ›.
    readonly property var options: r.options ? r.options() : []
    readonly property int optionIndex: options.indexOf(value)
    readonly property bool hasSelect: r.adjustable === true && !!r.choose && options.length >= 2
    readonly property bool selectOpen: rowControl.listOpen
    function openSelect() { rowControl.openList() }

    width: formRow.list.width
    height: Theme.even(Math.max(Theme.formRowMin, texts.height + 2 * Theme.formRowPad, control.height + 2 * Theme.pad(10)))
    // The label, and what it does under it.
    Column {
        id: texts
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(24); verticalCenter: parent.verticalCenter }
        spacing: Theme.formRowSpacing
        Label {
            role: "body"
            width: parent.width
            text: formRow.isButton ? (formRow.value || formRow.r.label) : formRow.r.label
            color: formRow.ink
            elide: Text.ElideRight
        }
        Label {
            role: "caption"
            width: parent.width
            visible: formRow.detail !== "" || formRow.changed
            text: formRow.detailStyled
            textFormat: Text.StyledText
            color: formRow.cur ? Theme.textDim : Theme.textFaint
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
        IconButton {
            visible: !!formRow.r.remove
            anchors.verticalCenter: parent.verticalCenter
            icon.name: "trash"
            iconSize: Theme.px(20)
            implicitHeight: Theme.controlH - Theme.pad(10)
            accessibleName: qsTr("Remove")   // no tooltip: the red trash on a folder row is clear enough
            tone: "danger"
            quiet: true
            focusPolicy: Qt.NoFocus
            // ◀ past the folder's first type moves here (see FormList).
            selected: formRow.cur && formRow.list.onRemove === true && !keyInjector.mouseActive   // qmllint disable missing-property
            onActivated: { formRow.picked(); formRow.r.remove() }
        }

        RowControl {
            id: rowControl
            anchors.verticalCenter: parent.verticalCenter
            kind: formRow.isToggle ? "switch" : formRow.hasSelect ? "select" : formRow.r.adjustable === true ? "stepper"
                : formRow.isButton ? "none" : "value"
            label: formRow.r.label
            value: formRow.value
            on: formRow.on
            current: formRow.cur
            status: formRow.status
            chevron: !!formRow.r.action && formRow.r.chevron !== false   // a row can opt out: the secret tap on the version opens nothing
            options: formRow.options
            optionIndex: formRow.optionIndex
            colors: formRow.r.optionColors ? formRow.r.optionColors() : []
            canPrevious: !formRow.r.canStep || formRow.r.canStep(-1)
            canNext: !formRow.r.canStep || formRow.r.canStep(1)
            maxWidth: formRow.width / 2
            onToggled: { formRow.picked(); formRow.r.action() }
            onChosen: (i) => { formRow.picked(); formRow.r.choose(i) }
            onStep: (dir) => { formRow.picked(); formRow.r.adjust(dir) }
        }
    }

}
