import QtQuick
import QtQuick.Templates as T

// A button inside an EntryField (the keyboard, Clear): a bare icon at rest, a white pill that names itself while it has the focus (there is no hover on the Deck to explain an icon). It stays while it holds the focus even if `wanted` turns false, so the focus is never on a hidden item.
T.AbstractButton {
    id: act
    property string label
    // Whether the button belongs now (Clear: the field has text).
    property bool wanted: true
    // A state it shows at rest: the keyboard button is accent-coloured while the built-in keyboard is on.
    property bool active: false
    signal activated()
    // Qt Quick Controls' button: hover, Space and a screen reader's name come from it. Its icon is `icon.name`.
    // The full look (a white pill that names itself) shows while keys are in use; after a click, a faint fill.
    readonly property bool keyLit: activeFocus && !keyInjector.mouseActive
    readonly property bool hoverLook: hovered && app.hoverAt(act)
    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    padding: 0
    Accessible.role: Accessible.Button
    Accessible.name: label
    onClicked: act.activated()
    signal moveLeft()
    signal moveRight()
    signal moveUp()
    signal moveDown()

    property int size: Theme.controlH
    visible: wanted || activeFocus
    implicitWidth: pill.width
    implicitHeight: size

    Rectangle {
        id: pill
        height: act.size
        width: act.keyLit ? Math.max(act.size, content.width + 2 * Theme.pad(14)) : act.size
        radius: height / 2
        color: act.keyLit ? Theme.text : act.activeFocus ? Theme.fillSelected : act.hoverLook ? Theme.fillControl : "transparent"
        Row {
            id: content
            anchors.centerIn: parent
            spacing: Theme.pad(6)
            Icon { anchors.verticalCenter: parent.verticalCenter; name: act.icon.name; size: Theme.px(22); color: act.keyLit ? Theme.bg : act.active ? Theme.accent : Theme.textDim }
            Text {
                visible: act.keyLit
                anchors.verticalCenter: parent.verticalCenter
                text: act.label
                color: Theme.bg
                font.family: Theme.font
                font.pixelSize: Theme.fontCaption
                font.weight: Font.DemiBold
            }
        }
    }
    Keys.onReleased: (e) => { if (e.key === Qt.Key_Space && e.isAutoRepeat) e.accepted = true }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    Keys.onPressed: (e) => {
        switch (e.key) {
        case Qt.Key_Return: case Qt.Key_Enter: if (!e.isAutoRepeat) act.activated(); break
        // A held Space is one press: its repeats are kept from the template, which would click on each.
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
