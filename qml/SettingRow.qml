import QtQuick

ListRow {
    id: root
    property string label
    property string value
    property string detail
    property bool picked: false
    property bool adjustable: false
    property bool switchable: false
    property bool on: false
    onOnChanged: if (switchable && current) sounds.play(on ? "toggle-on" : "toggle-off")
    property bool header: false
    property bool separator: false
    property bool chevron: false
    property bool busy: false
    property bool canPrevious: true
    property bool canNext: true
    readonly property bool plain: header || separator
    onValueChanged: if (adjustable && current) sounds.play("adjust")
    onPickedChanged: if (picked && current) sounds.play("choose")
    signal adjust(int dir)
    enabled: !plain
    dimmed: false
    Accessible.name: label
    Accessible.description: detail

    height: separator ? Theme.px(18)
          : header ? Theme.even(Theme.controlH * 1.2)
          : detail !== "" ? Theme.even(Theme.controlH + Theme.pad(14) + (detailText.lineCount - 1) * Math.round(detailText.implicitHeight / Math.max(1, detailText.lineCount)))
          : Theme.controlH + Theme.pad(4)

    Label {
        id: labelText
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(10)
                  top: parent.top; topMargin: root.detail !== "" ? Theme.pad(8) : 0
                  bottom: root.detail !== "" ? undefined : parent.bottom; bottomMargin: root.header ? Theme.pad(8) : 0 }
        verticalAlignment: root.header ? Text.AlignBottom : Text.AlignVCenter
        height: root.detail !== "" ? implicitHeight : undefined
        text: root.label
        textFormat: Text.PlainText
        color: root.header ? Theme.textFaint : Theme.text
        role: root.header ? "caption" : "body"
        font.weight: root.header ? Font.DemiBold : Font.Normal
        upper: root.header
        elide: Text.ElideMiddle
    }
    Label {
        id: detailText
        visible: root.detail !== ""
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(10)
                  bottom: parent.bottom; bottomMargin: Theme.pad(8) }
        text: root.detail
        textFormat: Text.PlainText
        color: root.current ? Theme.textDim : Theme.textFaint
        role: "caption"
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    // The value gives way before the label.
    RowControl {
        id: control
        visible: !root.plain && !root.busy
        anchors { right: parent.right; rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        kind: root.switchable ? "switch" : root.adjustable ? "stepper" : "value"
        label: root.label
        value: root.value
        on: root.on
        current: root.current
        chevron: root.chevron
        check: root.picked
        canPrevious: root.canPrevious
        canNext: root.canNext
        maxWidth: Math.max(Theme.px(96), root.width - 2 * Theme.pad(14) - Theme.pad(10) - labelText.implicitWidth)
        onToggled: root.clicked()
        onStep: (dir) => root.adjust(dir)
    }
    Loader {
        active: root.busy
        anchors { right: control.right; verticalCenter: parent.verticalCenter }
        sourceComponent: Spinner { size: Theme.even(Theme.px(20)) }
    }
    Rectangle {
        visible: root.separator
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        height: 1
        color: Theme.hairline
    }
}
