import QtQuick

// A focusable list row of the player panels and the page lists: label on the left, value or control on the right, on
// ListRow (the states and the fill) and RowControl (the control, as in Settings). Left/Right adjust when `adjustable`.
// With a mouse: click activates, the Stepper's ‹ › adjust.
ListRow {
    id: root
    property string label
    property string value
    property string detail
    property bool picked: false       // radio-style pick: a check at the right edge, so every label starts at the same left edge
    property bool adjustable: false
    property bool switchable: false   // an on/off switch at the right edge instead of a value; A flips it
    property bool on: false
    onOnChanged: if (switchable && current) sounds.play(on ? "toggle-on" : "toggle-off")
    property bool header: false
    property bool separator: false    // a thin line between groups of rows
    property bool chevron: false      // › at the right edge: A opens a list or page
    property bool canPrevious: true   // an adjustable row at the end of its range
    property bool canNext: true
    readonly property bool plain: header || separator
    // ◀▶ on a value (subtitle size, delay, …) ticks; a radio-style pick chooses.
    onValueChanged: if (adjustable && current) sounds.play("adjust")
    onPickedChanged: if (picked && current) sounds.play("choose")
    signal adjust(int dir)
    // A header or a line takes no click, and is not dimmed for it.
    enabled: !plain
    dimmed: false
    Accessible.name: label
    Accessible.description: detail

    // A long description wraps to a second line. A header has room above it so groups read as groups; its label sits at the bottom, next to its rows.
    height: separator ? Theme.px(18)
          : header ? Theme.even(Theme.controlH * 1.2)
          : detail !== "" ? Theme.even(Theme.controlH + Theme.pad(14) + (detailText.lineCount - 1) * Math.round(detailText.implicitHeight / Math.max(1, detailText.lineCount)))
          : Theme.controlH + Theme.pad(4)

    Text {
        id: labelText
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(10)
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
        anchors { left: parent.left; leftMargin: Theme.pad(14); right: control.left; rightMargin: Theme.pad(10)
                  bottom: parent.bottom; bottomMargin: Theme.pad(8) }
        text: root.detail
        color: root.current ? Theme.textDim : Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontCaption   // reading text: not smaller than 13 px
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }
    // The value gives way before the label: a long one (a track name with a long title) is cut with …, and the label keeps at least its own width.
    RowControl {
        id: control
        visible: !root.plain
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
    Rectangle {
        visible: root.separator
        anchors { left: parent.left; right: parent.right; leftMargin: Theme.pad(14); rightMargin: Theme.pad(14); verticalCenter: parent.verticalCenter }
        height: 1
        color: Theme.hairline
    }
}
