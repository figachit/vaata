import QtQuick

// Focusable pill button. Activated with Return/Enter or a click.
// `icon` is an Icon name ("play", "search", …); anything else is shown as
// text. Without `text` the button is a round icon button.
FocusScope {
    id: root
    property string text
    property string icon
    property bool primary: false
    property bool checked: false
    property bool flat: false          // no background until focused/hovered
    property string tip                // label shown above an icon button when focused or hovered
    // Gamepad button that triggers this action ("A", "B", "Y", …). Shown as
    // the device's glyph in place of the icon, like button prompts in games.
    property string hint
    readonly property bool hovered: mouse.containsMouse
    readonly property bool iconOnly: text === ""
    signal activated()

    implicitWidth: iconOnly ? implicitHeight : row.implicitWidth + Theme.px(36)
    implicitHeight: Theme.px(44)
    activeFocusOnTab: true

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.activeFocus ? (root.primary ? Theme.accent : Theme.text)
                                : root.hovered ? Qt.rgba(1, 1, 1, 0.24)
                                : root.flat ? "transparent"
                                : (root.primary ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
        border.width: root.checked && !root.activeFocus ? Theme.px(2) : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.anim } }
    }

    readonly property color fg: root.activeFocus ? Theme.accentText : Theme.text

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.px(8)
        ButtonGlyph {
            visible: root.hint !== ""
            btn: root.hint
            size: Theme.px(22)
            anchors.verticalCenter: parent.verticalCenter
        }
        Icon {
            id: iconItem
            visible: root.hint === "" && root.icon !== "" && has(root.icon)
            name: root.icon
            color: root.fg
            size: root.iconOnly ? Theme.px(24) : Theme.px(20)
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            visible: root.hint === "" && root.icon !== "" && !iconItem.visible
            text: root.icon
            color: root.fg
            font.pixelSize: Theme.fontBody
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: label
            visible: !root.iconOnly
            text: root.text
            color: root.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Rectangle {
        visible: root.tip !== "" && (root.activeFocus || root.hovered)
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: Theme.px(10) }
        width: tipText.implicitWidth + Theme.px(16)
        height: tipText.implicitHeight + Theme.px(8)
        radius: Theme.px(6)
        color: "#E6161A21"
        Text {
            id: tipText
            anchors.centerIn: parent
            text: root.tip
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
        }
    }

    // Auto-repeat is ignored: a held A that just opened a menu must not
    // press the menu's first button.
    Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) root.activated() }
    Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) root.activated() }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.activated() }
    }
}
