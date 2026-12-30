import QtQuick
import QtQuick.Templates as T

// A popup is no Item, so it can't have Keys: they come as keyPressed(event) from the content.
T.Popup {
    id: modal
    property bool shown: false
    property color backdrop: Theme.scrim
    property real cardWidth: Theme.px(420)
    property real cardHeight: Theme.px(240)
    property string accessibleName
    // Along the left edge, as tall as the window.
    property bool drawer: false
    readonly property int inset: Theme.space(32)
    readonly property int section: Theme.gap(20)
    default property alias content: card.data
    readonly property alias card: card
    signal dismissed()
    signal keyPressed(var event)

    parent: T.Overlay.overlay
    x: 0
    y: 0
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    padding: 0
    modal: true
    dim: false
    focus: true
    closePolicy: T.Popup.NoAutoClose
    background: null
    // Takes no input while it fades out.
    enabled: shown
    // One turn later: closed and opened again at once, it never closes.
    property bool live: false
    // No fade, so the backdrop stays up.
    property bool handoff: false
    visible: live
    onShownChanged: {
        Theme.modalsOpen += shown ? 1 : -1
        if (!shown) Theme.modalClosedAt = Date.now()
        Qt.callLater(sync)
    }
    Component.onDestruction: if (shown) Theme.modalsOpen -= 1
    function sync() {
        if (shown === live) return
        handoff = shown ? Date.now() - Theme.modalClosedAt < 100 : Theme.modalsOpen > 0
        sounds.play(shown ? "menu-open" : "menu-close")
        live = shown
    }

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: modal.handoff ? 0 : Theme.dur.enter } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: modal.handoff ? 0 : Theme.dur.exit } }

    contentItem: FocusScope {
        // Focus given to the popup itself lands here.
        focus: true
        Accessible.role: Accessible.Dialog
        Accessible.name: modal.accessibleName
        // A popup's keys don't pass through the app's own scope.
        Keys.onReleased: (e) => {
            if (e.key !== Qt.Key_Space) return
            keyInjector.spaceAsEnter(false, e.isAutoRepeat)
            e.accepted = true
        }
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Space) {
                keyInjector.spaceAsEnter(true, e.isAutoRepeat)
                e.accepted = true
                return
            }
            modal.keyPressed(e)
            if (!e.accepted) app.keyMissed(e)
        }

        Rectangle {
            anchors.fill: parent
            color: modal.backdrop
            MouseArea { anchors.fill: parent; onClicked: modal.dismissed(); onWheel: (w) => w.accepted = true }
        }
        Rectangle {
            id: card
            property real away: modal.shown ? 0 : 1
            Behavior on away { enabled: modal.drawer; NumberAnimation { duration: Theme.move(modal.shown ? Theme.dur.slide : Theme.dur.exit); easing.type: Theme.enterEasing } }
            x: modal.drawer ? -Math.round(width * away) : Math.round((parent.width - width) / 2)
            y: modal.drawer ? 0 : Math.round((parent.height - height) / 2)
            width: Theme.even(modal.cardWidth)
            height: modal.drawer ? parent.height : Theme.even(modal.cardHeight)
            radius: modal.drawer ? 0 : Theme.shape.lg
            color: Theme.surface
            scale: modal.drawer ? 1 : cardSpring.value
            Spring { id: cardSpring; target: modal.shown ? 1 : 0.96; stiffness: Theme.spatial.stiffness; damping: Theme.spatial.damping }
            MouseArea { anchors.fill: parent; onWheel: (w) => w.accepted = true }
        }
    }
}
