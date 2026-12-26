import QtQuick

// Stays while focused, even if `wanted` turns false: focus must not sit on a hidden item.
Pressable {
    id: act
    property string label
    property bool wanted: true
    property bool active: false
    signal activated()
    readonly property color pillFill: look === "focus" ? Theme.text : isPressed ? Theme.fillStrong
                                    : look === "clickFocus" ? Theme.fillSelected : look === "hover" ? Theme.fillControl : "transparent"
    focusPolicy: Qt.NoFocus
    Accessible.name: label
    onClicked: act.activated()
    signal moveLeft()
    signal moveRight()
    signal moveUp()
    signal moveDown()

    property int size: Theme.controlH
    visible: wanted || activeFocus
    readonly property bool lit: look === "focus" || look === "pressed"
    implicitWidth: pill.width
    implicitHeight: size

    Rectangle {
        id: pill
        height: act.size
        width: act.lit ? Math.max(act.size, content.width + 2 * Theme.pad(14)) : act.size
        radius: height / 2
        color: act.pillFill
        Behavior on color { ColorAnimation { duration: Theme.move(Theme.anim); easing.type: Easing.OutCubic } }
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Theme.pad(6)
            Icon { anchors.verticalCenter: parent.verticalCenter; name: act.icon.name; size: Theme.px(22); color: act.lit ? Theme.bg : act.active ? Theme.accent : Theme.textDim }
            Label {
                role: "caption"
                visible: act.lit
                anchors.verticalCenter: parent.verticalCenter
                text: act.label
                color: Theme.bg
                font.weight: Font.DemiBold
            }
        }
    }
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space && e.isAutoRepeat) e.accepted = true }
    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: if (!e.isAutoRepeat) act.activated(); break
        // A held Space comes as release and press pairs: the template would click on each.
        case Qt.Key_Space: if (!e.isAutoRepeat) { e.accepted = false; return } break
        case Qt.Key_Left: act.moveLeft(); break
        case Qt.Key_Right: act.moveRight(); break
        case Qt.Key_Up: act.moveUp(); break
        case Qt.Key_Down: act.moveDown(); break
        default: e.accepted = false; return
        }
        e.accepted = true
    }
}
