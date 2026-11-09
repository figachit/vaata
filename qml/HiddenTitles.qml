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
        Theme.syncKeys(keys, items, Theme.cardKey)
        if (grid.currentIndex >= grid.count) grid.currentIndex = Math.max(0, grid.count - 1)
    }
    Component.onCompleted: { refresh(); grid.forceActiveFocus() }
    ListModel { id: keys }

    Text {
        id: heading
        x: Theme.gutter
        y: Theme.edgeTop
        text: qsTr("Hidden titles")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontPage
        font.letterSpacing: Theme.displaySpacing(Theme.fontPage)
        font.weight: Font.Bold
    }
    Text {
        id: sub
        anchors { left: heading.left; top: heading.bottom; topMargin: Theme.px(6) }
        text: qsTr("Hidden titles don't appear on the home screen, in categories or in search.")
        color: Theme.textDim
        font.family: Theme.font
        font.pixelSize: Theme.fontBody
    }

    CoverGrid {
        id: grid
        span: page.width - Theme.gutter * 2
        anchors { top: sub.bottom; topMargin: Theme.px(20) - layout.cardY + Theme.px(10); bottom: hints.top; bottomMargin: Theme.px(8) }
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
        message: qsTr("Hide a title from its menu (hold A, More…) and it waits here.")
    }

    HintBar {
        id: hints
        anchors { left: parent.left; leftMargin: Theme.gutter; bottom: parent.bottom; bottomMargin: Theme.px(16) }
        hints: [{ btn: "A", text: qsTr("Options") }, { btn: "B", text: qsTr("Back") }]
    }

}
