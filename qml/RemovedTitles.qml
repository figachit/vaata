import QtQuick

// Files and folders removed from the library. A (or a click) puts one back;
// the library is rescanned and the title returns.
LibraryPage {
    id: page
    readonly property list<string> paths: settings.excludedPaths

    Component.onCompleted: list.forceActiveFocus()

    Label {
        id: heading
        role: "page"
        x: Theme.gutter
        y: Theme.edgeTop
        text: qsTr("Removed titles")
    }
    Label {
        id: sub
        role: "body"
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.pad(6) }
        width: parent.width - Theme.gutter * 2
        wrapMode: Text.Wrap
        text: qsTr("These titles are hidden from your library. Put one back to see it again.")
        color: Theme.textDim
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
        app.toast(qsTr("“%1” is back in your library").arg(p.split("/").pop()))
    }

    EmptyState {
        anchors.centerIn: list
        visible: list.count === 0
        art: "folder"
        title: qsTr("No removed titles")
        message: qsTr("Titles you remove appear here, so you can put them back.")
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Put back") }, { btn: "B", text: qsTr("Back") }]
    }

}
