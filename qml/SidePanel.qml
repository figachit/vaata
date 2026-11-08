import QtQuick

// The player's Audio and Subtitles card: it floats at the right, inset from
// the edges, as tall as its content (at most about 70% of the screen), and
// grows out from the buttons at the bottom right. The video isn't dimmed, so
// subtitle size, position and colour changes show as they're made.
FocusScope {
    id: root
    property bool open: false
    property string title
    // The body's natural height, if the panel knows it (Audio: its rows);
    // -1 keeps the card at its full height.
    property real bodyHeight: -1
    // A click anywhere outside the open panel; each panel closes itself on it.
    signal dismissRequested()
    default property alias content: body.data

    readonly property real maxHeight: Math.min(parent.height * 0.72, Theme.px(600))
    width: Math.min(Theme.px(440), parent.width * 0.36)
    height: bodyHeight < 0 ? maxHeight : Math.min(maxHeight, body.y + bodyHeight + Theme.px(20))
    // Content changes (another tab, results arriving) resize it smoothly;
    // it opens at its size, without growing into it.
    Behavior on height { enabled: root.open && root.opacity === 1; NumberAnimation { duration: Theme.move(200); easing.type: Easing.OutCubic } }
    x: parent.width - width - Theme.gutter
    y: parent.height - height - Theme.px(32)
    // Grows from its bottom-right corner, towards the buttons it came from;
    // closing is a quicker fade.
    transformOrigin: Item.BottomRight
    opacity: open ? 1 : 0
    scale: open || Theme.reduceMotion ? 1 : 0.96
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: root.open ? 180 : 120 } }
    Behavior on scale { NumberAnimation { duration: root.open ? 200 : 120; easing.type: Theme.enterEasing } }
    // Drop focus when closing, otherwise the parent FocusScope would hand
    // focus straight back to us.
    onOpenChanged: {
        if (!open) focus = false
        sounds.play(open ? "menu-open" : "menu-close")
    }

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
        radius: Theme.radius * 2
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.96)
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
