import QtQuick

// A button inside an EntryField (the keyboard, Clear): a bare icon at rest, a white pill that names itself while it has the focus (there is no hover on the Deck to explain an icon). It stays while it holds the focus even if `wanted` turns false, so the focus is never on a hidden item.
Item {
    id: act
    property string icon
    property string label
    // Whether the button belongs now (Clear: the field has text).
    property bool wanted: true
    // A state it shows at rest: the keyboard button is accent-coloured while the built-in keyboard is on.
    property bool active: false
    signal activated()
    signal moveLeft()
    signal moveRight()
    signal moveUp()
    signal moveDown()

    property int size: Theme.controlH
    visible: wanted || activeFocus
    width: pill.width
    height: size

    Rectangle {
        id: pill
        height: act.size
        width: act.activeFocus ? Math.max(act.size, content.width + 2 * Theme.pad(14)) : act.size
        radius: height / 2
        color: act.activeFocus ? Theme.text : "transparent"
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Theme.pad(6)
            Icon { anchors.verticalCenter: parent.verticalCenter; name: act.icon; size: Theme.px(22); color: act.activeFocus ? Theme.bg : act.active ? Theme.accent : Theme.textDim }
            Text {
                visible: act.activeFocus
                anchors.verticalCenter: parent.verticalCenter
                text: act.label
                color: Theme.bg
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
            }
        }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: act.activated() }
    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: if (!e.isAutoRepeat) act.activated(); break
        case Qt.Key_Left: act.moveLeft(); break
        case Qt.Key_Right: act.moveRight(); break
        case Qt.Key_Up: act.moveUp(); break
        case Qt.Key_Down: act.moveDown(); break
        default: e.accepted = false; return
        }
        e.accepted = true
    }
}
