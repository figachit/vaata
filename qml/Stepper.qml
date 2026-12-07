import QtQuick
import QtQuick.Templates as T

// A value stepped through a list (Text size, Info language): one pill holding ‹, the value and ›, like the options of
// a Select. The ‹ › segments are Qt Quick Controls buttons that take no focus: the row keeps it, and ◀ ▶ on the
// row step the value as before.
Rectangle {
    id: root
    property string value
    property string accessibleName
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

    component Segment: T.AbstractButton {
        id: seg
        property string glyph
        readonly property bool hoverLook: hovered && app.hoverAt(seg)
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        padding: 0
        implicitWidth: root.implicitHeight - 2 * root.inset
        implicitHeight: implicitWidth
        Accessible.role: Accessible.Button
        background: Rectangle {
            radius: height / 2
            color: seg.pressed ? Theme.text : seg.hoverLook ? Theme.fillSelected : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
        }
        contentItem: Item {
            Icon { anchors.centerIn: parent; name: seg.glyph; size: Theme.px(18); color: seg.pressed ? Theme.bg : Theme.text }
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    Row {
        id: row
        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        Segment { id: prevSeg; glyph: "stepLeft"; Accessible.name: qsTr("Previous"); onClicked: root.step(-1) }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Theme.pad(6)
            rightPadding: Theme.pad(6)
            text: root.value
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
        }
        Segment { id: nextSeg; glyph: "stepRight"; Accessible.name: qsTr("Next"); onClicked: root.step(1) }
    }
}
