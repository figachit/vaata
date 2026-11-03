import QtQuick

// Right-hand overlay that leaves most of the video visible.
FocusScope {
    id: root
    property bool open: false
    property string title
    // A click anywhere outside the open panel; each panel closes itself on it.
    signal dismissRequested()
    default property alias content: body.data

    anchors { top: parent.top; bottom: parent.bottom }
    width: Math.min(Theme.px(440), parent.width * 0.36)
    x: open ? parent.width - width : parent.width
    visible: open || x < parent.width
    // Drop focus when closing, otherwise the parent FocusScope would hand
    // focus straight back to us.
    onOpenChanged: if (!open) focus = false
    Behavior on x { NumberAnimation { duration: Theme.move(200); easing.type: Easing.OutCubic } }

    // Clicks outside the open panel close it (the catcher covers the rest of
    // the screen just below the panel).
    MouseArea {
        parent: root.parent
        anchors.fill: parent
        z: root.z - 0.5
        visible: root.open
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: root.dismissRequested()
        onWheel: (w) => w.accepted = true
    }

    // Swallow every click, scroll and hover on the panel so nothing reaches
    // the video underneath (a click there pauses, the wheel changes volume).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        hoverEnabled: true
        onWheel: (w) => w.accepted = true
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#990B0D11" }
            GradientStop { position: 0.12; color: "#E60B0D11" }
            GradientStop { position: 1.0; color: "#F20B0D11" }
        }
    }

    Text {
        id: heading
        anchors { left: parent.left; leftMargin: Theme.px(28); top: parent.top; topMargin: Theme.px(28) }
        text: root.title
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontTitle
        font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
        font.weight: Font.Bold
    }

    Item {
        id: body
        anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: parent.bottom
                  leftMargin: Theme.px(20); rightMargin: Theme.px(20); topMargin: Theme.px(16); bottomMargin: Theme.px(20) }
    }
}
