import QtQuick

// What sits at the right edge of a list row, for both row types (SettingRow in the player panels, FormRow in Settings), so
// a switch, a stepper, a select or a value looks and acts the same in each. `kind` picks one: "switch", "stepper",
// "select", "value" (text, with an optional › or ✓ after it) or "none". The row keeps the focus; this only reports.
Row {
    id: ctl
    property string kind: "value"
    property string label            // what a screen reader calls the control
    property string value
    property bool on: false
    property bool current: false     // the row has the focus: › is lighter then
    property string status           // "valid", "invalid", "offline", "error": a mark before the value
    property bool chevron: false     // › after the value: A opens a list or page
    property bool check: false       // ✓ after the value: the picked one of a radio-style list
    property var options: []         // the select's choices, with optional colour dots in `colors`
    property var colors: []
    property int optionIndex: -1
    property bool canPrevious: true  // a stepper at the end of its range
    property bool canNext: true
    // The most width the control may take: a long value is cut with … and the label keeps its own width.
    property real maxWidth: Number.POSITIVE_INFINITY
    readonly property bool listOpen: choice.listOpen
    function openList() { choice.openList() }
    signal toggled()
    signal step(int dir)
    signal chosen(int index)

    spacing: Theme.pad(8)
    readonly property real marks: (chevronIcon.visible ? chevronIcon.width + spacing : 0) + (checkIcon.visible ? checkIcon.width + spacing : 0)
                                  + (statusMark.visible ? statusMark.width + spacing : 0)

    Switch {
        visible: ctl.kind === "switch"
        anchors.verticalCenter: parent.verticalCenter
        checked: ctl.on
        accessibleName: ctl.label
        onClicked: ctl.toggled()
    }
    Select {
        id: choice
        visible: ctl.kind === "select"
        anchors.verticalCenter: parent.verticalCenter
        model: ctl.options
        currentIndex: ctl.optionIndex
        displayText: ctl.value
        colors: ctl.colors
        accessibleName: ctl.label
        onChosen: (i) => ctl.chosen(i)
    }
    Stepper {
        visible: ctl.kind === "stepper"
        anchors.verticalCenter: parent.verticalCenter
        value: ctl.value
        accessibleName: ctl.label
        canPrevious: ctl.canPrevious
        canNext: ctl.canNext
        maxValueWidth: ctl.maxWidth - chrome
        onStep: (dir) => ctl.step(dir)
    }
    Text {
        id: statusMark
        visible: ctl.kind === "value" && ["valid", "invalid", "offline", "error"].indexOf(ctl.status) >= 0
        anchors.verticalCenter: parent.verticalCenter
        text: ctl.status === "valid" ? "✓" : "✕"
        color: ctl.status === "valid" ? Theme.good : Theme.danger
        font.pixelSize: Theme.fontBody
        font.weight: Font.DemiBold
    }
    Label {
        role: "body"
        visible: ctl.kind === "value" && ctl.value !== ""
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, Math.max(0, ctl.maxWidth - ctl.marks))
        elide: Text.ElideRight
        text: ctl.value
        color: Theme.text   // values read as content, not as actions
        font.weight: Font.DemiBold
    }
    Icon {
        id: chevronIcon
        visible: ctl.kind === "value" && ctl.chevron
        anchors.verticalCenter: parent.verticalCenter
        name: "chevron"
        size: Theme.px(18)
        color: ctl.current ? Theme.textSoft : Theme.textFaint
    }
    // The picked row's mark: a shape, not only a colour.
    Icon {
        id: checkIcon
        visible: ctl.check
        anchors.verticalCenter: parent.verticalCenter
        name: "check"
        color: Theme.accent
    }
}
