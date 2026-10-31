import QtQuick

// Focusable pill button. Activated with Return/Enter.
FocusScope {
    id: root
    property string text
    property string icon
    property bool primary: false
    property bool checked: false
    signal activated()

    implicitWidth: row.implicitWidth + Theme.px(36)
    implicitHeight: Theme.px(44)
    activeFocusOnTab: true

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.activeFocus ? (root.primary ? Theme.accent : Theme.text)
                                : mouse.containsMouse ? Qt.rgba(1, 1, 1, 0.24)
                                : (root.primary ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10))
        border.width: root.checked && !root.activeFocus ? Theme.px(2) : 0
        border.color: Theme.accent
        Behavior on color { ColorAnimation { duration: Theme.anim } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: Theme.px(8)
        Text {
            visible: root.icon !== ""
            text: root.icon
            color: label.color
            font.pixelSize: Theme.fontBody
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: label
            text: root.text
            color: root.activeFocus ? Theme.accentText : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontBody
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Keys.onReturnPressed: root.activated()
    Keys.onEnterPressed: root.activated()
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: { root.forceActiveFocus(); root.activated() }
    }
}
