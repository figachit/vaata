import QtQuick

// The base of the modal dialogs: fades in with its card settling from
// slightly small, and closes faster. The backdrop takes every click and wheel
// outside the card (a click: dismissed()). Content goes in the card.
FocusScope {
    id: modal
    property bool shown: false
    property color backdrop: Theme.scrim     // Theme.dimVideo over the video
    property real cardWidth: Theme.px(420)
    property real cardHeight: Theme.px(240)
    // The same room inside every dialog's card, and the same rhythm between its parts (title, text, buttons).
    readonly property int inset: Theme.space(32)
    readonly property int section: Theme.gap(20)
    default property alias content: card.data
    readonly property alias card: card
    signal dismissed()

    anchors.fill: parent
    onShownChanged: sounds.play(shown ? "menu-open" : "menu-close")
    // Visible (so it can take focus) the moment it opens; takes no input
    // while it fades out.
    visible: shown || opacity > 0
    enabled: shown
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: modal.shown ? 180 : 120 } }

    Rectangle {
        anchors.fill: parent
        color: modal.backdrop
        MouseArea { anchors.fill: parent; onClicked: modal.dismissed(); onWheel: (w) => w.accepted = true }
    }
    Rectangle {
        id: card
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: Theme.even(modal.cardWidth)
        height: Theme.even(modal.cardHeight)
        radius: Theme.radius * 2
        color: Theme.surface
        scale: modal.shown || Theme.reduceMotion ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: modal.shown ? 200 : 120; easing.type: Theme.enterEasing } }
        // Clicks on the card do not dismiss.
        MouseArea { anchors.fill: parent; onWheel: (w) => w.accepted = true }
    }
}
