import QtQuick

// A value stepped through a list (Text size, Info language): one pill holding ‹, the value and ›, like the options of
// a Select. The ‹ › segments are Pressables (same states as every button) that take no focus: the row keeps it, and ◀ ▶ on the
// row step the value as before.
Rectangle {
    id: root
    property string value
    property string accessibleName
    // False at the end of a range that does not wrap: that segment is dimmed and does nothing.
    property bool canPrevious: true
    property bool canNext: true
    // The value gives way (is cut with …) when the row is short of room; chrome is what the pill adds around it.
    property real maxValueWidth: Number.POSITIVE_INFINITY
    readonly property real chrome: 2 * (implicitHeight - 2 * inset) + 2 * inset + 2 * Theme.pad(6)
    signal step(int dir)
    readonly property alias previous: prevSeg
    readonly property alias next: nextSeg
    readonly property int inset: Theme.pad(2)

    implicitWidth: row.width + 2 * inset
    implicitHeight: Theme.controlH - Theme.pad(10)
    radius: height / 2
    color: Theme.fillControl
    Accessible.role: Accessible.SpinBox
    Accessible.name: accessibleName
    Accessible.description: value

    component Segment: Pressable {
        id: seg
        property string glyph
        focusPolicy: Qt.NoFocus
        opacity: enabled ? 1 : 0.38
        implicitWidth: root.implicitHeight - 2 * root.inset
        implicitHeight: implicitWidth
        background: Rectangle {
            radius: height / 2
            color: seg.isPressed ? Theme.text : seg.look === "hover" ? Theme.fillSelected : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        }
        contentItem: Item {
            Icon { anchors.centerIn: parent; name: seg.glyph; size: Theme.px(18); color: seg.isPressed ? Theme.bg : Theme.text }
        }
    }

    Row {
        id: row
        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        Segment { id: prevSeg; glyph: "stepLeft"; enabled: root.canPrevious; Accessible.name: qsTr("Previous"); onClicked: root.step(-1) }
        Label {
            role: "body"
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Theme.pad(6)
            rightPadding: Theme.pad(6)
            width: Math.min(implicitWidth, Math.max(0, root.maxValueWidth))
            elide: Text.ElideRight
            text: root.value
            font.weight: Font.DemiBold
        }
        Segment { id: nextSeg; glyph: "stepRight"; enabled: root.canNext; Accessible.name: qsTr("Next"); onClicked: root.step(1) }
    }
}
