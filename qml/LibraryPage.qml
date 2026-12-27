import QtQuick
import QtQuick.Controls as QQC

// The player saves every few seconds: libraryChanged() waits until the page shows again.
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
