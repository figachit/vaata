import QtQuick

// Files and folders removed from the library. A (or a click) puts one back;
// the library is rescanned and the title returns.
FocusScope {
    id: page
    // Opaque, so Home doesn't show through while this page fades in over it
    // (and then vanish at once when the fade ends).
    Rectangle { anchors.fill: parent; color: Theme.bg }
    readonly property var paths: settings.excludedPaths

    Component.onCompleted: list.forceActiveFocus()

    Text {
        id: heading
        x: Theme.gutter
        y: Theme.px(32)
        text: qsTr("Removed titles")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
    }
    Text {
        id: sub
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.px(6) }
        width: parent.width - Theme.gutter * 2
        wrapMode: Text.Wrap
        text: qsTr("These files and folders are skipped when the library is scanned. Put one back to see it again.")
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    ListView {
        id: list
        anchors { top: sub.bottom; topMargin: Theme.px(18); bottom: hints.top; bottomMargin: Theme.px(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(900))
        clip: true
        spacing: Theme.px(2)
        model: page.paths
        delegate: SettingRow {
            width: list.width
            label: modelData.split("/").pop()
            detail: modelData
            value: qsTr("Put back")
            current: ListView.isCurrentItem && list.activeFocus
            onClicked: { list.currentIndex = index; list.forceActiveFocus(); page.restore(index) }
        }
        Keys.onReturnPressed: (e) => { if (!e.isAutoRepeat) page.restore(currentIndex) }
        Keys.onEnterPressed: (e) => { if (!e.isAutoRepeat) page.restore(currentIndex) }
    }
    function restore(i) {
        var p = paths[i]
        if (!p) return
        // The new list resets the view to the top: stay at this position.
        Qt.callLater(function() {
            list.currentIndex = Math.max(0, Math.min(i, list.count - 1))
            list.positionViewAtIndex(list.currentIndex, ListView.Contain)
        })
        library.restorePath(p)
        app.toast(qsTr("“%1” is back in the library").arg(p.split("/").pop()))
    }

    Text {
        anchors.centerIn: list
        visible: list.count === 0
        text: qsTr("Nothing removed")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.fontTitle
        font.letterSpacing: Theme.displaySpacing(Theme.fontTitle)
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Put back") }, { btn: "B", text: qsTr("Back") }]
    }

    Keys.onEscapePressed: app.back()
    Keys.onBackPressed: app.back()
    Keys.onPressed: (e) => { if (e.key === Qt.Key_Backspace) { app.back(); e.accepted = true } }
}
