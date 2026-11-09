import QtQuick
import QtQuick.Controls as QQC

// The base of the full-screen pages on the stack:
// - an opaque background, so the page under it doesn't show through while
//   this one fades in (Details draws its own);
// - with followLibrary, libraryChanged() when the library changes while the
//   page is on top, or once it's back on top (the player saves its progress
//   every few seconds: those wait until the page shows again);
// - with backKeys, B / Back / Backspace go back. Pages with their own idea
//   of Back turn it off. (A page's own Keys handlers run after these.)
FocusScope {
    id: page
    property bool opaque: true
    property bool followLibrary: false
    property bool backKeys: true
    readonly property bool onTop: QQC.StackView.status === QQC.StackView.Active
    property bool stale: false
    signal libraryChanged()

    onOnTopChanged: if (onTop && stale) { stale = false; libraryChanged() }
    Connections {
        target: library
        enabled: page.followLibrary
        function onRevisionChanged() { if (page.onTop) page.libraryChanged(); else page.stale = true }
    }

    Rectangle { anchors.fill: parent; color: Theme.bg; visible: page.opaque }

    Keys.onPressed: (e) => {
        if (!page.backKeys || e.isAutoRepeat) return
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Back || e.key === Qt.Key_Backspace) {
            app.back()
            e.accepted = true
        }
    }
}
