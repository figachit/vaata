import QtQuick

ListRow {
    id: formRow
    readonly property ListView list: ListView.view
    signal picked()
    signal activated()
    required property var modelData
    required property int index
    readonly property var r: modelData
    readonly property bool cur: ListView.isCurrentItem && formRow.list.activeFocus
    current: cur
    enabled: r.enabled !== false
    divider: index < list.count - 1
    readonly property bool isToggle: r.toggle !== undefined
    readonly property bool on: isToggle && r.toggle()
    // Only the row being changed: refreshing rows stay quiet.
    onOnChanged: if (cur) sounds.play(on ? "toggle-on" : "toggle-off")
    onValueChanged: if (cur && r.adjustable) sounds.play("adjust")
    readonly property string value: r.value ? r.value() : ""
    readonly property string detail: typeof r.detail === "function" ? r.detail() : (r.detail || "")
    readonly property string status: r.status ? r.status() : ""
    readonly property bool changed: r.changed ? r.changed() : false
    readonly property string detailStyled: Theme.escapeHtml(detail)
        + (changed ? (detail !== "" ? "&nbsp;&nbsp;·&nbsp;&nbsp;" : "")
                     + "<font color=\"" + (cur ? Theme.textSoft : Theme.textDim) + "\">" + Theme.escapeHtml(qsTr("Default: %1").arg(r.defaultText)) + "</font>" : "")
    readonly property bool isButton: r.button === true || (!isToggle && !r.adjustable && !r.value && !!r.action)
    readonly property bool opens: isButton || (!!r.action && !isToggle && !r.adjustable)
    pressFeedback: opens
    pointer: opens
    onClicked: opens ? formRow.activated() : formRow.picked()
    Accessible.name: r.label
    Accessible.description: detail
    readonly property color ink: Theme.text

    readonly property var options: r.options ? r.options() : []
    readonly property int optionIndex: options.indexOf(value)
    readonly property bool hasSelect: r.adjustable === true && !!r.choose && options.length >= 2
    readonly property bool selectOpen: rowControl.listOpen
    function openSelect() { rowControl.openList() }

    width: formRow.list.width
    height: Theme.even(Math.max(Theme.formRowMin, texts.height + 2 * Theme.formRowPad, control.height + 2 * Theme.pad(10)))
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

    Loader {
        active: !!formRow.r.progress && formRow.r.progress() >= 0
        anchors.fill: parent
        sourceComponent: Item { EdgeProgress { cornerRadius: Theme.radius; value: formRow.r.progress() } }
    }

    Row {
        id: control
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        spacing: Theme.pad(12)

        IconButton {
            visible: !!formRow.r.remove
            anchors.verticalCenter: parent.verticalCenter
            icon.name: "trash"
            iconSize: Theme.px(20)
            implicitHeight: Theme.controlH - Theme.pad(10)
            accessibleName: qsTr("Remove")
            tone: "danger"
            quiet: true
            focusPolicy: Qt.NoFocus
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
            chevron: !!formRow.r.action && formRow.r.chevron !== false   // the secret tap on the version opens nothing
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
