import QtQuick

Row {
    id: ctl
    property string kind: "value"
    property string label
    property string value
    property bool on: false
    property bool current: false
    property string status
    property bool chevron: false
    property bool check: false
    property var options: []
    property var colors: []
    property int optionIndex: -1
    property bool canPrevious: true
    property bool canNext: true
    // A long value is cut, not the label.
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
    Label {
        id: statusMark
        visible: ctl.kind === "value" && ["valid", "invalid", "offline", "error"].indexOf(ctl.status) >= 0
        anchors.verticalCenter: parent.verticalCenter
        text: ctl.status === "valid" ? "✓" : "✕"
        color: ctl.status === "valid" ? Theme.good : Theme.danger
        role: "body"
        font.weight: Font.DemiBold
    }
    Label {
        role: "body"
        visible: ctl.kind === "value" && ctl.value !== ""
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, Math.max(0, ctl.maxWidth - ctl.marks))
        elide: Text.ElideRight
        text: ctl.value
        color: Theme.text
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
    // A shape, not only a colour.
    Icon {
        id: checkIcon
        visible: ctl.check
        anchors.verticalCenter: parent.verticalCenter
        name: "check"
        color: Theme.accent
    }
}
