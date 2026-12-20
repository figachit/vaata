import QtQuick
import QtQuick.Templates as T

// The base of the modal dialogs, on Qt Quick Controls' popup: it sits above every page, takes the input while open,
// and tells a screen reader it is a dialog. It fades in with its card settling from slightly small, and closes faster.
// The backdrop takes every click and wheel outside the card (a click: dismissed()). Content goes in the card.
//
// A popup is not an item, so a dialog cannot put Keys on itself: its keys come as keyPressed(event), from Keys.onPressed
// on the content (Qt runs a key's own handler, such as Keys.onEscapePressed, before onPressed; a dialog that had one
// handles that key first in keyPressed). B and Escape are each dialog's: closing does not happen by itself.
T.Popup {
    id: modal
    property bool shown: false
    property color backdrop: Theme.scrim     // Theme.dimVideo over the video
    property real cardWidth: Theme.px(420)
    property real cardHeight: Theme.px(240)
    property string accessibleName           // what a screen reader calls the dialog (its title)
    // The same room inside every dialog's card, and the same rhythm between its parts (title, text, buttons).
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
    // `shown` is followed one turn later: closed and opened again in the same breath (a dialog whose choice shows
    // another set of choices) it never closes, and the card just settles with the new content.
    property bool live: false
    // Another modal is taking this one's place (or this one is taking another's): no fade, so the backdrop stays up.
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
        // Focus given to the popup itself (Go to time) lands here, so the dialog's keys arrive.
        focus: true
        Accessible.role: Accessible.Dialog
        Accessible.name: modal.accessibleName
        // A key the dialog did not take is a missed key, as on a page (its sound, and hints after a few): a popup's
        // keys do not pass through the app's own scope. Space, as there, goes on as Enter.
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
            x: Math.round((parent.width - width) / 2)
            y: Math.round((parent.height - height) / 2)
            width: Theme.even(modal.cardWidth)
            height: Theme.even(modal.cardHeight)
            radius: Theme.shape.lg
            color: Theme.surface
            scale: cardSpring.value
            Spring { id: cardSpring; target: modal.shown ? 1 : 0.96; stiffness: Theme.spatial.stiffness; damping: Theme.spatial.damping }
            // Clicks on the card do not dismiss.
            MouseArea { anchors.fill: parent; onWheel: (w) => w.accepted = true }
        }
    }
}
