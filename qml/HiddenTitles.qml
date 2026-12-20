import QtQuick

// Titles hidden with the title menu. A (or a click) opens the menu, where
// Unhide brings a title back.
LibraryPage {
    id: page
    followLibrary: true
    onLibraryChanged: refresh()
    property var items: []

    function refresh() {
        items = library.hiddenTitles()
        Theme.syncView(grid, keys, items, Theme.cardKey)
    }
    Component.onCompleted: { refresh(); grid.forceActiveFocus() }
    ListModel { id: keys }

    Label {
        id: heading
        role: "page"
        x: Theme.gutter
        y: Theme.edgeTop
        text: qsTr("Hidden titles")
    }
    Label {
        id: sub
        role: "body"
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.pad(6) }
        text: qsTr("Hidden titles don't appear on the home screen, in categories or in search.")
        color: Theme.textDim
    }

    CoverGrid {
        id: grid
        span: page.width - Theme.gutter * 2
        anchors { top: sub.bottom; topMargin: Theme.gap(20) - layout.cardY + Theme.pad(10); bottom: hints.top; bottomMargin: Theme.pad(8) }
        clip: true
        focus: true
        model: keys
        items: page.items
        menuOnTap: true    // A: the menu, where Unhide is
        cardOpacity: 0.85
    }

    EmptyState {
        anchors.centerIn: grid
        visible: grid.count === 0
        art: "hidden"
        title: qsTr("No hidden titles")
        message: qsTr("Hold A on a title and choose Hide.\nHidden titles show up here.")
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.gap(16) }
        hints: [{ btn: "A", text: qsTr("Options") }, { btn: "B", text: qsTr("Back") }]
    }

}
