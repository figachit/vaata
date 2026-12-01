import QtQuick
import QtQuick.Templates as T

// A choice among a few short options, all shown side by side, the picked one lit. Each option is a Qt Quick Controls
// button that takes no focus (the row keeps it, and ◀ ▶ on the row move through the options). `currentIndex` follows
// the setting; a click asks for an option with `chosen`.
Rectangle {
    id: root
    property var options: []
    property int currentIndex: -1
    property string accessibleName
    signal chosen(int index)
    readonly property int inset: Theme.pad(2)
    function option(i) { return rep.itemAt(i) }

    implicitWidth: row.width + 2 * inset
    implicitHeight: Theme.controlH - Theme.pad(10)
    radius: height / 2
    color: Theme.fillControl
    Accessible.role: Accessible.Grouping
    Accessible.name: accessibleName

    Row {
        id: row
        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.pad(2)
        Repeater {
            id: rep
            model: root.options
            T.AbstractButton {
                id: seg
                required property string modelData
                required property int index
                readonly property bool picked: index === root.currentIndex
                readonly property bool hoverLook: hovered && app.hoverAt(seg)
                text: modelData
                checkable: false
                checked: picked
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                padding: 0
                implicitWidth: segText.implicitWidth + 2 * Theme.pad(12)
                implicitHeight: root.implicitHeight - 2 * root.inset
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData
                Accessible.checkable: true
                Accessible.checked: picked
                onClicked: root.chosen(index)
                background: Rectangle {
                    radius: height / 2
                    color: seg.picked ? Theme.text : seg.pressed ? Theme.fillStrong : seg.hoverLook ? Theme.fillSelected : "transparent"
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                }
                contentItem: Text {
                    id: segText
                    text: seg.modelData
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: seg.picked ? Theme.bg : Theme.textDim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontBody
                    font.weight: Font.DemiBold
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
        }
    }
}
