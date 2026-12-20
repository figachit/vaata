import QtQuick

// A button inside an EntryField (the keyboard, Clear): a bare icon at rest, a white pill that names itself while it has the focus (there is no hover on the Deck to explain an icon). It stays while it holds the focus even if `wanted` turns false, so the focus is never on a hidden item.
Pressable {
    id: act
    property string label
    // Whether the button belongs now (Clear: the field has text).
    property bool wanted: true
    // A state it shows at rest: the keyboard button is accent-coloured while the built-in keyboard is on.
    property bool active: false
    signal activated()
    // The full look (a white pill that names itself) shows while keys are in use; after a click, a faint fill.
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
    // Open (labelled) while focused, and while Space or A holds it down.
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
