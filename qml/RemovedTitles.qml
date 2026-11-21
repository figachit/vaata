import QtQuick

// Files and folders removed from the library. A (or a click) puts one back;
// the library is rescanned and the title returns.
LibraryPage {
    id: page
    readonly property list<string> paths: settings.excludedPaths

    Component.onCompleted: list.forceActiveFocus()

    Text {
        id: heading
        x: Theme.gutter
        y: Theme.edgeTop
        text: qsTr("Removed titles")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
    }
    Text {
        id: sub
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.pad(6) }
        width: parent.width - Theme.gutter * 2
        wrapMode: Text.Wrap
        text: qsTr("These files and folders are skipped when the library is scanned. Put one back to see it again.")
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    ListView {
        id: list
        anchors { top: sub.bottom; topMargin: Theme.gap(18); bottom: hints.top; bottomMargin: Theme.pad(10); horizontalCenter: parent.horizontalCenter }
        width: Math.min(parent.width - Theme.gutter * 2, Theme.px(900))
        clip: true
        spacing: Theme.pad(2)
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
        const p = paths[i]
        if (!p) return
        // The new list resets the view to the top: stay at this position.
        Qt.callLater(function() {
            list.currentIndex = Math.max(0, Math.min(i, list.count - 1))
            list.positionViewAtIndex(list.currentIndex, ListView.Contain)
        })
        library.restorePath(p)
        app.toast(qsTr("“%1” is back in the library").arg(p.split("/").pop()))
    }

    EmptyState {
        anchors.centerIn: list
        visible: list.count === 0
        art: "folder"
        title: qsTr("Nothing removed")
        message: qsTr("Titles you remove from the library are listed here, so you can put them back.")
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Put back") }, { btn: "B", text: qsTr("Back") }]
    }

}
